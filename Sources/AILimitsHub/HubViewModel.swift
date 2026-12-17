import Foundation
import SwiftUI
import Combine

enum HUDCorner: String, CaseIterable {
    case topRight
    case topLeft
    case bottomRight
    case bottomLeft

    var label: String {
        switch self {
        case .topRight: return "↗ Arriba Der"
        case .topLeft: return "↖ Arriba Izq"
        case .bottomRight: return "↘ Abajo Der"
        case .bottomLeft: return "↙ Abajo Izq"
        }
    }
}

struct PersistedAppState: Codable {
    var displayMode: HUDDisplayMode = .compact
    var menuBarFormat: MenuBarFormat = .highestAlert
    var isHUDVisible: Bool = true
    var hudOpacity: Double = 0.94
    var isGhostClickThrough: Bool = false
    var alwaysOnTop: Bool = true
    var providers: [String: ProviderConfig] = [:]
}

@MainActor
final class HubViewModel: ObservableObject {
    @Published var now: Date = Date()
    @Published var snapshots: [ProviderSnapshot] = []
    @Published var lastScanDate: Date = Date()
    @Published var isScanning: Bool = false

    @Published var displayMode: HUDDisplayMode = .compact {
        didSet { saveState(); onHUDStyleChanged?() }
    }
    @Published var menuBarFormat: MenuBarFormat = .highestAlert {
        didSet { saveState(); onMenuBarTitleChanged?() }
    }
    @Published var isHUDVisible: Bool = true {
        didSet { saveState(); onHUDStyleChanged?() }
    }
    @Published var hudOpacity: Double = 0.94 {
        didSet { saveState(); onHUDStyleChanged?() }
    }
    @Published var isGhostClickThrough: Bool = false {
        didSet { saveState(); onHUDStyleChanged?() }
    }
    @Published var alwaysOnTop: Bool = true {
        didSet { saveState(); onHUDStyleChanged?() }
    }

    @Published var providerConfigs: [AIProviderID: ProviderConfig] = [:]
    @Published var calibratingProvider: AIProviderID? = nil
    @Published var showSettingsSheet: Bool = false

    var onHUDStyleChanged: (() -> Void)?
    var onMenuBarTitleChanged: (() -> Void)?
    var onSnapToCorner: ((HUDCorner) -> Void)?
    var onOpenSettingsWindow: (() -> Void)?

    private let scanner = UsageScanner()
    private let scanQueue = DispatchQueue(label: "com.ailimitshub.scanner", qos: .utility)
    private var clockTimer: Timer?
    private var scanTimer: Timer?
    private var rawCache: [AIProviderID: UsageScanner.RawScanResult] = [:]
    private var isLoadingState = false

    private var configFileURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let folder = appSupport.appendingPathComponent("AILimitsHub", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("config.json")
    }

    init() {
        loadState()
        startTimers()
        refreshNow()
    }

    var enabledSnapshots: [ProviderSnapshot] {
        let active = snapshots.filter { providerConfigs[$0.provider]?.isEnabled ?? true }
        return active.sorted { a, b in
            let aActive = a.isLocalSourceDetected || a.primaryPercent > 0 || a.secondaryPercent > 0
            let bActive = b.isLocalSourceDetected || b.primaryPercent > 0 || b.secondaryPercent > 0
            if aActive != bActive { return aActive && !bActive }
            return false
        }
    }

    var highestAlertSnapshot: ProviderSnapshot? {
        enabledSnapshots.max(by: { $0.primaryPercent < $1.primaryPercent })
    }

    var menuBarSummaryText: String {
        let active = enabledSnapshots
        guard !active.isEmpty else { return "IA Hub" }

        switch menuBarFormat {
        case .iconOnly:
            return ""
        case .highestAlert:
            if let top = active.max(by: { $0.primaryPercent < $1.primaryPercent }) {
                return "\(top.provider.shortCode) \(Int(round(top.effectivePercent)))%"
            }
            return "IA 0%"
        case .topTwo:
            let sorted = active.sorted { $0.primaryPercent > $1.primaryPercent }.prefix(2)
            return sorted.map { "\($0.provider.shortCode) \(Int(round($0.effectivePercent)))%" }
                .joined(separator: " · ")
        }
    }

    // MARK: - User Actions

    func incrementManualPrompt(for provider: AIProviderID) {
        var cfg = config(for: provider)
        cfg.manualPromptTimestamps.append(Date())
        providerConfigs[provider] = cfg
        saveState()
        recomputeSnapshotsFromCache()
    }

    func decrementManualPrompt(for provider: AIProviderID) {
        var cfg = config(for: provider)
        if !cfg.manualPromptTimestamps.isEmpty {
            cfg.manualPromptTimestamps.removeLast()
            providerConfigs[provider] = cfg
            saveState()
            recomputeSnapshotsFromCache()
        }
    }

    func calibrate(provider: AIProviderID, percent: Double, resetInMinutes: Int?) {
        var cfg = config(for: provider)
        let currentSnap = snapshots.first(where: { $0.provider == provider })
        let currentPrompts = currentSnap?.primaryUsedPrompts ?? 0

        let timestamp = Date()
        cfg.syncedPercent = min(max(percent, 0), 100)
        cfg.syncedAt = timestamp
        cfg.syncedBaseAutoPrompts = currentPrompts
        cfg.syncedBaseAutoPercent = currentSnap?.estimatedPercent
        if let mins = resetInMinutes, mins > 0 {
            cfg.syncedResetAt = timestamp.addingTimeInterval(Double(mins) * 60.0)
        } else {
            cfg.syncedResetAt = nil
        }

        providerConfigs[provider] = cfg
        saveState()
        recomputeSnapshotsFromCache()
    }

    func clearCalibration(for provider: AIProviderID) {
        var cfg = config(for: provider)
        cfg.syncedPercent = nil
        cfg.syncedAt = nil
        cfg.syncedBaseAutoPrompts = nil
        cfg.syncedBaseAutoPercent = nil
        cfg.syncedResetAt = nil
        providerConfigs[provider] = cfg
        saveState()
        recomputeSnapshotsFromCache()
    }

    func clearManualPrompts(for provider: AIProviderID) {
        var cfg = config(for: provider)
        cfg.manualPromptTimestamps.removeAll()
        providerConfigs[provider] = cfg
        saveState()
        recomputeSnapshotsFromCache()
    }

    func setEnabled(_ provider: AIProviderID, enabled: Bool) {
        var cfg = config(for: provider)
        cfg.isEnabled = enabled
        providerConfigs[provider] = cfg
        saveState()
        recomputeSnapshotsFromCache()
    }

    func selectPlan(for provider: AIProviderID, planId: String) {
        var cfg = config(for: provider)
        cfg.selectedPlanId = planId
        providerConfigs[provider] = cfg
        saveState()
        recomputeSnapshotsFromCache()
    }

    func setCustomPrimaryLimit(for provider: AIProviderID, limit: Int?) {
        var cfg = config(for: provider)
        cfg.customPrimaryLimit = limit
        providerConfigs[provider] = cfg
        saveState()
        recomputeSnapshotsFromCache()
    }

    func setBillingDay(for provider: AIProviderID, day: Int) {
        var cfg = config(for: provider)
        cfg.billingDayOfMonth = min(max(day, 1), 28)
        providerConfigs[provider] = cfg
        saveState()
        recomputeSnapshotsFromCache()
    }

    func setWeeklyReset(for provider: AIProviderID, weekday: Int?, hour: Int) {
        var cfg = config(for: provider)
        cfg.weeklyResetWeekday = weekday.map { min(max($0, 1), 7) }
        cfg.weeklyResetHour = min(max(hour, 0), 23)
        providerConfigs[provider] = cfg
        saveState()
        recomputeSnapshotsFromCache()
    }

    func config(for provider: AIProviderID) -> ProviderConfig {
        providerConfigs[provider] ?? ProviderConfig.makeDefault(for: provider)
    }

    // MARK: - Scanning & Recomputation

    func refreshNow() {
        guard !isScanning else { return }
        isScanning = true
        let scannerRef = self.scanner
        let scanTime = Date()

        scanQueue.async { [weak self] in
            var results: [AIProviderID: UsageScanner.RawScanResult] = [:]
            for provider in AIProviderID.allCases {
                results[provider] = scannerRef.scan(provider: provider, now: scanTime)
            }
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.rawCache = results
                self.lastScanDate = scanTime
                self.isScanning = false
                self.recomputeSnapshotsFromCache()
            }
        }
    }

    private func startTimers() {
        clockTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                let current = Date()
                if self.isHUDVisible {
                    self.now = current
                }
                // Check if any calibrated reset timer just crossed 00:00:00
                var didExpireCalibration = false
                for provider in AIProviderID.allCases {
                    if let cfg = self.providerConfigs[provider],
                       let resetAt = cfg.syncedResetAt,
                       current >= resetAt {
                        var updated = cfg
                        updated.syncedPercent = nil
                        updated.syncedAt = nil
                        updated.syncedBaseAutoPrompts = nil
                        updated.syncedBaseAutoPercent = nil
                        updated.syncedResetAt = nil
                        self.providerConfigs[provider] = updated
                        didExpireCalibration = true
                    }
                }
                if didExpireCalibration {
                    self.saveState()
                    self.recomputeSnapshotsFromCache()
                }
            }
        }

        scanTimer = Timer.scheduledTimer(withTimeInterval: 12.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshNow()
            }
        }
    }

    func recomputeSnapshotsFromCache() {
        let referenceNow = Date()
        self.now = referenceNow

        var computed: [ProviderSnapshot] = []
        for provider in AIProviderID.allCases {
            let cfg = config(for: provider)
            let presets = PlanPreset.presets(for: provider)
            let plan = presets.first(where: { $0.id == cfg.selectedPlanId }) ?? PlanPreset.defaultPreset(for: provider)
            let raw = rawCache[provider] ?? UsageScanner.RawScanResult(
                isDetected: false,
                sourceSummary: "Escaneando...",
                events: []
            )
            let snap = Self.buildSnapshot(
                provider: provider,
                plan: plan,
                config: cfg,
                raw: raw,
                now: referenceNow
            )
            computed.append(snap)
        }

        self.snapshots = computed
        self.onMenuBarTitleChanged?()
    }

    static func buildSnapshot(
        provider: AIProviderID,
        plan: PlanPreset,
        config: ProviderConfig,
        raw: UsageScanner.RawScanResult,
        now: Date
    ) -> ProviderSnapshot {
        // Combine automatic events + manual "+1" web prompt events
        let manualEvents = config.manualPromptTimestamps.map {
            UsageEvent(
                timestamp: $0,
                isUserPrompt: true,
                model: "Web / Manual",
                inputTokens: 0,
                outputTokens: 0,
                cacheTokens: 0,
                weight: 1.0
            )
        }
        let allEvents = (raw.events + manualEvents).sorted { $0.timestamp < $1.timestamp }

        // Compute Primary Window bounds & reset date
        let weeklyAnchor: (weekday: Int, hour: Int)? = config.weeklyResetWeekday.map {
            (weekday: $0, hour: config.weeklyResetHour ?? 0)
        }
        let (primaryStart, autoPrimaryReset) = computeWindowBounds(
            kind: plan.primaryWindowKind,
            hours: plan.primaryWindowHours,
            billingDay: config.billingDayOfMonth,
            weeklyAnchor: weeklyAnchor,
            events: allEvents,
            now: now
        )

        // When the server reports its own window (Codex rate_limits), trust it over the preset
        let windowHours: Double
        let windowLabel: String
        if let sq = raw.serverQuota, sq.primaryWindowMinutes > 0 {
            windowHours = Double(sq.primaryWindowMinutes) / 60.0
            windowLabel = Self.windowLabel(minutes: sq.primaryWindowMinutes)
        } else {
            windowHours = plan.primaryWindowHours
            windowLabel = plan.primaryLabel
        }

        var effectiveReset: Date?
        var effectiveStart: Date
        if let syncedReset = config.syncedResetAt, syncedReset > now {
            effectiveReset = syncedReset
            effectiveStart = syncedReset.addingTimeInterval(-windowHours * 3600.0)
        } else if let sq = raw.serverQuota, let srvReset = sq.primaryResetsAt {
            if srvReset > now {
                effectiveReset = srvReset
                effectiveStart = srvReset.addingTimeInterval(-Double(sq.primaryWindowMinutes) * 60.0)
            } else {
                effectiveReset = nil
                effectiveStart = srvReset
            }
        } else {
            effectiveReset = autoPrimaryReset
            effectiveStart = primaryStart
        }

        let primaryEvents: [UsageEvent]
        if plan.primaryWindowKind == .sessionBlockHours && effectiveReset == nil {
            primaryEvents = []
        } else {
            primaryEvents = allEvents.filter { $0.timestamp >= effectiveStart && $0.timestamp <= now.addingTimeInterval(5) }
        }

        let primaryPrompts = primaryEvents.filter(\.isUserPrompt).count
        let primaryWeightedUnits = primaryEvents.reduce(0.0) { acc, ev in
            acc + (ev.isUserPrompt ? 1.0 : ev.weight)
        }
        let primaryTokensIn = primaryEvents.reduce(0) { $0 + $1.inputTokens }
        let primaryTokensOut = primaryEvents.reduce(0) { $0 + $1.outputTokens }
        let primaryTokensCache = primaryEvents.reduce(0) { $0 + $1.cacheTokens }

        let primaryLimit = max(1, config.customPrimaryLimit ?? plan.defaultPrimaryLimit)

        // Blend prompt/step quota and token quota so multi-step coding agents reflect real load
        let promptPct = (primaryWeightedUnits / Double(primaryLimit)) * 100.0
        var tokenPct = 0.0
        if plan.estimatesFromTokensOnly && plan.defaultTokenBudget > 0 {
            tokenPct = (costWeightedTokens(primaryEvents) / Double(plan.defaultTokenBudget)) * 100.0
        } else if plan.defaultTokenBudget > 0 {
            let effectiveTokens = Double(primaryTokensIn)
                + Double(primaryTokensOut) * 2.5
                + Double(primaryTokensCache) * 0.015
            tokenPct = (effectiveTokens / Double(plan.defaultTokenBudget)) * 100.0
        }
        var autoPercent = plan.estimatesFromTokensOnly ? tokenPct : max(promptPct, tokenPct)
        var primarySource: QuotaSource = .estimated

        // If official server-reported quota exists (e.g. Codex rate_limits), prefer exact server %
        if let sq = raw.serverQuota {
            if let srvReset = sq.primaryResetsAt {
                if srvReset > now {
                    let extraManualAfter = config.manualPromptTimestamps.filter { $0 > sq.timestamp }.count
                    autoPercent = sq.primaryUsedPercent + (Double(extraManualAfter) / Double(primaryLimit)) * 100.0
                    primarySource = .official
                } else {
                    autoPercent = promptPct
                }
            } else {
                autoPercent = sq.primaryUsedPercent
                primarySource = .official
            }
        }

        // Apply active calibration if still inside current window
        var finalPrimaryPercent = autoPercent
        var isCalibrated = false
        if let syncedPct = config.syncedPercent,
           let syncedAt = config.syncedAt {
            let stillValid: Bool
            if let syncedReset = config.syncedResetAt {
                stillValid = now < syncedReset
            } else {
                stillValid = syncedAt >= effectiveStart
            }
            if stillValid {
                isCalibrated = true
                primarySource = .calibrated
                // Add what the estimate grew since the sync; old syncs only stored a prompt count
                let deltaPct: Double
                if let basePct = config.syncedBaseAutoPercent {
                    deltaPct = max(0, autoPercent - basePct)
                } else {
                    let basePrompts = config.syncedBaseAutoPrompts ?? primaryPrompts
                    let deltaPrompts = max(0, primaryPrompts - basePrompts)
                    deltaPct = (Double(deltaPrompts) / Double(primaryLimit)) * 100.0
                }
                finalPrimaryPercent = syncedPct + deltaPct
            }
        }

        // Secondary Window bounds
        let (secondaryStart, secondaryReset) = computeWindowBounds(
            kind: plan.secondaryWindowKind,
            hours: plan.secondaryWindowKind == .weeklyRolling ? 168 : 24,
            billingDay: config.billingDayOfMonth,
            weeklyAnchor: weeklyAnchor,
            events: allEvents,
            now: now
        )
        let secondaryEvents = allEvents.filter { $0.timestamp >= secondaryStart }
        let secondaryPrompts = secondaryEvents.filter(\.isUserPrompt).count
        let secondaryWeighted = secondaryEvents.reduce(0.0) { $0 + ($1.isUserPrompt ? 1.0 : $1.weight) }
        let secondaryLimit = max(1, config.customSecondaryLimit ?? plan.defaultSecondaryLimit)
        var secondaryPercent = (secondaryWeighted / Double(secondaryLimit)) * 100.0
        if plan.secondaryTokenBudget > 0 {
            secondaryPercent = (costWeightedTokens(secondaryEvents) / Double(plan.secondaryTokenBudget)) * 100.0
        }
        var finalSecondaryReset = secondaryReset
        var secondarySource: QuotaSource = .estimated

        if let sq = raw.serverQuota, let srvSecPct = sq.secondaryUsedPercent {
            if let srvSecReset = sq.secondaryResetsAt {
                if srvSecReset > now {
                    secondaryPercent = srvSecPct
                    finalSecondaryReset = srvSecReset
                    secondarySource = .official
                }
            } else {
                secondaryPercent = srvSecPct
                secondarySource = .official
            }
        }

        // Top models in the last 7 days
        let recentCutoff = now.addingTimeInterval(-7 * 86400)
        var modelCounts: [String: Int] = [:]
        for ev in allEvents where ev.timestamp >= recentCutoff && !ev.model.isEmpty && ev.model != "Web / Manual" {
            modelCounts[ev.model, default: 0] += 1
        }
        let topModels = modelCounts.sorted { $0.value > $1.value }.prefix(3).map(\.key)

        // Pace warning calculation
        var paceWarning: String? = nil
        if finalPrimaryPercent >= 30, finalPrimaryPercent < 100,
           let resetDate = effectiveReset {
            let totalWindowSec = max(60.0, windowHours * 3600.0)
            let remainingSec = max(0.0, resetDate.timeIntervalSince(now))
            let elapsedSec = max(300.0, totalWindowSec - remainingSec)
            let ratePerSec = finalPrimaryPercent / elapsedSec
            let projectedAtReset = finalPrimaryPercent + ratePerSec * remainingSec
            if projectedAtReset >= 112 && remainingSec > 600 {
                let secsToFull = max(60.0, (100.0 - finalPrimaryPercent) / max(ratePerSec, 0.00001))
                let minsToFull = Int(round(secsToFull / 60.0))
                if minsToFull < 180 {
                    paceWarning = "Ritmo alto: ~100% en \(Self.formatShortMinutes(minsToFull))"
                }
            }
        } else if finalPrimaryPercent >= 100 {
            paceWarning = "Límite alcanzado — esperando reinicio"
        }

        return ProviderSnapshot(
            provider: provider,
            plan: plan,
            isLocalSourceDetected: raw.isDetected,
            localSourceCountText: raw.sourceSummary,
            primaryWindowLabel: windowLabel,
            primaryUsedPrompts: primaryPrompts,
            primaryLimitPrompts: primaryLimit,
            primaryTokensIn: primaryTokensIn,
            primaryTokensOut: primaryTokensOut,
            primaryTokensCache: primaryTokensCache,
            primaryPercent: finalPrimaryPercent,
            estimatedPercent: autoPercent,
            primarySource: primarySource,
            primaryResetDate: effectiveReset,
            secondaryUsedPrompts: secondaryPrompts,
            secondaryLimitPrompts: secondaryLimit,
            secondaryPercent: secondaryPercent,
            secondaryResetDate: finalSecondaryReset,
            secondarySource: secondarySource,
            topModels: topModels,
            lastActivityDate: allEvents.last?.timestamp,
            isCalibrated: isCalibrated,
            paceWarning: paceWarning
        )
    }

    private static func computeWindowBounds(
        kind: WindowKind,
        hours: Double,
        billingDay: Int,
        weeklyAnchor: (weekday: Int, hour: Int)? = nil,
        events: [UsageEvent],
        now: Date
    ) -> (start: Date, reset: Date?) {
        let cal = Calendar.current
        switch kind {
        case .sessionBlockHours:
            let blockSec = hours * 3600.0
            let lookback = now.addingTimeInterval(-24 * 3600.0)
            let recent = events.filter { $0.timestamp >= lookback && $0.timestamp <= now.addingTimeInterval(5) }
            var blockStart: Date? = nil
            for ev in recent {
                if let currentStart = blockStart {
                    if ev.timestamp >= currentStart.addingTimeInterval(blockSec) {
                        blockStart = ev.timestamp
                    }
                } else {
                    blockStart = ev.timestamp
                }
            }
            if let activeStart = blockStart, now < activeStart.addingTimeInterval(blockSec) {
                return (activeStart, activeStart.addingTimeInterval(blockSec))
            } else {
                return (now, nil)
            }

        case .rollingHours:
            let winSec = hours * 3600.0
            let start = now.addingTimeInterval(-winSec)
            let inWin = events.filter { $0.timestamp >= start && $0.timestamp <= now }
            let nextRelease = inWin.first.map { $0.timestamp.addingTimeInterval(winSec) }
            return (start, nextRelease)

        case .dailyReset:
            let startOfToday = cal.startOfDay(for: now)
            let nextMidnight = cal.date(byAdding: .day, value: 1, to: startOfToday)
            return (startOfToday, nextMidnight)

        case .weeklyRolling:
            // Fixed weekly reset (e.g. Claude: lunes 15:00) when the user configured it
            if let anchor = weeklyAnchor {
                var match = DateComponents()
                match.weekday = anchor.weekday
                match.hour = anchor.hour
                match.minute = 0
                match.second = 0
                // Most recent anchor at or before now (nudge 1s so an exact hit counts)
                let start = cal.nextDate(
                    after: now.addingTimeInterval(1),
                    matching: match,
                    matchingPolicy: .nextTime,
                    direction: .backward
                ) ?? now.addingTimeInterval(-7 * 86400)
                return (start, cal.date(byAdding: .day, value: 7, to: start))
            }
            let winSec = 7.0 * 86400.0
            let start = now.addingTimeInterval(-winSec)
            let inWin = events.filter { $0.timestamp >= start && $0.timestamp <= now }
            let nextRelease = inWin.first.map { $0.timestamp.addingTimeInterval(winSec) }
            return (start, nextRelease)

        case .monthlyBillingDay:
            let clampedDay = min(max(billingDay, 1), 28)
            var comps = cal.dateComponents([.year, .month], from: now)
            comps.day = clampedDay
            comps.hour = 0
            comps.minute = 0
            comps.second = 0
            let thisMonthAnchor = cal.date(from: comps) ?? cal.startOfDay(for: now)
            if now >= thisMonthAnchor {
                let nextMonth = cal.date(byAdding: .month, value: 1, to: thisMonthAnchor)
                return (thisMonthAnchor, nextMonth)
            } else {
                let prevMonth = cal.date(byAdding: .month, value: -1, to: thisMonthAnchor) ?? thisMonthAnchor
                return (prevMonth, thisMonthAnchor)
            }

        case .sharedWorkspacePool:
            let start = now.addingTimeInterval(-24 * 3600.0)
            return (start, nil)
        }
    }

    /// Tokens weighted roughly like API pricing (cache write 1.25x, output 5x), scaled by
    /// model size. Cache reads weigh 0.03x: fitted to three claude.ai readings (23/28/35%)
    /// within 0.3 points, where the API's 0.1x overestimated long-context turns.
    static func costWeightedTokens(_ events: [UsageEvent]) -> Double {
        events.reduce(0.0) { acc, ev in
            let model = ev.model.lowercased()
            let modelFactor = model.contains("haiku") ? 0.2 : (model.contains("sonnet") ? 0.6 : 1.0)
            let units = Double(ev.inputTokens) * 1.25
                + Double(ev.outputTokens) * 5.0
                + Double(ev.cacheTokens) * 0.03
            return acc + units * modelFactor
        }
    }

    // MARK: - Formatting Helpers

    static func formatCountdown(to target: Date?, from now: Date) -> String {
        guard let target = target else { return "Sin bloqueo" }
        let diff = Int(target.timeIntervalSince(now))
        if diff <= 0 { return "Reiniciando..." }

        let days = diff / 86400
        let hours = (diff % 86400) / 3600
        let mins = (diff % 3600) / 60
        let secs = diff % 60

        if days > 0 {
            return "\(days)d \(hours)h"
        } else if hours > 0 {
            return String(format: "%dh %02dm %02ds", hours, mins, secs)
        } else {
            return String(format: "%02dm %02ds", mins, secs)
        }
    }

    static func formatCompactCountdown(to target: Date?, from now: Date) -> String {
        guard let target = target else { return "Libre" }
        let diff = Int(target.timeIntervalSince(now))
        if diff <= 0 { return "0m" }
        let days = diff / 86400
        let hours = (diff % 86400) / 3600
        let mins = (diff % 3600) / 60
        if days > 0 { return "\(days)d\(hours)h" }
        if hours > 0 { return "\(hours)h\(String(format: "%02d", mins))m" }
        return "\(mins)m"
    }

    static func formatTokens(_ count: Int) -> String {
        if count >= 1_000_000 {
            return String(format: "%.1fM", Double(count) / 1_000_000.0)
        } else if count >= 1_000 {
            return String(format: "%.1fK", Double(count) / 1_000.0)
        }
        return "\(count)"
    }

    static func windowLabel(minutes: Int) -> String {
        if minutes % 1440 == 0 && minutes >= 10080 { return "Semanal (\(minutes / 1440)d)" }
        if minutes % 60 == 0 { return "Ventana \(minutes / 60)h" }
        return "Ventana \(minutes)m"
    }

    private static func formatShortMinutes(_ mins: Int) -> String {
        if mins >= 60 {
            return "\(mins / 60)h \(mins % 60)m"
        }
        return "\(mins)m"
    }

    // MARK: - Persistence

    private func loadState() {
        // The didSet observers below call saveState(); without this guard the first
        // assignment wrote config.json with providerConfigs still empty, wiping the
        // saved plans, calibrations and manual +1 prompts on every launch.
        isLoadingState = true
        defer { isLoadingState = false }

        var loaded: PersistedAppState? = nil
        if let data = try? Data(contentsOf: configFileURL),
           let decoded = try? JSONDecoder().decode(PersistedAppState.self, from: data) {
            loaded = decoded
        }

        let state = loaded ?? PersistedAppState()
        self.displayMode = state.displayMode
        self.menuBarFormat = state.menuBarFormat
        // Always open visible on app launch so reopening the app always brings the HUD onto screen
        self.isHUDVisible = true
        self.hudOpacity = state.hudOpacity
        self.isGhostClickThrough = state.isGhostClickThrough
        self.alwaysOnTop = state.alwaysOnTop

        let pruneCutoff = Date().addingTimeInterval(-35 * 86400)
        var configs: [AIProviderID: ProviderConfig] = [:]
        for provider in AIProviderID.allCases {
            var cfg = state.providers[provider.rawValue] ?? ProviderConfig.makeDefault(for: provider)
            cfg.manualPromptTimestamps.removeAll { $0 < pruneCutoff }
            configs[provider] = cfg
        }
        self.providerConfigs = configs
    }

    private func saveState() {
        guard !isLoadingState else { return }
        var rawDict: [String: ProviderConfig] = [:]
        for (k, v) in providerConfigs {
            rawDict[k.rawValue] = v
        }
        let state = PersistedAppState(
            displayMode: displayMode,
            menuBarFormat: menuBarFormat,
            isHUDVisible: isHUDVisible,
            hudOpacity: hudOpacity,
            isGhostClickThrough: isGhostClickThrough,
            alwaysOnTop: alwaysOnTop,
            providers: rawDict
        )
        if let data = try? JSONEncoder().encode(state) {
            try? data.write(to: configFileURL, options: .atomic)
        }
    }
}

import SwiftUI
import AppKit

// MARK: - Native AppKit Drag Handle (100% reliable window dragging)

final class WindowDragNSView: NSView {
    override var mouseDownCanMoveWindow: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .openHand)
    }

    override func mouseDown(with event: NSEvent) {
        NSCursor.closedHand.push()
        window?.performDrag(with: event)
        NSCursor.pop()
    }
}

struct WindowDragRegion: NSViewRepresentable {
    func makeNSView(context: Context) -> WindowDragNSView {
        let v = WindowDragNSView()
        v.wantsLayer = false
        return v
    }

    func updateNSView(_ nsView: WindowDragNSView, context: Context) {}
}

// MARK: - Native Frosted Dark HUD Glass

struct VisualEffectGlass: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        view.isEmphasized = true
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
        nsView.state = .active
    }
}

// MARK: - Deterministic Quota Bar (No GeometryReader -> Zero height clipping!)

struct DeterministicQuotaBar: View {
    let ratio: Double
    let trackWidth: CGFloat
    let height: CGFloat
    let gradient: LinearGradient
    let glowColor: Color

    var body: some View {
        let clamped = min(max(ratio, 0.0), 1.0)
        let fillW = clamped > 0 ? max(height, trackWidth * clamped) : 0
        ZStack(alignment: .leading) {
            Capsule()
                .fill(Color.white.opacity(0.10))
                .frame(width: trackWidth, height: height)

            if fillW > 0 {
                Capsule()
                    .fill(gradient)
                    .frame(width: fillW, height: height)
                    .shadow(color: glowColor.opacity(0.50), radius: 3, x: 0, y: 0)
            }
        }
        .frame(width: trackWidth, height: height, alignment: .leading)
    }
}

struct CircularQuotaRing: View {
    let percent: Double
    let accent: Color
    let secondaryAccent: Color
    let health: UsageHealthLevel
    var size: CGFloat = 24
    var lineWidth: CGFloat = 3.0

    var body: some View {
        let progress = min(max(percent / 100.0, 0.0), 1.0)
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.12), lineWidth: lineWidth)

            Circle()
                .trim(from: 0, to: max(progress, 0.02))
                .stroke(
                    AngularGradient(
                        gradient: Gradient(colors: ringColors),
                        center: .center,
                        startAngle: .degrees(-90),
                        endAngle: .degrees(270)
                    ),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
        }
        .frame(width: size, height: size)
    }

    private var ringColors: [Color] {
        switch health {
        case .calm:
            return [accent, secondaryAccent]
        case .moderate:
            return [Color(red: 0.96, green: 0.62, blue: 0.14), Color(red: 0.99, green: 0.80, blue: 0.25)]
        case .critical:
            return [Color(red: 0.95, green: 0.24, blue: 0.32), Color(red: 1.0, green: 0.48, blue: 0.32)]
        }
    }
}

// MARK: - Root HUD Switcher

struct FloatingHUDRootView: View {
    @ObservedObject var vm: HubViewModel

    var body: some View {
        Group {
            switch vm.displayMode {
            case .pill:
                PillHUDView(vm: vm)
            case .compact:
                CardsHUDView(vm: vm, detailed: false)
            case .detailed:
                CardsHUDView(vm: vm, detailed: true)
            }
        }
        .fixedSize(horizontal: true, vertical: true)
        .environment(\.colorScheme, .dark)
        .opacity(vm.hudOpacity)
    }
}

// MARK: - 1. Pill Strip Mode

struct PillHUDView: View {
    @ObservedObject var vm: HubViewModel

    var body: some View {
        HStack(spacing: 8) {
            // Dedicated Drag Grip on Left
            ZStack {
                HStack(spacing: 5) {
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white.opacity(0.50))
                    Circle()
                        .fill((vm.highestAlertSnapshot?.healthLevel ?? .calm).color)
                        .frame(width: 7, height: 7)
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 4)

                WindowDragRegion()
            }
            .frame(width: 30, height: 24)
            .help("Arrastra aquí para mover el HUD")

            if vm.enabledSnapshots.isEmpty {
                Text("Sin IAs activas")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
            } else {
                ForEach(vm.enabledSnapshots) { snap in
                    HStack(spacing: 5) {
                        CircularQuotaRing(
                            percent: snap.primaryPercent,
                            accent: snap.provider.accentColor,
                            secondaryAccent: snap.provider.secondaryAccentColor,
                            health: snap.healthLevel,
                            size: 18,
                            lineWidth: 2.4
                        )
                        VStack(alignment: .leading, spacing: 0) {
                            HStack(spacing: 3) {
                                Text(snap.provider.shortCode)
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white.opacity(0.92))
                                Text("\(snap.primarySource == .estimated ? "~" : "")\(Int(round(snap.effectivePercent)))%")
                                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(snap.healthLevel == .calm ? .white.opacity(0.85) : snap.healthLevel.color)
                            }
                            if snap.primaryResetDate != nil {
                                Text(HubViewModel.formatCompactCountdown(to: snap.primaryResetDate, from: vm.now))
                                    .font(.system(size: 8.5, weight: .medium, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.52))
                            }
                        }
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.white.opacity(0.06))
                    )
                }
            }

            if vm.isGhostClickThrough {
                Button {
                    vm.isGhostClickThrough = false
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "lock.open.fill")
                            .font(.system(size: 9.5, weight: .bold))
                        Text("Doble ⌥")
                            .font(.system(size: 9.5, weight: .bold))
                    }
                    .foregroundStyle(.black)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.yellow))
                }
                .buttonStyle(.plain)
            } else {
                Button {
                    vm.displayMode = .compact
                } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.78))
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(Color.white.opacity(0.10)))
                }
                .buttonStyle(.plain)
                .help("Expandir HUD completo")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            ZStack {
                VisualEffectGlass(material: .hudWindow, blendingMode: .behindWindow)
                Color.black.opacity(0.42)
            }
        )
        .clipShape(Capsule(style: .continuous))
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [.white.opacity(0.25), .white.opacity(0.07)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
        .contextMenu {
            Button("Expandir HUD") { vm.displayMode = .compact }
            Divider()
            Button("Salir de AI Limits Hub") { NSApplication.shared.terminate(nil) }
        }
    }
}

// MARK: - 2. Full Cards HUD Mode (Compact & Detailed)

struct CardsHUDView: View {
    @ObservedObject var vm: HubViewModel
    let detailed: Bool

    private var hudWidth: CGFloat {
        detailed ? 404 : 368
    }

    private var cardBarWidth: CGFloat {
        // hudWidth - outer padding (24) - card padding (20)
        hudWidth - 44
    }

    var body: some View {
        let activeCards = vm.enabledSnapshots.filter {
            detailed || $0.isLocalSourceDetected || $0.primaryPercent > 0 || $0.secondaryPercent > 0 || vm.calibratingProvider == $0.provider
        }
        let idleCards = vm.enabledSnapshots.filter { snap in
            !activeCards.contains(where: { $0.id == snap.id })
        }

        VStack(alignment: .leading, spacing: 9) {
            headerDragAndControlsBar

            if vm.isGhostClickThrough {
                Button {
                    vm.isGhostClickThrough = false
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "lock.open.fill")
                            .font(.system(size: 10, weight: .bold))
                        Text("Modo Fantasma · Pulsa doble ⌥ o mantén ⌥ + clic aquí para salir")
                            .font(.system(size: 9.5, weight: .semibold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(Color(red: 0.99, green: 0.85, blue: 0.35))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.yellow.opacity(0.16))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(Color.yellow.opacity(0.40), lineWidth: 0.9)
                            )
                    )
                }
                .buttonStyle(.plain)
            }

            if vm.enabledSnapshots.isEmpty {
                VStack(spacing: 8) {
                    Text("Ningún servicio activo en el HUD")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.75))
                    Button("Configurar servicios") {
                        vm.onOpenSettingsWindow?()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
            } else {
                // Full Rich Telemetry Cards for Active / Locally-Detected AIs
                VStack(spacing: 8) {
                    ForEach(activeCards) { snap in
                        ProviderHUDCard(
                            snap: snap,
                            now: vm.now,
                            detailed: detailed,
                            barWidth: cardBarWidth,
                            isCalibrating: vm.calibratingProvider == snap.provider,
                            onIncrement: { vm.incrementManualPrompt(for: snap.provider) },
                            onDecrement: { vm.decrementManualPrompt(for: snap.provider) },
                            onToggleCalibrate: {
                                vm.calibratingProvider = (vm.calibratingProvider == snap.provider) ? nil : snap.provider
                            },
                            onSaveCalibration: { pct, mins in
                                vm.calibrate(provider: snap.provider, percent: pct, resetInMinutes: mins)
                                vm.calibratingProvider = nil
                            },
                            onClearCalibration: {
                                vm.clearCalibration(for: snap.provider)
                                vm.calibratingProvider = nil
                            }
                        )
                    }
                }

                // Slim Compact Rows for Idle 0% Web-Only Services
                if !idleCards.isEmpty {
                    VStack(spacing: 5) {
                        ForEach(idleCards) { snap in
                            IdleProviderRow(
                                snap: snap,
                                now: vm.now,
                                onIncrement: { vm.incrementManualPrompt(for: snap.provider) },
                                onCalibrate: { vm.calibratingProvider = snap.provider }
                            )
                        }
                    }
                }
            }

            footerBar
        }
        .padding(12)
        .frame(width: hudWidth)
        .background(
            ZStack {
                VisualEffectGlass(material: .hudWindow, blendingMode: .behindWindow)
                LinearGradient(
                    colors: [
                        Color(red: 0.07, green: 0.08, blue: 0.13).opacity(0.76),
                        Color(red: 0.04, green: 0.05, blue: 0.09).opacity(0.88)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [.white.opacity(0.24), .white.opacity(0.06)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
    }

    private var headerDragAndControlsBar: some View {
        HStack(spacing: 6) {
            // Left half: Explicit Native Drag Handle Bar!
            ZStack(alignment: .leading) {
                HStack(spacing: 6) {
                    Image(systemName: "circle.grid.2x2.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white.opacity(0.45))

                    Circle()
                        .fill((vm.highestAlertSnapshot?.healthLevel ?? .calm).color)
                        .frame(width: 7, height: 7)

                    Text("AI LIMITS HUD")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .tracking(0.6)
                        .foregroundStyle(.white.opacity(0.95))

                    Text("· mover")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.38))

                    Spacer(minLength: 4)
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.white.opacity(0.05))
                )

                WindowDragRegion()
            }
            .frame(height: 24)
            .help("Haz clic y arrastra aquí para mover el HUD a cualquier parte de la pantalla")

            // Mode switcher buttons
            HStack(spacing: 2) {
                ForEach(HUDDisplayMode.allCases) { mode in
                    Button {
                        vm.displayMode = mode
                    } label: {
                        Image(systemName: mode.icon)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(vm.displayMode == mode ? .white : .white.opacity(0.48))
                            .frame(width: 22, height: 20)
                            .background(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(vm.displayMode == mode ? Color.white.opacity(0.18) : Color.clear)
                            )
                    }
                    .buttonStyle(.plain)
                    .help("Vista \(mode.title)")
                }
            }
            .padding(2)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.white.opacity(0.07))
            )

            // Ghost click-through button
            Button {
                vm.isGhostClickThrough.toggle()
            } label: {
                Image(systemName: vm.isGhostClickThrough ? "lock.fill" : "hand.tap")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(vm.isGhostClickThrough ? .yellow : .white.opacity(0.70))
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(Color.white.opacity(0.08)))
            }
            .buttonStyle(.plain)
            .help("Modo Fantasma (salir con doble ⌥ Option)")

            // Settings button
            Button {
                vm.onOpenSettingsWindow?()
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.72))
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(Color.white.opacity(0.08)))
            }
            .buttonStyle(.plain)
            .help("Configurar planes y límites")

            // Collapse to Pill / Hide button
            Button {
                vm.displayMode = .pill
            } label: {
                Image(systemName: "minus")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(.white.opacity(0.65))
                    .frame(width: 20, height: 20)
                    .background(Circle().fill(Color.white.opacity(0.07)))
            }
            .buttonStyle(.plain)
            .help("Minimizar a modo Píldora")

            // Quit button
            Button {
                NSApplication.shared.terminate(nil)
            } label: {
                Image(systemName: "power")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(Color(red: 0.96, green: 0.45, blue: 0.45))
                    .frame(width: 20, height: 20)
                    .background(Circle().fill(Color.white.opacity(0.07)))
            }
            .buttonStyle(.plain)
            .help("Salir de AI Limits Hub")
        }
    }

    private var footerBar: some View {
        HStack(spacing: 6) {
            ZStack(alignment: .leading) {
                HStack(spacing: 5) {
                    Image(systemName: vm.isScanning ? "arrow.triangle.2.circlepath" : "checkmark.circle.fill")
                        .font(.system(size: 9.5))
                        .foregroundStyle(vm.isScanning ? .cyan : .green.opacity(0.80))

                    Text(vm.isScanning ? "Escaneando logs..." : "Actualizado \(Self.timeFormatter.string(from: vm.lastScanDate))")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.48))
                    Spacer(minLength: 4)
                }
                WindowDragRegion()
            }
            .frame(height: 18)

            Button {
                vm.refreshNow()
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 9, weight: .bold))
                    Text("Refrescar")
                        .font(.system(size: 9.5, weight: .semibold))
                }
                .foregroundStyle(.white.opacity(0.75))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(Color.white.opacity(0.08)))
            }
            .buttonStyle(.plain)
        }
    }

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()
}

// MARK: - Rich Active AI Provider Card

struct ProviderHUDCard: View {
    let snap: ProviderSnapshot
    let now: Date
    let detailed: Bool
    let barWidth: CGFloat
    let isCalibrating: Bool
    let onIncrement: () -> Void
    let onDecrement: () -> Void
    let onToggleCalibrate: () -> Void
    let onSaveCalibration: (Double, Int?) -> Void
    let onClearCalibration: () -> Void

    @State private var draftPercent: Double = 50
    @State private var draftResetMinutes: Int = 0

    private static let resetHourFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    var body: some View {
        let usedPctInt = Int(round(snap.primaryPercent))
        let remainingPctInt = max(0, 100 - usedPctInt)
        let hasTokens = (snap.primaryTokensIn + snap.primaryTokensOut + snap.primaryTokensCache) > 0

        VStack(alignment: .leading, spacing: 7) {
            // Row 1: Icon + Provider Name + Plan + Live Badge + Big % + Remaining
            HStack(alignment: .top, spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    snap.provider.accentColor.opacity(0.35),
                                    snap.provider.secondaryAccentColor.opacity(0.15)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 30, height: 30)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(snap.provider.accentColor.opacity(0.50), lineWidth: 0.9)
                        )

                    Image(systemName: snap.provider.symbolName)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(snap.provider.secondaryAccentColor)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(snap.provider.displayName)
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundStyle(.white.opacity(0.96))

                        Text(snap.plan.name)
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.78))
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(Color.white.opacity(0.10)))

                        Text(snap.isLocalSourceDetected ? "EN VIVO" : "MANUAL")
                            .font(.system(size: 8, weight: .heavy, design: .rounded))
                            .foregroundStyle(snap.isLocalSourceDetected ? Color(red: 0.25, green: 0.95, blue: 0.65) : .white.opacity(0.50))
                            .padding(.horizontal, 4.5)
                            .padding(.vertical, 1)
                            .background(
                                Capsule().fill(snap.isLocalSourceDetected ? Color.green.opacity(0.18) : Color.white.opacity(0.07))
                            )
                    }

                    // Window & Live Reset Countdown + Clock Hour
                    HStack(spacing: 4) {
                        Text(snap.primaryWindowLabel)
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.58))

                        Text("·")
                            .foregroundStyle(.white.opacity(0.35))

                        Image(systemName: "timer")
                            .font(.system(size: 8.5))
                            .foregroundStyle(.white.opacity(0.72))

                        Text(HubViewModel.formatCountdown(to: snap.primaryResetDate, from: now))
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.88))

                        if let resetDate = snap.primaryResetDate,
                           resetDate.timeIntervalSince(now) < 86400 {
                            Text("(\(Self.resetHourFormatter.string(from: resetDate)))")
                                .font(.system(size: 9, weight: .medium, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.46))
                        }
                    }
                }

                Spacer(minLength: 4)

                // Right Column: Used % + Remaining %
                VStack(alignment: .trailing, spacing: 1) {
                    HStack(spacing: 3) {
                        Text(snap.primarySource.tag)
                            .font(.system(size: 7.5, weight: .heavy, design: .rounded))
                            .foregroundStyle(snap.primarySource.tagColor)
                            .help(snap.primarySource.help)
                        Text("\(usedPctInt)%")
                            .font(.system(size: 16, weight: .heavy, design: .monospaced))
                            .foregroundStyle(percentTextColor)
                    }
                    Text("Libre \(remainingPctInt)%")
                        .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.48))
                }
            }

            // Row 2: Deterministic Primary Progress Bar
            DeterministicQuotaBar(
                ratio: snap.primaryPercent / 100.0,
                trackWidth: barWidth,
                height: 6.5,
                gradient: barGradient,
                glowColor: barGlowColor
            )

            // Row 3: Secondary Weekly/Daily Bar + Prompts + Quick Action Buttons
            HStack(spacing: 6) {
                Text("\(snap.plan.secondaryLabel): \(snap.secondarySource == .estimated ? "~" : "")\(Int(round(min(snap.secondaryPercent, 999))))%")
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.58))
                    .help("\(snap.secondarySource.help). Reinicio: \(HubViewModel.formatCountdown(to: snap.secondaryResetDate, from: now))")

                DeterministicQuotaBar(
                    ratio: snap.secondaryPercent / 100.0,
                    trackWidth: 64,
                    height: 3.5,
                    gradient: LinearGradient(
                        colors: [snap.provider.accentColor.opacity(0.8), snap.provider.secondaryAccentColor],
                        startPoint: .leading,
                        endPoint: .trailing
                    ),
                    glowColor: .clear
                )

                Text("\(snap.primaryUsedPrompts)/\(snap.primaryLimitPrompts) msgs")
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.56))

                Spacer(minLength: 2)

                HStack(spacing: 3) {
                    Button(action: onDecrement) {
                        Text("-1")
                            .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.62))
                            .padding(.horizontal, 4.5)
                            .padding(.vertical, 1.5)
                            .background(RoundedRectangle(cornerRadius: 4).fill(Color.white.opacity(0.07)))
                    }
                    .buttonStyle(.plain)

                    Button(action: onIncrement) {
                        Text("+1")
                            .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.95))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(RoundedRectangle(cornerRadius: 4).fill(snap.provider.accentColor.opacity(0.40)))
                    }
                    .buttonStyle(.plain)

                    Button {
                        draftPercent = min(max(round(snap.primaryPercent), 0), 100)
                        if let reset = snap.primaryResetDate {
                            draftResetMinutes = max(0, Int(round(reset.timeIntervalSince(now) / 60.0)))
                        } else {
                            draftResetMinutes = 0
                        }
                        onToggleCalibrate()
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(isCalibrating ? .cyan : .white.opacity(0.68))
                            .padding(.horizontal, 4.5)
                            .padding(.vertical, 2)
                            .background(RoundedRectangle(cornerRadius: 4).fill(Color.white.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                    .help("Sincronizar % exacto")
                }
            }

            // Row 4: Always show real Tokens & Models when detected!
            if hasTokens || !snap.topModels.isEmpty || detailed {
                HStack(spacing: 6) {
                    if hasTokens {
                        Text("In \(HubViewModel.formatTokens(snap.primaryTokensIn)) · Out \(HubViewModel.formatTokens(snap.primaryTokensOut))")
                            .font(.system(size: 8.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.60))

                        if snap.primaryTokensCache > 0 {
                            Text("· Cache \(HubViewModel.formatTokens(snap.primaryTokensCache))")
                                .font(.system(size: 8.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.45))
                        }
                    } else if detailed {
                        Text(snap.localSourceCountText)
                            .font(.system(size: 8.5))
                            .foregroundStyle(.white.opacity(0.45))
                            .lineLimit(1)
                    }

                    Spacer(minLength: 2)

                    ForEach(snap.topModels.prefix(2), id: \.self) { model in
                        Text(model)
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(snap.provider.secondaryAccentColor)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(snap.provider.accentColor.opacity(0.18)))
                    }
                }
            }

            if detailed && hasTokens {
                Text(snap.localSourceCountText)
                    .font(.system(size: 8.5))
                    .foregroundStyle(.white.opacity(0.42))
                    .lineLimit(1)
            }

            // Pace Warning Banner if burning too fast
            if let warning = snap.paceWarning {
                HStack(spacing: 5) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 9))
                    Text(warning)
                        .font(.system(size: 9.5, weight: .semibold))
                }
                .foregroundStyle(snap.healthLevel == .critical ? Color(red: 1.0, green: 0.58, blue: 0.58) : Color(red: 0.99, green: 0.82, blue: 0.36))
                .padding(.horizontal, 7)
                .padding(.vertical, 3.5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill((snap.healthLevel == .critical ? Color.red : Color.orange).opacity(0.15))
                )
            }

            // Inline Calibration Drawer
            if isCalibrating {
                VStack(alignment: .leading, spacing: 6) {
                    Divider().background(Color.white.opacity(0.14))

                    HStack {
                        Text("Sincronizar con panel oficial:")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.88))
                        Spacer()
                        Text("\(Int(round(draftPercent)))%")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(.cyan)
                    }

                    Slider(value: $draftPercent, in: 0...100, step: 1)
                        .tint(.cyan)
                        .controlSize(.small)

                    HStack(spacing: 4) {
                        Text("Reinicia en:")
                            .font(.system(size: 9.5))
                            .foregroundStyle(.white.opacity(0.68))

                        ForEach([30, 60, 120, 180, 240, 300], id: \.self) { mins in
                            Button {
                                draftResetMinutes = mins
                            } label: {
                                Text(mins < 60 ? "\(mins)m" : "\(mins / 60)h")
                                    .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(draftResetMinutes == mins ? .black : .white.opacity(0.82))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(
                                        RoundedRectangle(cornerRadius: 4)
                                            .fill(draftResetMinutes == mins ? Color.cyan : Color.white.opacity(0.10))
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    HStack(spacing: 6) {
                        Button("Aplicar") {
                            onSaveCalibration(draftPercent, draftResetMinutes > 0 ? draftResetMinutes : nil)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.cyan)
                        .controlSize(.mini)

                        if snap.isCalibrated {
                            Button("Auto (logs)") {
                                onClearCalibration()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                        }

                        Spacer()

                        if let url = snap.provider.usagePortalURL {
                            Button("Panel oficial ↗") {
                                NSWorkspace.shared.open(url)
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.cyan.opacity(0.90))
                        }
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white.opacity(0.05))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(borderColor, lineWidth: 0.9)
                )
        )
    }

    private var percentTextColor: Color {
        switch snap.healthLevel {
        case .calm: return .white.opacity(0.96)
        case .moderate: return Color(red: 0.99, green: 0.78, blue: 0.25)
        case .critical: return Color(red: 0.99, green: 0.40, blue: 0.42)
        }
    }

    private var borderColor: Color {
        switch snap.healthLevel {
        case .calm: return Color.white.opacity(0.09)
        case .moderate: return Color.orange.opacity(0.35)
        case .critical: return Color.red.opacity(0.48)
        }
    }

    private var barGlowColor: Color {
        switch snap.healthLevel {
        case .calm: return snap.provider.secondaryAccentColor
        case .moderate: return .orange
        case .critical: return .red
        }
    }

    private var barGradient: LinearGradient {
        switch snap.healthLevel {
        case .calm:
            return LinearGradient(
                colors: [snap.provider.accentColor, snap.provider.secondaryAccentColor],
                startPoint: .leading,
                endPoint: .trailing
            )
        case .moderate:
            return LinearGradient(
                colors: [Color(red: 0.95, green: 0.55, blue: 0.12), Color(red: 0.99, green: 0.78, blue: 0.22)],
                startPoint: .leading,
                endPoint: .trailing
            )
        case .critical:
            return LinearGradient(
                colors: [Color(red: 0.92, green: 0.20, blue: 0.28), Color(red: 1.0, green: 0.45, blue: 0.30)],
                startPoint: .leading,
                endPoint: .trailing
            )
        }
    }
}

// MARK: - Compact Row for 0% Web-Only Services

struct IdleProviderRow: View {
    let snap: ProviderSnapshot
    let now: Date
    let onIncrement: () -> Void
    let onCalibrate: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: snap.provider.symbolName)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(snap.provider.secondaryAccentColor)
                .frame(width: 22, height: 22)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(snap.provider.accentColor.opacity(0.20))
                )

            Text(snap.provider.displayName)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))

            Text(snap.plan.name)
                .font(.system(size: 8.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.55))
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(Capsule().fill(Color.white.opacity(0.07)))

            Spacer(minLength: 4)

            Text("0% · \(HubViewModel.formatCompactCountdown(to: snap.primaryResetDate, from: now))")
                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.50))

            Button(action: onIncrement) {
                Text("+1")
                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.9))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 4).fill(snap.provider.accentColor.opacity(0.35)))
            }
            .buttonStyle(.plain)
            .help("Sumar +1 prompt usado")

            Button(action: onCalibrate) {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.65))
                    .padding(.horizontal, 4.5)
                    .padding(.vertical, 2.5)
                    .background(RoundedRectangle(cornerRadius: 4).fill(Color.white.opacity(0.07)))
            }
            .buttonStyle(.plain)
            .help("Sincronizar %")
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.white.opacity(0.03))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.06), lineWidth: 0.8)
                )
        )
    }
}

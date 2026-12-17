import Foundation
import SwiftUI

enum AIProviderID: String, CaseIterable, Codable, Identifiable {
    case antigravity
    case claude
    case cursor
    case chatgpt
    case gemini

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .antigravity: return "Antigravity"
        case .claude: return "Claude & Code"
        case .cursor: return "Cursor"
        case .chatgpt: return "ChatGPT & Codex"
        case .gemini: return "Gemini"
        }
    }

    var shortCode: String {
        switch self {
        case .antigravity: return "AGY"
        case .claude: return "CLD"
        case .cursor: return "CUR"
        case .chatgpt: return "GPT"
        case .gemini: return "GEM"
        }
    }

    var symbolName: String {
        switch self {
        case .antigravity: return "sparkles"
        case .claude: return "terminal.fill"
        case .cursor: return "cursorarrow.rays"
        case .chatgpt: return "bubble.left.and.text.bubble.right.fill"
        case .gemini: return "aqi.medium"
        }
    }

    var accentColor: Color {
        switch self {
        case .antigravity: return Color(red: 0.38, green: 0.45, blue: 0.98) // Indigo-Electric
        case .claude: return Color(red: 0.88, green: 0.48, blue: 0.34)      // Terracotta
        case .cursor: return Color(red: 0.58, green: 0.38, blue: 0.98)      // Violet
        case .chatgpt: return Color(red: 0.10, green: 0.72, blue: 0.54)     // Emerald
        case .gemini: return Color(red: 0.24, green: 0.56, blue: 0.98)      // Google Blue
        }
    }

    var secondaryAccentColor: Color {
        switch self {
        case .antigravity: return Color(red: 0.13, green: 0.83, blue: 0.93) // Cyan
        case .claude: return Color(red: 0.96, green: 0.65, blue: 0.22)      // Warm Amber
        case .cursor: return Color(red: 0.25, green: 0.55, blue: 0.98)      // Electric Blue
        case .chatgpt: return Color(red: 0.22, green: 0.86, blue: 0.68)     // Mint
        case .gemini: return Color(red: 0.45, green: 0.75, blue: 1.00)      // Sky
        }
    }

    var usagePortalURL: URL? {
        switch self {
        case .antigravity: return URL(string: "https://antigravity.google/docs/plans")
        case .claude: return URL(string: "https://claude.ai/settings/usage")
        case .cursor: return URL(string: "https://www.cursor.com/settings")
        case .chatgpt: return URL(string: "https://chatgpt.com/#settings")
        case .gemini: return URL(string: "https://aistudio.google.com/app/plan_information")
        }
    }

    var localSourceDescription: String {
        switch self {
        case .antigravity: return "~/.gemini/antigravity/brain (transcripts JSONL)"
        case .claude: return "~/.claude/projects (sesiones Claude Code JSONL)"
        case .cursor: return "~/Library/Application Support/Cursor (SQLite local)"
        case .chatgpt: return "~/.codex/sessions + contador web rolling"
        case .gemini: return "~/.gemini/tmp + contador diario/rolling"
        }
    }
}

enum HUDDisplayMode: String, CaseIterable, Codable, Identifiable {
    case pill
    case compact
    case detailed

    var id: String { rawValue }

    var title: String {
        switch self {
        case .pill: return "Píldora"
        case .compact: return "Compacto"
        case .detailed: return "Detallado"
        }
    }

    var icon: String {
        switch self {
        case .pill: return "rectangle.compress.vertical"
        case .compact: return "rectangle.grid.1x2.fill"
        case .detailed: return "chart.bar.doc.horizontal.fill"
        }
    }
}

enum MenuBarFormat: String, CaseIterable, Codable, Identifiable {
    case highestAlert
    case topTwo
    case iconOnly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .highestAlert: return "IA más alta (ej. CLD 68%)"
        case .topTwo: return "Top 2 IAs activas"
        case .iconOnly: return "Solo icono"
        }
    }
}

enum WindowKind: String, Codable {
    case rollingHours
    case sessionBlockHours
    case dailyReset
    case weeklyRolling
    case monthlyBillingDay
    case sharedWorkspacePool
}

struct PlanPreset: Identifiable, Hashable {
    let id: String
    let provider: AIProviderID
    let name: String
    let primaryLabel: String
    let primaryWindowKind: WindowKind
    let primaryWindowHours: Double
    let defaultPrimaryLimit: Int       // Weighted prompts / requests per primary window
    let defaultTokenBudget: Int        // Approx token reference for primary window (0 if prompt-based only)
    let secondaryLabel: String
    let secondaryWindowKind: WindowKind
    let defaultSecondaryLimit: Int     // Weekly or monthly prompts/requests
    let notes: String
    /// Cost-weighted token budget for the secondary window (0 = use prompt limit)
    var secondaryTokenBudget: Int = 0
    /// Estimate % only from cost-weighted tokens (agentic tools emit many responses per prompt)
    var estimatesFromTokensOnly: Bool = false

    static func presets(for provider: AIProviderID) -> [PlanPreset] {
        switch provider {
        case .antigravity:
            return [
                PlanPreset(
                    id: "agy_pro",
                    provider: .antigravity,
                    name: "Google AI Pro",
                    primaryLabel: "Ventana 5h",
                    primaryWindowKind: .sessionBlockHours,
                    primaryWindowHours: 5,
                    defaultPrimaryLimit: 120,
                    defaultTokenBudget: 3_500_000,
                    secondaryLabel: "Semanal (7d)",
                    secondaryWindowKind: .weeklyRolling,
                    defaultSecondaryLimit: 850,
                    notes: "Neon, Carbon e Hydrogen con reinicio cada 5h y semanal"
                ),
                PlanPreset(
                    id: "agy_ultra",
                    provider: .antigravity,
                    name: "Google AI Ultra",
                    primaryLabel: "Ventana 5h",
                    primaryWindowKind: .sessionBlockHours,
                    primaryWindowHours: 5,
                    defaultPrimaryLimit: 400,
                    defaultTokenBudget: 12_000_000,
                    secondaryLabel: "Semanal (7d)",
                    secondaryWindowKind: .weeklyRolling,
                    defaultSecondaryLimit: 3000,
                    notes: "Cuota máxima para Neon/Carbon + créditos AI opcionales"
                ),
                PlanPreset(
                    id: "agy_plus",
                    provider: .antigravity,
                    name: "Google AI Plus",
                    primaryLabel: "Semanal (7d)",
                    primaryWindowKind: .weeklyRolling,
                    primaryWindowHours: 168,
                    defaultPrimaryLimit: 250,
                    defaultTokenBudget: 6_000_000,
                    secondaryLabel: "Actividad hoy",
                    secondaryWindowKind: .dailyReset,
                    defaultSecondaryLimit: 60,
                    notes: "Cuota semanal con Gemini 4 Hydrogen"
                ),
                PlanPreset(
                    id: "agy_team_std",
                    provider: .antigravity,
                    name: "Team Standard",
                    primaryLabel: "Gemini Teams Quota",
                    primaryWindowKind: .sharedWorkspacePool,
                    primaryWindowHours: 24,
                    defaultPrimaryLimit: 200,
                    defaultTokenBudget: 6_000_000,
                    secondaryLabel: "Últimos 7 días",
                    secondaryWindowKind: .weeklyRolling,
                    defaultSecondaryLimit: 1000,
                    notes: "Cuota Workspace por asiento (~1x Pro), sin reinicio de 5h"
                ),
                PlanPreset(
                    id: "agy_team_prem",
                    provider: .antigravity,
                    name: "Team Premium",
                    primaryLabel: "Gemini Teams Quota (5x)",
                    primaryWindowKind: .sharedWorkspacePool,
                    primaryWindowHours: 24,
                    defaultPrimaryLimit: 1000,
                    defaultTokenBudget: 30_000_000,
                    secondaryLabel: "Últimos 7 días",
                    secondaryWindowKind: .weeklyRolling,
                    defaultSecondaryLimit: 5000,
                    notes: "Cuota Workspace 5x Team Standard, sin reinicio de 5h"
                ),
                PlanPreset(
                    id: "agy_free",
                    provider: .antigravity,
                    name: "Free (Starter)",
                    primaryLabel: "Semanal (7d)",
                    primaryWindowKind: .weeklyRolling,
                    primaryWindowHours: 168,
                    defaultPrimaryLimit: 75,
                    defaultTokenBudget: 1_800_000,
                    secondaryLabel: "Actividad hoy",
                    secondaryWindowKind: .dailyReset,
                    defaultSecondaryLimit: 25,
                    notes: "Starter Quota semanal con Gemini 4 Hydrogen"
                )
            ]

        case .claude:
            return [
                PlanPreset(
                    id: "claude_pro",
                    provider: .claude,
                    name: "Claude Pro",
                    primaryLabel: "Sesión 5h",
                    primaryWindowKind: .sessionBlockHours,
                    primaryWindowHours: 5,
                    defaultPrimaryLimit: 45,
                    defaultTokenBudget: 12_000_000,
                    secondaryLabel: "Semanal",
                    secondaryWindowKind: .weeklyRolling,
                    defaultSecondaryLimit: 320,
                    notes: "Estimado por tokens; calibrado con claude.ai (sesión 5h + semanal)",
                    secondaryTokenBudget: 95_000_000,
                    estimatesFromTokensOnly: true
                ),
                PlanPreset(
                    id: "claude_max5",
                    provider: .claude,
                    name: "Claude Max 5x",
                    primaryLabel: "Sesión 5h",
                    primaryWindowKind: .sessionBlockHours,
                    primaryWindowHours: 5,
                    defaultPrimaryLimit: 225,
                    defaultTokenBudget: 60_000_000,
                    secondaryLabel: "Semanal",
                    secondaryWindowKind: .weeklyRolling,
                    defaultSecondaryLimit: 1600,
                    notes: "Estimado: 5x Pro. Sincroniza con claude.ai para afinar",
                    secondaryTokenBudget: 475_000_000,
                    estimatesFromTokensOnly: true
                ),
                PlanPreset(
                    id: "claude_max20",
                    provider: .claude,
                    name: "Claude Max 20x",
                    primaryLabel: "Sesión 5h",
                    primaryWindowKind: .sessionBlockHours,
                    primaryWindowHours: 5,
                    defaultPrimaryLimit: 900,
                    defaultTokenBudget: 240_000_000,
                    secondaryLabel: "Semanal",
                    secondaryWindowKind: .weeklyRolling,
                    defaultSecondaryLimit: 6400,
                    notes: "Estimado: 20x Pro. Sincroniza con claude.ai para afinar",
                    secondaryTokenBudget: 1_900_000_000,
                    estimatesFromTokensOnly: true
                ),
                PlanPreset(
                    id: "claude_free",
                    provider: .claude,
                    name: "Claude Free",
                    primaryLabel: "Sesión 5h",
                    primaryWindowKind: .sessionBlockHours,
                    primaryWindowHours: 5,
                    defaultPrimaryLimit: 15,
                    defaultTokenBudget: 2_400_000,
                    secondaryLabel: "Semanal",
                    secondaryWindowKind: .weeklyRolling,
                    defaultSecondaryLimit: 80,
                    notes: "Estimado. Sincroniza con claude.ai para afinar",
                    secondaryTokenBudget: 19_000_000,
                    estimatesFromTokensOnly: true
                )
            ]

        case .cursor:
            return [
                PlanPreset(
                    id: "cursor_pro",
                    provider: .cursor,
                    name: "Cursor Pro",
                    primaryLabel: "Ciclo mensual",
                    primaryWindowKind: .monthlyBillingDay,
                    primaryWindowHours: 720,
                    defaultPrimaryLimit: 500,
                    defaultTokenBudget: 0,
                    secondaryLabel: "Hoy (ritmo)",
                    secondaryWindowKind: .dailyReset,
                    defaultSecondaryLimit: 30,
                    notes: "500 fast requests / $20 uso incluido al mes"
                ),
                PlanPreset(
                    id: "cursor_pro_plus",
                    provider: .cursor,
                    name: "Cursor Pro+",
                    primaryLabel: "Ciclo mensual",
                    primaryWindowKind: .monthlyBillingDay,
                    primaryWindowHours: 720,
                    defaultPrimaryLimit: 1500,
                    defaultTokenBudget: 0,
                    secondaryLabel: "Hoy (ritmo)",
                    secondaryWindowKind: .dailyReset,
                    defaultSecondaryLimit: 80,
                    notes: "3x uso incluido (~1,500 fast requests / $60)"
                ),
                PlanPreset(
                    id: "cursor_ultra",
                    provider: .cursor,
                    name: "Cursor Ultra",
                    primaryLabel: "Ciclo mensual",
                    primaryWindowKind: .monthlyBillingDay,
                    primaryWindowHours: 720,
                    defaultPrimaryLimit: 5000,
                    defaultTokenBudget: 0,
                    secondaryLabel: "Hoy (ritmo)",
                    secondaryWindowKind: .dailyReset,
                    defaultSecondaryLimit: 220,
                    notes: "20x uso Pro ($200 uso mensual para agentes)"
                ),
                PlanPreset(
                    id: "cursor_hobby",
                    provider: .cursor,
                    name: "Cursor Hobby",
                    primaryLabel: "Ciclo mensual",
                    primaryWindowKind: .monthlyBillingDay,
                    primaryWindowHours: 720,
                    defaultPrimaryLimit: 50,
                    defaultTokenBudget: 0,
                    secondaryLabel: "Hoy",
                    secondaryWindowKind: .dailyReset,
                    defaultSecondaryLimit: 10,
                    notes: "Cuota mensual gratuita limitada"
                )
            ]

        case .chatgpt:
            return [
                PlanPreset(
                    id: "gpt_plus",
                    provider: .chatgpt,
                    name: "ChatGPT Plus",
                    primaryLabel: "Ventana 5h",
                    primaryWindowKind: .rollingHours,
                    primaryWindowHours: 5,
                    defaultPrimaryLimit: 80,
                    defaultTokenBudget: 1_800_000,
                    secondaryLabel: "Semanal (7d)",
                    secondaryWindowKind: .weeklyRolling,
                    defaultSecondaryLimit: 300,
                    notes: "Cuota 5h + límite semanal de ChatGPT Plus y Codex"
                ),
                PlanPreset(
                    id: "gpt_pro",
                    provider: .chatgpt,
                    name: "ChatGPT Pro",
                    primaryLabel: "Ventana 5h",
                    primaryWindowKind: .rollingHours,
                    primaryWindowHours: 5,
                    defaultPrimaryLimit: 400,
                    defaultTokenBudget: 10_000_000,
                    secondaryLabel: "Semanal (7d)",
                    secondaryWindowKind: .weeklyRolling,
                    defaultSecondaryLimit: 2500,
                    notes: "Acceso ampliado a modelos Pro y Codex"
                ),
                PlanPreset(
                    id: "gpt_team",
                    provider: .chatgpt,
                    name: "ChatGPT Team",
                    primaryLabel: "Ventana 5h",
                    primaryWindowKind: .rollingHours,
                    primaryWindowHours: 5,
                    defaultPrimaryLimit: 160,
                    defaultTokenBudget: 3_600_000,
                    secondaryLabel: "Semanal (7d)",
                    secondaryWindowKind: .weeklyRolling,
                    defaultSecondaryLimit: 600,
                    notes: "Doble capacidad respecto a ChatGPT Plus"
                ),
                PlanPreset(
                    id: "gpt_free",
                    provider: .chatgpt,
                    name: "ChatGPT Free",
                    primaryLabel: "Ventana 5h",
                    primaryWindowKind: .rollingHours,
                    primaryWindowHours: 5,
                    defaultPrimaryLimit: 15,
                    defaultTokenBudget: 200_000,
                    secondaryLabel: "Semanal (7d)",
                    secondaryWindowKind: .weeklyRolling,
                    defaultSecondaryLimit: 75,
                    notes: "Límite estándar cada 5 horas"
                )
            ]

        case .gemini:
            return [
                PlanPreset(
                    id: "gem_pro",
                    provider: .gemini,
                    name: "Google AI Pro",
                    primaryLabel: "Diario (24h)",
                    primaryWindowKind: .dailyReset,
                    primaryWindowHours: 24,
                    defaultPrimaryLimit: 150,
                    defaultTokenBudget: 4_000_000,
                    secondaryLabel: "Semanal (7d)",
                    secondaryWindowKind: .weeklyRolling,
                    defaultSecondaryLimit: 800,
                    notes: "Gemini App + Gemini CLI con reinicio diario"
                ),
                PlanPreset(
                    id: "gem_ultra",
                    provider: .gemini,
                    name: "Google AI Ultra",
                    primaryLabel: "Diario (24h)",
                    primaryWindowKind: .dailyReset,
                    primaryWindowHours: 24,
                    defaultPrimaryLimit: 500,
                    defaultTokenBudget: 15_000_000,
                    secondaryLabel: "Semanal (7d)",
                    secondaryWindowKind: .weeklyRolling,
                    defaultSecondaryLimit: 3000,
                    notes: "Límites máximos diarios y Deep Think / Deep Research"
                ),
                PlanPreset(
                    id: "gem_api_free",
                    provider: .gemini,
                    name: "AI Studio Free",
                    primaryLabel: "RPD (24h)",
                    primaryWindowKind: .dailyReset,
                    primaryWindowHours: 24,
                    defaultPrimaryLimit: 1500,
                    defaultTokenBudget: 10_000_000,
                    secondaryLabel: "Semanal (7d)",
                    secondaryWindowKind: .weeklyRolling,
                    defaultSecondaryLimit: 8000,
                    notes: "Hasta 1,500 peticiones por día en Google AI Studio"
                ),
                PlanPreset(
                    id: "gem_free",
                    provider: .gemini,
                    name: "Gemini Free",
                    primaryLabel: "Diario (24h)",
                    primaryWindowKind: .dailyReset,
                    primaryWindowHours: 24,
                    defaultPrimaryLimit: 25,
                    defaultTokenBudget: 500_000,
                    secondaryLabel: "Semanal (7d)",
                    secondaryWindowKind: .weeklyRolling,
                    defaultSecondaryLimit: 120,
                    notes: "Cuota diaria gratuita de modelos Pro/Thinking"
                )
            ]
        }
    }

    static func defaultPreset(for provider: AIProviderID) -> PlanPreset {
        presets(for: provider).first!
    }
}

struct ProviderConfig: Codable, Equatable {
    var isEnabled: Bool = true
    var selectedPlanId: String
    var customPrimaryLimit: Int?
    var customSecondaryLimit: Int?
    var billingDayOfMonth: Int = 1 // 1...28 for monthly plans like Cursor

    // Manual calibration / sync with official web dashboard
    var syncedPercent: Double?
    var syncedAt: Date?
    var syncedBaseAutoPrompts: Int?
    var syncedResetAt: Date?
    var syncedBaseAutoPercent: Double?

    // Fixed weekly reset (Calendar weekday 1 = domingo ... 7 = sábado). nil = rolling 7 days
    var weeklyResetWeekday: Int?
    var weeklyResetHour: Int?

    // Timestamps of manually logged "+1" web prompts (automatically age out!)
    var manualPromptTimestamps: [Date] = []

    static func makeDefault(for provider: AIProviderID) -> ProviderConfig {
        ProviderConfig(
            isEnabled: true,
            selectedPlanId: PlanPreset.defaultPreset(for: provider).id,
            customPrimaryLimit: nil,
            customSecondaryLimit: nil,
            billingDayOfMonth: 1,
            syncedPercent: nil,
            syncedAt: nil,
            syncedBaseAutoPrompts: nil,
            syncedResetAt: nil,
            manualPromptTimestamps: []
        )
    }
}

enum QuotaSource: String {
    case official    // reported by the provider's server
    case calibrated  // synced by hand with the official dashboard
    case estimated   // computed from local logs

    var tag: String {
        switch self {
        case .official: return "OFICIAL"
        case .calibrated: return "SYNC"
        case .estimated: return "EST."
        }
    }

    var tagColor: Color {
        switch self {
        case .official: return Color(red: 0.16, green: 0.84, blue: 0.62)
        case .calibrated: return .cyan
        case .estimated: return Color.white.opacity(0.45)
        }
    }

    var help: String {
        switch self {
        case .official: return "Dato oficial informado por el servidor"
        case .calibrated: return "Sincronizado a mano con el panel oficial"
        case .estimated: return "Estimación a partir de los logs locales; puede diferir del panel oficial"
        }
    }
}

struct ServerReportedQuota: Sendable {
    let timestamp: Date
    let planType: String?
    let primaryUsedPercent: Double
    let primaryWindowMinutes: Int
    let primaryResetsAt: Date?
    let secondaryUsedPercent: Double?
    let secondaryWindowMinutes: Int?
    let secondaryResetsAt: Date?
}

struct UsageEvent: Sendable {
    let timestamp: Date
    let isUserPrompt: Bool
    let model: String
    let inputTokens: Int
    let outputTokens: Int
    let cacheTokens: Int
    let weight: Double

    var totalNonCacheTokens: Int {
        inputTokens + outputTokens
    }

    var totalAllTokens: Int {
        inputTokens + outputTokens + cacheTokens
    }
}

enum UsageHealthLevel: Int, Comparable {
    case calm = 0      // < 60%
    case moderate = 1  // 60% ..< 85%
    case critical = 2  // >= 85%

    static func < (lhs: UsageHealthLevel, rhs: UsageHealthLevel) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    var color: Color {
        switch self {
        case .calm: return Color(red: 0.16, green: 0.84, blue: 0.62)
        case .moderate: return Color(red: 0.97, green: 0.68, blue: 0.18)
        case .critical: return Color(red: 0.96, green: 0.31, blue: 0.35)
        }
    }

    var badgeText: String {
        switch self {
        case .calm: return "Estable"
        case .moderate: return "Moderado"
        case .critical: return "Crítico"
        }
    }
}

struct ProviderSnapshot: Identifiable {
    let provider: AIProviderID
    let plan: PlanPreset
    let isLocalSourceDetected: Bool
    let localSourceCountText: String
    /// Label of the primary window actually in use (server-reported when available)
    let primaryWindowLabel: String

    // Primary quota window (e.g. 5h block, 3h rolling, daily, or monthly)
    let primaryUsedPrompts: Int
    let primaryLimitPrompts: Int
    let primaryTokensIn: Int
    let primaryTokensOut: Int
    let primaryTokensCache: Int
    let primaryPercent: Double       // 0...100+
    let estimatedPercent: Double     // auto estimate before any manual calibration
    let primarySource: QuotaSource
    let primaryResetDate: Date?      // nil if shared Workspace pool or idle block

    // Secondary quota window (e.g. 7-day weekly or daily pace)
    let secondaryUsedPrompts: Int
    let secondaryLimitPrompts: Int
    let secondaryPercent: Double
    let secondaryResetDate: Date?
    let secondarySource: QuotaSource

    // Top active models seen in recent window
    let topModels: [String]
    let lastActivityDate: Date?
    let isCalibrated: Bool
    let paceWarning: String?

    var id: String { provider.rawValue }

    var effectivePercent: Double {
        min(max(primaryPercent, 0), 100)
    }

    var healthLevel: UsageHealthLevel {
        let peak = max(primaryPercent, secondaryPercent * 0.9)
        if peak >= 85 { return .critical }
        if peak >= 60 { return .moderate }
        return .calm
    }
}

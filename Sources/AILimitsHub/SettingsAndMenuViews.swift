import SwiftUI
import AppKit

struct MenuBarPopoverView: View {
    @ObservedObject var vm: HubViewModel
    let onClosePopover: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack {
                HStack(spacing: 7) {
                    Image(systemName: "gauge.with.dots.needle.67percent")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.cyan)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("AI Limits Hub")
                            .font(.system(size: 13, weight: .bold))
                        Text("Monitor de cuotas y reinicios")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Toggle("", isOn: $vm.isHUDVisible)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .help("Mostrar / Ocultar HUD flotante en escritorio")
            }

            if vm.isGhostClickThrough {
                Button {
                    vm.isGhostClickThrough = false
                } label: {
                    HStack {
                        Image(systemName: "lock.open.fill")
                        Text("Desactivar Modo Fantasma (Click-Through)")
                            .font(.system(size: 11.5, weight: .semibold))
                        Spacer()
                    }
                    .padding(8)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color.yellow.opacity(0.20))
                    )
                }
                .buttonStyle(.plain)
            }

            Divider()

            // Quick summary list of all enabled AIs right inside Menu Bar
            VStack(spacing: 7) {
                ForEach(vm.enabledSnapshots) { snap in
                    HStack(spacing: 8) {
                        CircularQuotaRing(
                            percent: snap.primaryPercent,
                            accent: snap.provider.accentColor,
                            secondaryAccent: snap.provider.secondaryAccentColor,
                            health: snap.healthLevel,
                            size: 20,
                            lineWidth: 2.6
                        )

                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 4) {
                                Text(snap.provider.displayName)
                                    .font(.system(size: 11.5, weight: .semibold))
                                Text(snap.plan.name)
                                    .font(.system(size: 9))
                                    .foregroundStyle(.secondary)
                            }
                            Text("\(snap.primaryWindowLabel) · \(HubViewModel.formatCountdown(to: snap.primaryResetDate, from: vm.now))")
                                .font(.system(size: 9.5, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Button("+1") {
                            vm.incrementManualPrompt(for: snap.provider)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)

                        Text("\(Int(round(snap.primaryPercent)))%")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundStyle(snap.healthLevel == .calm ? .primary : snap.healthLevel.color)
                            .frame(width: 40, alignment: .trailing)
                    }
                }
            }

            Divider()

            // HUD Controls
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Estilo del HUD")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Picker("", selection: $vm.displayMode) {
                        ForEach(HUDDisplayMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 205)
                    .controlSize(.small)
                }

                HStack {
                    Text("Opacidad")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                    Slider(value: $vm.hudOpacity, in: 0.45...1.0)
                        .controlSize(.small)
                    Text("\(Int(round(vm.hudOpacity * 100)))%")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .frame(width: 34, alignment: .trailing)
                }

                HStack(spacing: 5) {
                    Text("Posición:")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    ForEach(HUDCorner.allCases, id: \.rawValue) { corner in
                        Button(corner.label) {
                            vm.isHUDVisible = true
                            vm.onSnapToCorner?(corner)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }
                }
            }

            Divider()

            // Bottom Actions
            HStack {
                Button {
                    onClosePopover()
                    vm.onOpenSettingsWindow?()
                } label: {
                    Label("Configurar Planes...", systemImage: "slider.horizontal.3")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button {
                    vm.refreshNow()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Reescanear logs locales ahora")

                Spacer()

                Button("Salir") {
                    NSApplication.shared.terminate(nil)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(14)
        .frame(width: 350)
    }
}

// MARK: - Full Settings Window

struct SettingsWindowView: View {
    @ObservedObject var vm: HubViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Title Header
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(LinearGradient(colors: [.indigo, .cyan], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 42, height: 42)
                        Image(systemName: "gauge.with.dots.needle.67percent")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(.white)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Configuración de AI Limits Hub")
                            .font(.system(size: 17, weight: .bold))
                        Text("Personaliza tus planes, límites por ventana, día de corte y visualización del HUD en macOS.")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }

                // General HUD Preferences Box
                GroupBox("Apariencia y Barra de Menú") {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Toggle("Mostrar HUD flotante en escritorio", isOn: $vm.isHUDVisible)
                            Spacer()
                            Toggle("Siempre visible encima (Always on Top)", isOn: $vm.alwaysOnTop)
                        }

                        HStack {
                            Toggle("Modo Fantasma (los clics atraviesan el HUD)", isOn: $vm.isGhostClickThrough)
                            Spacer()
                            Picker("Texto en barra de menú:", selection: $vm.menuBarFormat) {
                                ForEach(MenuBarFormat.allCases) { fmt in
                                    Text(fmt.title).tag(fmt)
                                }
                            }
                            .frame(width: 290)
                        }
                    }
                    .padding(8)
                }

                // Per-Provider Configuration Cards
                Text("Servicios de IA Monitoreados")
                    .font(.system(size: 14, weight: .bold))

                ForEach(AIProviderID.allCases) { provider in
                    ProviderSettingsRow(provider: provider, vm: vm)
                }
            }
            .padding(20)
        }
        .frame(minWidth: 640, minHeight: 560)
    }
}

struct ProviderSettingsRow: View {
    let provider: AIProviderID
    @ObservedObject var vm: HubViewModel

    /// Calendar weekdays (1 = domingo) listed from Monday
    static let weekdayOrder = [2, 3, 4, 5, 6, 7, 1]

    static func weekdayName(_ weekday: Int) -> String {
        ["Domingo", "Lunes", "Martes", "Miércoles", "Jueves", "Viernes", "Sábado"][(weekday - 1) % 7]
    }

    var body: some View {
        let cfg = vm.config(for: provider)
        let presets = PlanPreset.presets(for: provider)
        let activePreset = presets.first(where: { $0.id == cfg.selectedPlanId }) ?? PlanPreset.defaultPreset(for: provider)
        let snap = vm.snapshots.first(where: { $0.provider == provider })

        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Image(systemName: provider.symbolName)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(provider.accentColor)
                        .frame(width: 26, height: 26)
                        .background(
                            RoundedRectangle(cornerRadius: 7)
                                .fill(provider.accentColor.opacity(0.15))
                        )

                    VStack(alignment: .leading, spacing: 1) {
                        Text(provider.displayName)
                            .font(.system(size: 13.5, weight: .bold))
                        Text("Fuente: \(provider.localSourceDescription)")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    if let snap = snap {
                        Text(snap.isLocalSourceDetected ? "● Fuente local activa" : "○ Modo contador/sync")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(snap.isLocalSourceDetected ? .green : .secondary)
                    }

                    Toggle("Mostrar", isOn: Binding(
                        get: { cfg.isEnabled },
                        set: { vm.setEnabled(provider, enabled: $0) }
                    ))
                    .toggleStyle(.switch)
                    .controlSize(.small)
                }

                Divider()

                HStack(spacing: 14) {
                    Picker("Plan:", selection: Binding(
                        get: { cfg.selectedPlanId },
                        set: { vm.selectPlan(for: provider, planId: $0) }
                    )) {
                        ForEach(presets) { preset in
                            Text(preset.name).tag(preset.id)
                        }
                    }
                    .frame(width: 230)

                    HStack(spacing: 6) {
                        Text("Límite (\(activePreset.primaryLabel)):")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)

                        Stepper(
                            value: Binding(
                                get: { cfg.customPrimaryLimit ?? activePreset.defaultPrimaryLimit },
                                set: { vm.setCustomPrimaryLimit(for: provider, limit: $0) }
                            ),
                            in: 5...20000,
                            step: 10
                        ) {
                            Text("\(cfg.customPrimaryLimit ?? activePreset.defaultPrimaryLimit) msgs")
                                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                        }
                    }

                    if activePreset.primaryWindowKind == .monthlyBillingDay {
                        Picker("Día reinicio:", selection: Binding(
                            get: { cfg.billingDayOfMonth },
                            set: { vm.setBillingDay(for: provider, day: $0) }
                        )) {
                            ForEach(1...28, id: \.self) { day in
                                Text("Día \(day)").tag(day)
                            }
                        }
                        .frame(width: 135)
                    }

                    if activePreset.secondaryWindowKind == .weeklyRolling || activePreset.primaryWindowKind == .weeklyRolling {
                        Picker("Semana reinicia:", selection: Binding(
                            get: { cfg.weeklyResetWeekday ?? 0 },
                            set: { vm.setWeeklyReset(for: provider, weekday: $0 == 0 ? nil : $0, hour: cfg.weeklyResetHour ?? 0) }
                        )) {
                            Text("Últimos 7 días").tag(0)
                            ForEach(Self.weekdayOrder, id: \.self) { day in
                                Text(Self.weekdayName(day)).tag(day)
                            }
                        }
                        .frame(width: 210)
                        .help("Día del reinicio semanal que muestra el panel oficial (p. ej. claude.ai → Uso)")

                        if cfg.weeklyResetWeekday != nil {
                            Picker("a las", selection: Binding(
                                get: { cfg.weeklyResetHour ?? 0 },
                                set: { vm.setWeeklyReset(for: provider, weekday: cfg.weeklyResetWeekday, hour: $0) }
                            )) {
                                ForEach(0..<24, id: \.self) { hour in
                                    Text(String(format: "%02d:00", hour)).tag(hour)
                                }
                            }
                            .frame(width: 110)
                        }
                    }

                    Spacer()
                }

                HStack {
                    Text(activePreset.notes)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)

                    Spacer()

                    if cfg.customPrimaryLimit != nil || cfg.syncedPercent != nil || !cfg.manualPromptTimestamps.isEmpty {
                        Button("Restablecer valores") {
                            vm.setCustomPrimaryLimit(for: provider, limit: nil)
                            vm.clearCalibration(for: provider)
                            vm.clearManualPrompts(for: provider)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }

                    if let url = provider.usagePortalURL {
                        Button("Abrir uso oficial ↗") {
                            NSWorkspace.shared.open(url)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }
                }
            }
            .padding(6)
        }
    }
}

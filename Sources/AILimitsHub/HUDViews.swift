import SwiftUI
import AppKit

struct VisualEffectGlass: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active // Keep rich dark vibrancy even when IDE/Browser has focus
        view.isEmphasized = true
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
        nsView.state = .active
    }
}

struct CircularQuotaRing: View {
    let percent: Double
    let accent: Color
    let secondaryAccent: Color
    let health: UsageHealthLevel
    var size: CGFloat = 24
    var lineWidth: CGFloat = 3.2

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
                .animation(.spring(response: 0.45, dampingFraction: 0.8), value: progress)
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
        .environment(\.colorScheme, .dark)
        .opacity(vm.hudOpacity)
    }
}

// MARK: - 1. Ultra-Compact Pill Strip Mode

struct PillHUDView: View {
    @ObservedObject var vm: HubViewModel

    var body: some View {
        HStack(spacing: 10) {
            // Live indicator dot
            Circle()
                .fill((vm.highestAlertSnapshot?.healthLevel ?? .calm).color)
                .frame(width: 7, height: 7)
                .shadow(color: (vm.highestAlertSnapshot?.healthLevel ?? .calm).color.opacity(0.8), radius: 4)

            if vm.enabledSnapshots.isEmpty {
                Text("Sin IAs activas")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
            } else {
                ForEach(vm.enabledSnapshots) { snap in
                    HStack(spacing: 6) {
                        CircularQuotaRing(
                            percent: snap.primaryPercent,
                            accent: snap.provider.accentColor,
                            secondaryAccent: snap.provider.secondaryAccentColor,
                            health: snap.healthLevel,
                            size: 18,
                            lineWidth: 2.5
                        )
                        VStack(alignment: .leading, spacing: 0) {
                            HStack(spacing: 3) {
                                Text(snap.provider.shortCode)
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white.opacity(0.92))
                                Text("\(Int(round(snap.effectivePercent)))%")
                                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(snap.healthLevel == .calm ? .white.opacity(0.85) : snap.healthLevel.color)
                            }
                            if snap.primaryResetDate != nil {
                                Text(HubViewModel.formatCompactCountdown(to: snap.primaryResetDate, from: vm.now))
                                    .font(.system(size: 8.5, weight: .medium, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.50))
                            }
                        }
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.white.opacity(0.05))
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
                .help("Pulsa doble Option (⌥) o mantén ⌥ + clic aquí para desactivar Modo Fantasma")
            } else {
                Button {
                    vm.displayMode = .compact
                } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.7))
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)
                .help("Expandir a modo tarjetas")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            ZStack {
                VisualEffectGlass(material: .hudWindow, blendingMode: .behindWindow)
                Color.black.opacity(0.38)
            }
        )
        .clipShape(Capsule(style: .continuous))
        .overlay(
            Capsule(style: .continuous)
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
}

// MARK: - 2. Compact & Detailed Cards HUD Mode

struct CardsHUDView: View {
    @ObservedObject var vm: HubViewModel
    let detailed: Bool

    var body: some View {
        VStack(spacing: 10) {
            headerBar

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
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 20))
                        .foregroundStyle(.white.opacity(0.5))
                    Text("Ningún proveedor activo en el HUD")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.75))
                    Button("Activar servicios") {
                        vm.onOpenSettingsWindow?()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
                .padding(.vertical, 18)
            } else {
                VStack(spacing: 8) {
                    ForEach(vm.enabledSnapshots) { snap in
                        ProviderHUDCard(
                            snap: snap,
                            now: vm.now,
                            detailed: detailed,
                            isCalibrating: vm.calibratingProvider == snap.provider,
                            onIncrement: { vm.incrementManualPrompt(for: snap.provider) },
                            onDecrement: { vm.decrementManualPrompt(for: snap.provider) },
                            onToggleCalibrate: {
                                withAnimation(.easeInOut(duration: 0.18)) {
                                    vm.calibratingProvider = (vm.calibratingProvider == snap.provider) ? nil : snap.provider
                                }
                            },
                            onSaveCalibration: { pct, mins in
                                vm.calibrate(provider: snap.provider, percent: pct, resetInMinutes: mins)
                                withAnimation(.easeInOut(duration: 0.18)) {
                                    vm.calibratingProvider = nil
                                }
                            },
                            onClearCalibration: {
                                vm.clearCalibration(for: snap.provider)
                                withAnimation(.easeInOut(duration: 0.18)) {
                                    vm.calibratingProvider = nil
                                }
                            }
                        )
                    }
                }
            }

            footerBar
        }
        .padding(12)
        .frame(width: detailed ? 386 : 336)
        .background(
            ZStack {
                VisualEffectGlass(material: .hudWindow, blendingMode: .behindWindow)
                LinearGradient(
                    colors: [
                        Color(red: 0.07, green: 0.08, blue: 0.12).opacity(0.68),
                        Color(red: 0.04, green: 0.05, blue: 0.08).opacity(0.82)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [.white.opacity(0.22), .white.opacity(0.05)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
    }

    private var headerBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill((vm.highestAlertSnapshot?.healthLevel ?? .calm).color.opacity(0.22))
                        .frame(width: 18, height: 18)
                    Circle()
                        .fill((vm.highestAlertSnapshot?.healthLevel ?? .calm).color)
                        .frame(width: 7, height: 7)
                }
                Text("AI LIMITS HUD")
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .tracking(0.8)
                    .foregroundStyle(.white.opacity(0.92))
            }

            Spacer()

            // Mode switcher buttons
            HStack(spacing: 2) {
                ForEach(HUDDisplayMode.allCases) { mode in
                    Button {
                        vm.displayMode = mode
                    } label: {
                        Image(systemName: mode.icon)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(vm.displayMode == mode ? .white : .white.opacity(0.45))
                            .frame(width: 22, height: 20)
                            .background(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(vm.displayMode == mode ? Color.white.opacity(0.16) : Color.clear)
                            )
                    }
                    .buttonStyle(.plain)
                    .help("Vista \(mode.title)")
                }
            }
            .padding(2)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.white.opacity(0.06))
            )

            // Ghost click-through button
            Button {
                vm.isGhostClickThrough.toggle()
            } label: {
                Image(systemName: vm.isGhostClickThrough ? "lock.fill" : "hand.tap")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(vm.isGhostClickThrough ? .yellow : .white.opacity(0.65))
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(Color.white.opacity(0.07)))
            }
            .buttonStyle(.plain)
            .help("Modo Fantasma: los clics atraviesan el HUD (se desbloquea desde el icono en barra de menú)")

            // Settings button
            Button {
                vm.onOpenSettingsWindow?()
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.68))
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(Color.white.opacity(0.07)))
            }
            .buttonStyle(.plain)
            .help("Configurar planes, límites y apariencia")

            // Hide HUD button
            Button {
                vm.isHUDVisible = false
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(.white.opacity(0.55))
                    .frame(width: 20, height: 20)
                    .background(Circle().fill(Color.white.opacity(0.06)))
            }
            .buttonStyle(.plain)
            .help("Ocultar HUD flotante (sigue activo en la barra de menú)")
        }
    }

    private var footerBar: some View {
        HStack(spacing: 6) {
            Image(systemName: vm.isScanning ? "arrow.triangle.2.circlepath" : "checkmark.circle.fill")
                .font(.system(size: 9.5))
                .foregroundStyle(vm.isScanning ? .cyan : .green.opacity(0.75))

            Text(vm.isScanning ? "Actualizando logs..." : "Lectura en vivo · \(Self.timeFormatter.string(from: vm.lastScanDate))")
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.45))

            Spacer()

            Button {
                vm.refreshNow()
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 9, weight: .bold))
                    Text("Refrescar")
                        .font(.system(size: 9.5, weight: .semibold))
                }
                .foregroundStyle(.white.opacity(0.68))
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(
                    Capsule().fill(Color.white.opacity(0.07))
                )
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 2)
    }

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()
}

// MARK: - Individual AI Provider HUD Card

struct ProviderHUDCard: View {
    let snap: ProviderSnapshot
    let now: Date
    let detailed: Bool
    let isCalibrating: Bool
    let onIncrement: () -> Void
    let onDecrement: () -> Void
    let onToggleCalibrate: () -> Void
    let onSaveCalibration: (Double, Int?) -> Void
    let onClearCalibration: () -> Void

    @State private var draftPercent: Double = 50
    @State private var draftResetMinutes: Int = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            // Top Row: Icon + Name + Plan Badge + Percentage + Countdown
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    snap.provider.accentColor.opacity(0.32),
                                    snap.provider.secondaryAccentColor.opacity(0.14)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 28, height: 28)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(snap.provider.accentColor.opacity(0.45), lineWidth: 0.8)
                        )

                    Image(systemName: snap.provider.symbolName)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(snap.provider.secondaryAccentColor)
                }

                VStack(alignment: .leading, spacing: 1.5) {
                    HStack(spacing: 5) {
                        Text(snap.provider.displayName)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white.opacity(0.95))

                        Text(snap.plan.name)
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.72))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(
                                Capsule().fill(Color.white.opacity(0.09))
                            )

                        if snap.isLocalSourceDetected {
                            Circle()
                                .fill(Color.green.opacity(0.85))
                                .frame(width: 5, height: 5)
                                .help(snap.localSourceCountText)
                        }
                    }

                    HStack(spacing: 5) {
                        Text(snap.plan.primaryLabel)
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.52))

                        Text("·")
                            .foregroundStyle(.white.opacity(0.35))

                        HStack(spacing: 3) {
                            Image(systemName: "timer")
                                .font(.system(size: 8.5))
                            Text(HubViewModel.formatCountdown(to: snap.primaryResetDate, from: now))
                                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        }
                        .foregroundStyle(snap.primaryResetDate != nil ? .white.opacity(0.78) : .white.opacity(0.42))
                    }
                }

                Spacer(minLength: 4)

                // Right Column: Big % + Quick +1 / Sync controls
                VStack(alignment: .trailing, spacing: 2) {
                    HStack(spacing: 3) {
                        if snap.isCalibrated {
                            Image(systemName: "scope")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.cyan.opacity(0.85))
                                .help("Porcentaje sincronizado manualmente con el panel oficial")
                        }
                        Text("\(Int(round(snap.primaryPercent)))%")
                            .font(.system(size: 15, weight: .heavy, design: .monospaced))
                            .foregroundStyle(percentTextColor)
                    }

                    HStack(spacing: 3) {
                        Button(action: onDecrement) {
                            Text("-1")
                                .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.55))
                                .padding(.horizontal, 4.5)
                                .padding(.vertical, 1.5)
                                .background(RoundedRectangle(cornerRadius: 4).fill(Color.white.opacity(0.06)))
                        }
                        .buttonStyle(.plain)
                        .help("Restar 1 mensaje manual")

                        Button(action: onIncrement) {
                            Text("+1")
                                .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.9))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(RoundedRectangle(cornerRadius: 4).fill(snap.provider.accentColor.opacity(0.35)))
                        }
                        .buttonStyle(.plain)
                        .help("Registrar +1 prompt enviado en la versión Web")

                        Button {
                            draftPercent = min(max(round(snap.primaryPercent), 0), 100)
                            if let reset = snap.primaryResetDate {
                                draftResetMinutes = max(0, Int(round(reset.timeIntervalSince(now) / 60.0)))
                            } else {
                                draftResetMinutes = 0
                            }
                            onToggleCalibrate()
                        } label: {
                            Image(systemName: "slider.horizontal.2.square")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(isCalibrating ? .cyan : .white.opacity(0.6))
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1.5)
                                .background(RoundedRectangle(cornerRadius: 4).fill(Color.white.opacity(0.07)))
                        }
                        .buttonStyle(.plain)
                        .help("Sincronizar % exacto y tiempo de reinicio")
                    }
                }
            }

            // Dual Quota Progress Bars
            VStack(spacing: 4) {
                GeometryReader { geo in
                    let width = geo.size.width
                    let fillRatio = min(max(snap.primaryPercent / 100.0, 0.0), 1.0)
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.09))
                            .frame(height: 6)

                        Capsule()
                            .fill(barGradient)
                            .frame(width: max(fillRatio > 0 ? 5 : 0, width * fillRatio), height: 6)
                            .shadow(color: barGlowColor.opacity(0.55), radius: 3, x: 0, y: 0)
                            .animation(.spring(response: 0.45, dampingFraction: 0.82), value: fillRatio)
                    }
                }
                .frame(height: 6)

                // Secondary subtle bar (Weekly / Daily pace)
                HStack(spacing: 6) {
                    Text("\(snap.plan.secondaryLabel): \(Int(round(min(snap.secondaryPercent, 999))))%")
                        .font(.system(size: 8.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.46))

                    GeometryReader { geo in
                        let w = geo.size.width
                        let secRatio = min(max(snap.secondaryPercent / 100.0, 0.0), 1.0)
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.white.opacity(0.06))
                                .frame(height: 3)
                            Capsule()
                                .fill(snap.provider.secondaryAccentColor.opacity(0.65))
                                .frame(width: w * secRatio, height: 3)
                        }
                        .frame(maxHeight: .infinity, alignment: .center)
                    }
                    .frame(height: 8)

                    Text("\(snap.primaryUsedPrompts)/\(snap.primaryLimitPrompts) msgs")
                        .font(.system(size: 8.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.50))
                }
            }

            // Detailed Telemetry Section
            if detailed {
                VStack(alignment: .leading, spacing: 4) {
                    if snap.primaryTokensIn > 0 || snap.primaryTokensOut > 0 || snap.primaryTokensCache > 0 {
                        HStack(spacing: 8) {
                            Label("In \(HubViewModel.formatTokens(snap.primaryTokensIn))", systemImage: "arrow.down.circle")
                            Label("Out \(HubViewModel.formatTokens(snap.primaryTokensOut))", systemImage: "arrow.up.circle")
                            if snap.primaryTokensCache > 0 {
                                Label("Cache \(HubViewModel.formatTokens(snap.primaryTokensCache))", systemImage: "bolt.horizontal.circle")
                            }
                        }
                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.62))
                    }

                    HStack(spacing: 4) {
                        if !snap.topModels.isEmpty {
                            ForEach(snap.topModels, id: \.self) { m in
                                Text(m)
                                    .font(.system(size: 8.5, weight: .semibold))
                                    .foregroundStyle(snap.provider.secondaryAccentColor)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1.5)
                                    .background(
                                        Capsule().fill(snap.provider.accentColor.opacity(0.16))
                                    )
                            }
                        }
                        Spacer(minLength: 2)
                        Text(snap.localSourceCountText)
                            .font(.system(size: 8.5))
                            .foregroundStyle(.white.opacity(0.40))
                            .lineLimit(1)
                    }
                }
                .padding(.top, 1)
            }

            // Pace Warning Banner if burning too fast
            if let warning = snap.paceWarning {
                HStack(spacing: 5) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 9))
                    Text(warning)
                        .font(.system(size: 9.5, weight: .semibold))
                }
                .foregroundStyle(snap.healthLevel == .critical ? Color(red: 1.0, green: 0.55, blue: 0.55) : Color(red: 0.99, green: 0.80, blue: 0.35))
                .padding(.horizontal, 7)
                .padding(.vertical, 3.5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill((snap.healthLevel == .critical ? Color.red : Color.orange).opacity(0.14))
                )
            }

            // Inline Calibration Drawer
            if isCalibrating {
                VStack(alignment: .leading, spacing: 6) {
                    Divider().background(Color.white.opacity(0.12))

                    HStack {
                        Text("Sincronizar uso actual:")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.85))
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
                            .foregroundStyle(.white.opacity(0.65))

                        ForEach([30, 60, 120, 180, 240, 300], id: \.self) { mins in
                            Button {
                                draftResetMinutes = mins
                            } label: {
                                Text(mins < 60 ? "\(mins)m" : "\(mins / 60)h")
                                    .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(draftResetMinutes == mins ? .black : .white.opacity(0.8))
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
                            Button("Ver panel oficial ↗") {
                                NSWorkspace.shared.open(url)
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.cyan.opacity(0.85))
                        }
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white.opacity(0.045))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(borderColor, lineWidth: 0.9)
                )
        )
    }

    private var percentTextColor: Color {
        switch snap.healthLevel {
        case .calm: return .white.opacity(0.95)
        case .moderate: return Color(red: 0.99, green: 0.76, blue: 0.24)
        case .critical: return Color(red: 0.99, green: 0.38, blue: 0.40)
        }
    }

    private var borderColor: Color {
        switch snap.healthLevel {
        case .calm: return Color.white.opacity(0.08)
        case .moderate: return Color.orange.opacity(0.32)
        case .critical: return Color.red.opacity(0.45)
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

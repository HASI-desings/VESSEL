import AppKit
import SwiftUI
import VesselCore

/// First-run flow: Welcome → System Check → Wine Runtime → Game Porting Toolkit → Ready.
/// Progress is persisted after every step so quitting halfway resumes exactly here.
struct OnboardingView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ZStack {
            AuroraBackground(intensity: 1)
            VStack(spacing: 0) {
                header
                Spacer(minLength: 20)
                ZStack {
                    switch model.onboarding.step {
                    case .welcome: WelcomeStep().transition(stepTransition)
                    case .systemCheck: SystemCheckStep().transition(stepTransition)
                    case .runtime: RuntimeStep().transition(stepTransition)
                    case .toolkit: ToolkitStep().transition(stepTransition)
                    case .finish: FinishStep().transition(stepTransition)
                    }
                }
                .frame(maxWidth: 720)
                .animation(Theme.spring, value: model.onboarding.step)
                Spacer(minLength: 20)
            }
            .padding(40)
        }
        .preferredColorScheme(.dark)
    }

    private var stepTransition: AnyTransition {
        .asymmetric(insertion: .opacity.combined(with: .offset(x: 60)).combined(with: .scale(scale: 0.98)),
                    removal: .opacity.combined(with: .offset(x: -60)))
    }

    private var header: some View {
        HStack {
            Wordmark(size: 16)
            Spacer()
            StepIndicator(current: model.onboarding.step)
        }
    }
}

struct StepIndicator: View {
    let current: OnboardingStep
    var body: some View {
        HStack(spacing: 8) {
            ForEach(OnboardingStep.allCases, id: \.self) { step in
                Capsule()
                    .fill(step <= current ? AnyShapeStyle(Theme.emberGradient) : AnyShapeStyle(Color.white.opacity(0.12)))
                    .frame(width: step == current ? 34 : 14, height: 5)
                    .animation(Theme.spring, value: current)
                    .help(step.title)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(current.index + 1) of \(OnboardingStep.allCases.count): \(current.title)")
    }
}

/// Shared layout for steps: overline, big title, body, content, footer buttons.
struct StepScaffold<Content: View, Footer: View>: View {
    let overline: String
    let title: String
    let message: String
    var titleID: String = ""
    @ViewBuilder var content: Content
    @ViewBuilder var footer: Footer

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            VStack(alignment: .leading, spacing: 12) {
                Overline(text: overline)
                Text(title)
                    .font(Theme.display(40))
                    .foregroundStyle(Theme.bone)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier(titleID)
                Text(message)
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.ash)
                    .fixedSize(horizontal: false, vertical: true)
            }
            content
            HStack(spacing: 12) { footer }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Welcome

struct WelcomeStep: View {
    @EnvironmentObject private var model: AppModel
    @State private var appear = false

    var body: some View {
        VStack(alignment: .leading, spacing: 30) {
            VesselGlyph()
                .frame(width: 84, height: 84)
                .scaleEffect(appear ? 1 : 0.6)
                .opacity(appear ? 1 : 0)
            VStack(alignment: .leading, spacing: 14) {
                Text("Windows games.\nOn your Mac.")
                    .font(Theme.display(52))
                    .foregroundStyle(Theme.bone)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("onboarding.welcome.title")
                Text("\(AppIdentity.name) runs Windows games on your Mac using Wine and D3DMetal. Setup takes a few minutes — we'll check your Mac, download the Wine runtime and, optionally, plug in D3DMetal for faster graphics.")
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.ash)
                    .frame(maxWidth: 560, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .offset(y: appear ? 0 : 24)
            .opacity(appear ? 1 : 0)
            HStack(spacing: 14) {
                Button("Get Started") { model.goToOnboardingStep(.systemCheck) }
                    .buttonStyle(EmberButtonStyle(large: true))
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("onboarding.getStarted")
                Text("Steam · Epic · GOG · EA · Ubisoft · Battle.net · any .exe")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.smoke)
            }
            .opacity(appear ? 1 : 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear { withAnimation(.spring(response: 0.8, dampingFraction: 0.8).delay(0.1)) { appear = true } }
    }
}

// MARK: - System check

struct SystemCheckStep: View {
    @EnvironmentObject private var model: AppModel
    @State private var revealed = 0

    var body: some View {
        let report = model.system
        StepScaffold(overline: "Step 1 · Your Mac",
                     title: report.hasBlocker ? "This Mac can't run \(AppIdentity.name)" : "System check",
                     message: report.hasBlocker
                        ? "Game Porting Toolkit requires Apple Silicon (M1 or newer) and macOS 14 Sonoma or later."
                        : "Making sure everything Windows games need is in place.",
                     titleID: "onboarding.systemCheck.title") {
            VStack(spacing: 10) {
                ForEach(Array(report.items.enumerated()), id: \.element.id) { index, item in
                    CheckRow(item: item, revealed: index < revealed) {
                        if item.kind == .rosetta && item.status != .passed {
                            Button(model.rosettaInstalling ? "Installing…" : "Install Rosetta") { model.installRosetta() }
                                .buttonStyle(EmberButtonStyle())
                                .disabled(model.rosettaInstalling)
                        }
                    }
                }
            }
            .glassPanel(padding: 14)
            if !report.isAppleSilicon {
                ErrorCard(message: "Intel Macs are not supported.",
                          suggestion: "Apple's D3DMetal only exists for Apple Silicon. \(AppIdentity.name) will not continue on this Mac.")
            }
        } footer: {
            Button("Back") { model.goToOnboardingStep(.welcome) }
                .buttonStyle(GhostButtonStyle())
                .accessibilityIdentifier("onboarding.back")
            Button("Re-check") {
                model.refreshSystem()
                revealed = 0
                reveal()
            }
            .buttonStyle(GhostButtonStyle())
            Spacer()
            Button("Continue") { model.goToOnboardingStep(.runtime) }
                .buttonStyle(EmberButtonStyle())
                .keyboardShortcut(.defaultAction)
                .disabled(!report.canContinue)
                .accessibilityIdentifier("onboarding.continue")
        }
        .onAppear(perform: reveal)
    }

    private func reveal() {
        for i in 0...model.system.items.count {
            withAnimation(Theme.spring.delay(Double(i) * 0.18)) { revealed = max(revealed, i) }
        }
    }
}

struct CheckRow<Accessory: View>: View {
    let item: SystemCheckItem
    let revealed: Bool
    @ViewBuilder var accessory: Accessory

    var color: Color {
        switch item.status {
        case .passed: return Theme.ion
        case .warning: return Theme.warning
        case .failed: return Theme.danger
        }
    }
    var symbol: String {
        switch item.status {
        case .passed: return "checkmark"
        case .warning: return "exclamationmark"
        case .failed: return "xmark"
        }
    }

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(color.opacity(0.15)).frame(width: 34, height: 34)
                if revealed {
                    Image(systemName: symbol).font(.system(size: 13, weight: .black)).foregroundStyle(color)
                        .transition(.scale.combined(with: .opacity))
                } else {
                    EmberSpinner(size: 14)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.bone)
                Text(item.detail).font(.system(size: 12)).foregroundStyle(Theme.ash)
            }
            Spacer()
            if revealed { accessory }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Runtime

struct RuntimeStep: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        let manifest = RuntimeManifest.pinned
        StepScaffold(overline: "Step 2 · Wine runtime",
                     title: model.isRuntimeInstalled ? "Wine is ready" : "Download the Wine runtime",
                     message: model.hasBundledRuntime
                        ? "\(manifest.displayName) and DXVK are included with \(AppIdentity.name) — nothing to download. They're checked against pinned SHA-256 checksums and unpacked in a few seconds."
                        : "\(manifest.displayName) from \(manifest.sourceName) — about \(manifest.sizeBytes.byteString). The download is verified with a pinned SHA-256 checksum and resumes automatically if interrupted.",
                     titleID: "onboarding.runtime.title") {
            VStack(alignment: .leading, spacing: 16) {
                if model.isRuntimeInstalled {
                    HStack(spacing: 12) {
                        Image(systemName: "checkmark.seal.fill").font(.system(size: 26)).foregroundStyle(Theme.ion)
                        VStack(alignment: .leading) {
                            Text(model.runtimeInfo?.wineVersionString ?? manifest.displayName)
                                .font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.bone)
                            Text("Installed and verified").font(.system(size: 12)).foregroundStyle(Theme.ash)
                        }
                    }
                } else if let phase = model.runtimePhase {
                    RuntimeProgressView(phase: phase)
                } else {
                    HStack(spacing: 12) {
                        Image(systemName: "shippingbox.fill").font(.system(size: 24)).foregroundStyle(Theme.solar)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(model.hasPartialRuntimeDownload ? "A previous download will be resumed" : "Not downloaded yet")
                                .font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.bone)
                            Text("SHA-256 \(manifest.sha256.prefix(16))…").font(Theme.mono).foregroundStyle(Theme.smoke)
                        }
                    }
                }
                if let error = model.runtimeError {
                    ErrorCard(message: error.message, suggestion: error.suggestion, retry: { model.installRuntime() })
                }
            }
            .glassPanel()
            .onAppear {
                // Bundled runtime: no reason to make the user click anything.
                if model.hasBundledRuntime, !model.isRuntimeInstalled, model.runtimePhase == nil, model.runtimeError == nil,
                   !model.isUITesting {
                    model.installRuntime()
                }
            }
        } footer: {
            Button("Back") { model.goToOnboardingStep(.systemCheck) }
                .buttonStyle(GhostButtonStyle())
                .accessibilityIdentifier("onboarding.back")
            Spacer()
            if model.isRuntimeInstalled {
                Button("Continue") { model.goToOnboardingStep(.toolkit) }
                    .buttonStyle(EmberButtonStyle())
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("onboarding.continue")
            } else if model.runtimePhase != nil {
                Button("Pause") { model.cancelRuntimeInstall() }
                    .buttonStyle(GhostButtonStyle())
            } else {
                Button(model.hasBundledRuntime ? "Install Wine" : (model.hasPartialRuntimeDownload ? "Resume Download" : "Download Wine")) { model.installRuntime() }
                    .buttonStyle(EmberButtonStyle())
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("onboarding.runtime.download")
            }
        }
    }
}

struct RuntimeProgressView: View {
    let phase: RuntimeInstallPhase

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(phase.label.uppercased()).font(Theme.label(11, weight: .bold)).tracking(1.5).foregroundStyle(Theme.solar)
                Spacer()
                if case .downloading(let p) = phase {
                    Text(detail(p)).font(Theme.mono).foregroundStyle(Theme.ash).monospacedDigit()
                        .contentTransition(.numericText())
                }
            }
            if case .downloading(let p) = phase {
                EmberProgressBar(value: p.fraction, height: 8)
            } else {
                EmberProgressBar(value: nil, height: 8)
            }
            HStack(spacing: 18) {
                stage("Download", active: isDownloading, done: !isDownloading)
                stage("Verify", active: phase == .verifying, done: [.extracting, .validating].contains(phase))
                stage("Unpack", active: phase == .extracting, done: phase == .validating)
                stage("Test", active: phase == .validating, done: false)
            }
        }
    }

    private var isDownloading: Bool {
        if case .downloading = phase { return true }
        return false
    }

    private func detail(_ p: DownloadProgress) -> String {
        let percent = Int((p.fraction ?? 0) * 100)
        let speed = p.bytesPerSecond > 0 ? " · \(Int64(p.bytesPerSecond).byteString)/s" : ""
        return "\(percent)% · \(p.receivedBytes.byteString)\(speed)"
    }

    private func stage(_ title: String, active: Bool, done: Bool) -> some View {
        HStack(spacing: 6) {
            Circle().fill(done ? Theme.ion : (active ? Theme.solar : Color.white.opacity(0.15))).frame(width: 7, height: 7)
            Text(title).font(.system(size: 11, weight: .medium)).foregroundStyle(active || done ? Theme.bone : Theme.smoke)
        }
    }
}

// MARK: - Game Porting Toolkit

struct ToolkitStep: View {
    @EnvironmentObject private var model: AppModel
    @State private var dropTargeted = false

    var body: some View {
        StepScaffold(overline: "Step 3 · D3DMetal (optional)",
                     title: model.isToolkitInstalled ? "D3DMetal is connected" : "Add D3DMetal graphics",
                     message: "DirectX 10/11 games already work through the included DXVK. D3DMetal (from Apple's Game Porting Toolkit) adds DirectX 12 and extra speed — if you have the toolkit .dmg or a folder containing D3DMetal, drop it here. Otherwise just skip.",
                     titleID: "onboarding.toolkit.title") {
            VStack(alignment: .leading, spacing: 14) {
                if model.isToolkitInstalled {
                    HStack(spacing: 12) {
                        Image(systemName: "cpu.fill").font(.system(size: 24)).foregroundStyle(Theme.ion)
                        Text("Game Porting Toolkit \(model.runtimeInfo?.gptk?.version ?? "") imported")
                            .font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.bone)
                    }
                } else {
                    instruction(1, "Drop a Game Porting Toolkit .dmg (2.0+) or any folder that contains D3DMetal.framework.")
                    instruction(2, "\(AppIdentity.name) mounts it, finds redist/lib and verifies the libraries automatically.")
                    dropZone
                }
                if let error = model.toolkitError {
                    ErrorCard(message: error.message, suggestion: error.suggestion, dismiss: { model.toolkitError = nil })
                }
            }
            .glassPanel()
        } footer: {
            Button("Back") { model.goToOnboardingStep(.runtime) }
                .buttonStyle(GhostButtonStyle())
                .accessibilityIdentifier("onboarding.back")
            Spacer()
            if model.isToolkitInstalled {
                Button("Continue") { model.goToOnboardingStep(.finish) }
                    .buttonStyle(EmberButtonStyle())
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("onboarding.continue")
            } else {
                Button("Skip for now") {
                    model.onboarding.toolkitSkipped = true
                    model.goToOnboardingStep(.finish)
                }
                .buttonStyle(GhostButtonStyle())
                .help("Games use the included DXVK. You can add D3DMetal later in Settings.")
                .accessibilityIdentifier("onboarding.skip")
            }
        }
    }

    private func instruction(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)")
                .font(Theme.label(12, weight: .black))
                .foregroundStyle(Theme.void)
                .frame(width: 22, height: 22)
                .background(Circle().fill(Theme.emberGradient))
            Text(text).font(.system(size: 13)).foregroundStyle(Theme.bone)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var dropZone: some View {
        VStack(spacing: 10) {
            if model.toolkitImporting {
                EmberSpinner(size: 26)
                Text("Mounting and validating…").font(.system(size: 13)).foregroundStyle(Theme.ash)
            } else {
                Image(systemName: "arrow.down.doc.fill").font(.system(size: 28)).foregroundStyle(Theme.solar)
                Text("Drop the toolkit .dmg or D3DMetal folder here").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.bone)
                Button("Choose File…") {
                    if let url = Panels.pickFileOrFolder(title: "Choose the Game Porting Toolkit .dmg or its folder",
                                                         types: Panels.diskImages + [.folder]) {
                        model.importToolkit(from: url)
                    }
                }
                .buttonStyle(GhostButtonStyle())
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(dropTargeted ? Theme.ember : Theme.hairlineStrong,
                              style: StrokeStyle(lineWidth: 1.5, dash: [7, 6]))
                .background(RoundedRectangle(cornerRadius: 16).fill(dropTargeted ? Theme.ember.opacity(0.08) : .clear))
        )
        .animation(Theme.snappy, value: dropTargeted)
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first else { return false }
            model.importToolkit(from: url)
            return true
        } isTargeted: { dropTargeted = $0 }
    }
}

// MARK: - Finish

struct FinishStep: View {
    @EnvironmentObject private var model: AppModel
    @State private var burst = false

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            ZStack {
                ForEach(0..<12, id: \.self) { i in
                    Capsule()
                        .fill(Theme.emberGradient)
                        .frame(width: 3, height: burst ? 26 : 4)
                        .offset(y: burst ? -64 : -30)
                        .rotationEffect(.degrees(Double(i) * 30))
                        .opacity(burst ? 0.9 : 0)
                }
                VesselGlyph().frame(width: 70, height: 70)
            }
            .frame(width: 150, height: 150)
            Overline(text: "All set")
            Text("Your vessel is ready.")
                .font(Theme.display(46))
                .foregroundStyle(Theme.bone)
                .accessibilityIdentifier("onboarding.finish.title")
            Text(model.isToolkitInstalled
                 ? "D3DMetal is active. Next: install Steam or another launcher, run an installer, or import a game folder."
                 : "DirectX 10/11 games run through the included DXVK. Add D3DMetal any time in Settings → Runtime for DirectX 12 and extra speed.")
                .font(.system(size: 15)).foregroundStyle(Theme.ash)
                .fixedSize(horizontal: false, vertical: true)
            Button("Enter Library") { model.finishOnboarding() }
                .buttonStyle(EmberButtonStyle(large: true))
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("onboarding.enterLibrary")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear { withAnimation(.spring(response: 0.7, dampingFraction: 0.55).delay(0.15)) { burst = true } }
    }
}

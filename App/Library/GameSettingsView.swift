import SwiftUI
import VesselCore

/// Per-game launch settings, edited on a draft and saved on Done.
struct GameSettingsView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var draft: Game
    @State private var newKey = ""
    @State private var newValue = ""

    init(game: Game) {
        _draft = State(initialValue: game)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Overline(text: "Game settings")
                    Text(draft.name).font(Theme.display(22)).foregroundStyle(Theme.bone).lineLimit(1)
                }
                Spacer()
            }
            .padding(24)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    group("General") {
                        labeled("Name") { TextField("Name", text: $draft.name).vesselField() }
                        labeled("Executable") {
                            HStack {
                                Text(draft.executablePath).font(Theme.mono).foregroundStyle(Theme.ash)
                                    .lineLimit(1).truncationMode(.middle)
                                Spacer()
                                Button("Change…") {
                                    if let url = Panels.pickFile(title: "Choose the game's executable", types: Panels.windowsPrograms,
                                                                 directoryURL: draft.installFolder) {
                                        draft.executablePath = url.path
                                    }
                                }
                                .buttonStyle(GhostButtonStyle())
                            }
                        }
                        labeled("Bottle") {
                            Picker("", selection: $draft.bottleID) {
                                ForEach(model.bottles) { Text($0.name).tag($0.id) }
                            }
                            .labelsHidden()
                        }
                    }

                    group("Graphics") {
                        labeled("Backend") {
                            Picker("", selection: $draft.settings.backend) {
                                ForEach(GraphicsBackend.allCases) { Text($0.displayName).tag($0) }
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                        }
                        if draft.settings.backend == .d3dMetal && !model.isToolkitInstalled {
                            Text("D3DMetal isn't imported yet, so this game runs with DXVK (DirectX 10/11 → Vulkan).")
                                .font(.system(size: 11)).foregroundStyle(Theme.warning)
                        }
                        toggle("Retina mode", "Render at full Retina resolution (sharper, slower).", $draft.settings.retinaMode)
                        toggle("Metal performance HUD", "Show FPS, GPU time and memory over the game.", $draft.settings.metalHUD)
                        toggle("Advertise AVX", "Lets games that require AVX instructions start (macOS 15+ Rosetta).", $draft.settings.advertiseAVX)
                    }

                    group("Display") {
                        labeled("Mode") {
                            Picker("", selection: $draft.settings.windowMode) {
                                ForEach(WindowMode.allCases) { Text($0.displayName).tag($0) }
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                        }
                        Text(draft.settings.windowMode == .desktop
                             ? "Recommended. The game fills your screen without changing the display resolution — fixes black or partly-drawn screens."
                             : draft.settings.windowMode == .fullscreen
                                ? "The game's own fullscreen. If the picture is black or only partly visible, use Fullscreen window."
                                : "A window at the resolution below.")
                            .font(.system(size: 11)).foregroundStyle(Theme.smoke)
                        if draft.settings.windowMode == .windowed {
                            labeled("Resolution") {
                                TextField("1920x1080", text: $draft.settings.virtualDesktopResolution).vesselField().frame(width: 160)
                            }
                        }
                    }

                    group("Performance") {
                        toggle("ESync", "Event synchronisation — usually faster.", $draft.settings.esync)
                        toggle("MSync", "Mach-port synchronisation — fastest on macOS when supported.", $draft.settings.msync)
                        toggle("Verbose Wine logging", "Adds detailed debug output to the log (slower).", $draft.settings.verboseLogging)
                    }

                    group("Advanced") {
                        labeled("Launch arguments") {
                            TextField("-windowed -skipintro", text: $draft.settings.launchArguments).vesselField()
                                .accessibilityIdentifier("settings.launchArguments")
                        }
                        labeled("Environment") {
                            VStack(alignment: .leading, spacing: 8) {
                                ForEach(draft.settings.environment.keys.sorted(), id: \.self) { key in
                                    HStack {
                                        Text("\(key)=\(draft.settings.environment[key] ?? "")").font(Theme.mono).foregroundStyle(Theme.bone)
                                        Spacer()
                                        Button { draft.settings.environment[key] = nil } label: { Image(systemName: "minus.circle.fill") }
                                            .buttonStyle(.plain).foregroundStyle(Theme.danger)
                                    }
                                }
                                HStack {
                                    TextField("NAME", text: $newKey).vesselField().frame(width: 150)
                                    TextField("value", text: $newValue).vesselField()
                                    Button("Add") {
                                        let key = newKey.trimmingCharacters(in: .whitespaces)
                                        guard !key.isEmpty else { return }
                                        draft.settings.environment[key] = newValue
                                        newKey = ""; newValue = ""
                                    }
                                    .buttonStyle(GhostButtonStyle())
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }

            HStack {
                Button("Reset to Defaults") { draft.settings = GameSettings() }
                    .buttonStyle(GhostButtonStyle())
                Spacer()
                Button("Cancel") { dismiss() }.buttonStyle(GhostButtonStyle()).keyboardShortcut(.cancelAction)
                Button("Done") {
                    model.update(draft)
                    dismiss()
                }
                .buttonStyle(EmberButtonStyle())
                .keyboardShortcut(.defaultAction)
            }
            .padding(20)
            .background(Theme.abyss)
        }
        .frame(width: 620, height: 680)
        .background(Theme.basalt)
        .preferredColorScheme(.dark)
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Overline(text: title, color: Theme.solar)
            content()
        }
        .glassPanel(radius: 16, padding: 16)
    }

    private func labeled<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .center, spacing: 14) {
            Text(title).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.ash).frame(width: 120, alignment: .leading)
            content()
        }
    }

    private func toggle(_ title: String, _ detail: String, _ binding: Binding<Bool>) -> some View {
        Toggle(isOn: binding) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.bone)
                Text(detail).font(.system(size: 11)).foregroundStyle(Theme.smoke)
            }
        }
        .toggleStyle(.switch)
        .tint(Theme.ember)
    }
}

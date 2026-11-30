import SwiftUI
import VesselCore

/// The three ways to get a game: an official launcher, your own installer, or a folder you already have.
struct AddGameSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var tab: Tab = .launcher
    @State private var bottleID: UUID?
    @State private var folder: URL?
    @State private var candidates: [ExecutableCandidate] = []
    @State private var chosenExe: URL?
    @State private var gameName = ""

    enum Tab: String, CaseIterable, Identifiable {
        case launcher = "Store Launcher", installer = "Installer", folder = "Game Folder"
        var id: String { rawValue }
        var symbol: String {
            switch self {
            case .launcher: return "bag.fill"
            case .installer: return "shippingbox.and.arrow.backward.fill"
            case .folder: return "folder.fill"
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Overline(text: "Add a game")
                        Text("Bring your games aboard").font(Theme.display(24)).foregroundStyle(Theme.bone)
                    }
                    Spacer()
                    bottlePicker
                }
                HStack(spacing: 8) {
                    ForEach(Tab.allCases) { item in
                        Button { withAnimation(Theme.snappy) { tab = item } } label: {
                            Label(item.rawValue, systemImage: item.symbol)
                                .font(.system(size: 12, weight: .semibold))
                                .padding(.horizontal, 14).padding(.vertical, 8)
                                .foregroundStyle(tab == item ? Theme.void : Theme.ash)
                                .background(Capsule().fill(tab == item ? AnyShapeStyle(Theme.emberGradient) : AnyShapeStyle(Color.white.opacity(0.05))))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("addGame.tab.\(item.rawValue)")
                    }
                }
            }
            .padding(24)

            Group {
                switch tab {
                case .launcher: launchers
                case .installer: installer
                case .folder: folderImport
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.horizontal, 24)

            HStack {
                Text("Only install games you own. \(AppIdentity.name) never downloads games itself.")
                    .font(.system(size: 11)).foregroundStyle(Theme.smoke)
                Spacer()
                Button("Close") { dismiss() }.buttonStyle(GhostButtonStyle()).keyboardShortcut(.cancelAction)
            }
            .padding(20)
            .background(Theme.abyss)
        }
        .frame(width: 720, height: 560)
        .background(Theme.basalt)
        .preferredColorScheme(.dark)
        .onAppear { bottleID = model.defaultBottle?.id }
    }

    private var bottlePicker: some View {
        VStack(alignment: .trailing, spacing: 4) {
            Text("INTO BOTTLE").font(Theme.label(9, weight: .bold)).tracking(1.4).foregroundStyle(Theme.smoke)
            if model.bottles.isEmpty {
                Button("Create Bottle") { model.showNewBottle = true; dismiss() }.buttonStyle(GhostButtonStyle())
            } else {
                Picker("", selection: $bottleID) {
                    ForEach(model.bottles) { Text($0.name).tag(Optional($0.id)) }
                }
                .labelsHidden()
                .frame(width: 180)
            }
        }
    }

    private var launchers: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                ForEach(Launchers.all) { launcher in
                    LauncherTile(launcher: launcher) {
                        model.installLauncher(launcher, bottleID: bottleID)
                        dismiss()
                    }
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var installer: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Run the setup program for a game you own — from GOG, a disc image or a publisher's website. When it finishes, \(AppIdentity.name) scans the bottle and adds what it finds.")
                .font(.system(size: 13)).foregroundStyle(Theme.ash).fixedSize(horizontal: false, vertical: true)
            Button {
                if let url = Panels.pickFile(title: "Choose an installer (.exe or .msi)", types: Panels.installers) {
                    model.runInstaller(url, bottleID: bottleID)
                    dismiss()
                }
            } label: { Label("Choose Installer…", systemImage: "arrow.down.app.fill") }
                .buttonStyle(EmberButtonStyle())
            tip("Tip", "Installers that need .NET or Visual C++ can get them from Bottles → Runtimes.")
        }
    }

    private var folderImport: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Already have the game files? Pick the folder and \(AppIdentity.name) finds the right executable — you can change it below.")
                .font(.system(size: 13)).foregroundStyle(Theme.ash).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button {
                    if let url = Panels.pickFolder(title: "Choose the game's folder") { choose(folder: url) }
                } label: { Label(folder == nil ? "Choose Folder…" : "Change Folder…", systemImage: "folder.badge.plus") }
                    .buttonStyle(folder == nil ? AnyButtonStyle(EmberButtonStyle()) : AnyButtonStyle(GhostButtonStyle()))
                if let folder {
                    Text(folder.path).font(Theme.mono).foregroundStyle(Theme.ash).lineLimit(1).truncationMode(.middle)
                }
            }
            if folder != nil {
                HStack {
                    Text("Name").font(.system(size: 12)).foregroundStyle(Theme.ash)
                    TextField("Game name", text: $gameName).vesselField()
                }
                if candidates.isEmpty {
                    ErrorCard(message: "No .exe files were found in this folder.", suggestion: "Pick the folder that contains the game's executable.")
                } else {
                    Text("Executable").font(Theme.label(10, weight: .bold)).foregroundStyle(Theme.smoke)
                    ScrollView {
                        VStack(spacing: 4) {
                            ForEach(candidates.prefix(25)) { candidate in
                                Button { chosenExe = candidate.url } label: {
                                    HStack {
                                        Image(systemName: chosenExe == candidate.url ? "largecircle.fill.circle" : "circle")
                                            .foregroundStyle(chosenExe == candidate.url ? Theme.ember : Theme.smoke)
                                        Text(candidate.relativePath).font(Theme.mono).foregroundStyle(Theme.bone).lineLimit(1)
                                        Spacer()
                                        if candidate.isLikelyHelper { Pill(text: "Helper", color: Theme.smoke) }
                                        Text(candidate.sizeBytes.byteString).font(.system(size: 11)).foregroundStyle(Theme.smoke)
                                    }
                                    .padding(.horizontal, 10).padding(.vertical, 6)
                                    .background(RoundedRectangle(cornerRadius: 8).fill(chosenExe == candidate.url ? Theme.ember.opacity(0.1) : .clear))
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .frame(maxHeight: 190)
                    HStack {
                        Spacer()
                        Button("Add to Library") {
                            if let folder, let exe = chosenExe {
                                model.importFolder(folder, bottleID: bottleID, executable: exe, name: gameName)
                                dismiss()
                            }
                        }
                        .buttonStyle(EmberButtonStyle())
                        .disabled(chosenExe == nil || model.bottles.isEmpty)
                    }
                }
            }
        }
    }

    private func choose(folder url: URL) {
        folder = url
        gameName = url.lastPathComponent
        candidates = ExecutableRanker.rank(folder: url, gameName: url.lastPathComponent)
        chosenExe = candidates.first(where: { !$0.isLikelyHelper })?.url ?? candidates.first?.url
    }

    private func tip(_ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "lightbulb.fill").foregroundStyle(Theme.solar)
            Text("\(title): \(text)").font(.system(size: 12)).foregroundStyle(Theme.ash)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.solar.opacity(0.06)))
    }
}

struct LauncherTile: View {
    let launcher: OfficialLauncher
    let install: () -> Void
    @State private var hovering = false

    var body: some View {
        let color = Color(hexString: launcher.accentHex)
        Button(action: install) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous).fill(color.opacity(0.16))
                    Image(systemName: launcher.symbol).font(.system(size: 20, weight: .semibold)).foregroundStyle(color)
                }
                .frame(width: 48, height: 48)
                VStack(alignment: .leading, spacing: 3) {
                    Text(launcher.name).font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.bone)
                    Text(launcher.note).font(.system(size: 11)).foregroundStyle(Theme.smoke).lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(hovering ? AnyShapeStyle(Theme.emberGradient) : AnyShapeStyle(Theme.smoke))
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(hovering ? 0.07 : 0.035)))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(hovering ? color.opacity(0.6) : Theme.hairline))
            .scaleEffect(hovering ? 1.015 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(Theme.snappy) { hovering = h } }
        .help("Downloads \(launcher.installerFileName) from \(launcher.installerURL.host ?? launcher.vendor) and runs it in the bottle")
        .accessibilityIdentifier("launcher.\(launcher.id)")
    }
}

/// Type-erased button style so a single view can switch styles.
struct AnyButtonStyle: ButtonStyle {
    private let make: (Configuration) -> AnyView
    init<S: ButtonStyle>(_ style: S) {
        make = { AnyView(style.makeBody(configuration: $0)) }
    }
    func makeBody(configuration: Configuration) -> some View { make(configuration) }
}

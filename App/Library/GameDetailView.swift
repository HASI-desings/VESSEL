import AppKit
import SwiftUI
import VesselCore

/// Full-bleed game page. The cover flies in from the grid card via matchedGeometryEffect.
struct GameDetailView: View {
    @EnvironmentObject private var model: AppModel
    let game: Game
    let namespace: Namespace.ID
    @State private var showSettings = false
    @State private var confirmRemove = false
    @State private var appear = false

    private var bottle: Bottle? { model.bottle(game.bottleID) }
    private var running: Bool { model.isRunning(game) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            backdrop
            ScrollView {
                VStack(alignment: .leading, spacing: 34) {
                    Button { close() } label: {
                        Label("Library", systemImage: "chevron.left")
                    }
                    .buttonStyle(GhostButtonStyle())
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("detail.back")

                    HStack(alignment: .bottom, spacing: 36) {
                        CoverArtView(game: game, cornerRadius: 20)
                            .matchedGeometryEffect(id: "cover-\(game.id)", in: namespace)
                            .frame(width: 250, height: 375)
                            .shadow(color: Theme.ember.opacity(running ? 0.6 : 0.25), radius: 40, y: 20)
                            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.hairlineStrong))
                        VStack(alignment: .leading, spacing: 18) {
                            HStack(spacing: 8) {
                                Pill(text: game.source.label, symbol: "shippingbox.fill")
                                Pill(text: model.runtime.effectiveBackend(for: game.settings.backend).shortName,
                                     symbol: "cpu", color: Theme.solar)
                                if running { Pill(text: "Running", symbol: "dot.radiowaves.left.and.right", color: Theme.ion) }
                            }
                            Text(game.name)
                                .font(Theme.display(46))
                                .foregroundStyle(Theme.bone)
                                .lineLimit(3)
                                .minimumScaleFactor(0.5)
                            stats
                            actions
                        }
                        .offset(y: appear ? 0 : 20)
                        .opacity(appear ? 1 : 0)
                    }

                    if !game.antiCheat.isEmpty { antiCheatPanel }
                    detailsPanel
                }
                .padding(36)
                .frame(maxWidth: 1100, alignment: .leading)
            }
            .scrollContentBackground(.hidden)
        }
        .sheet(isPresented: $showSettings) { GameSettingsView(game: game) }
        .confirmationDialog("Remove “\(game.name)” from your library?", isPresented: $confirmRemove) {
            Button("Remove", role: .destructive) { model.remove(game) }
        } message: {
            Text("The game's files stay in the bottle. You can add it again at any time.")
        }
        .onAppear { withAnimation(Theme.spring.delay(0.12)) { appear = true } }
    }

    private func close() {
        withAnimation(Theme.spring) { model.selectedGameID = nil }
    }

    private var backdrop: some View {
        ZStack {
            Theme.void
            CoverArtView(game: game, cornerRadius: 0)
                .scaleEffect(1.4)
                .blur(radius: 60)
                .opacity(0.55)
            LinearGradient(colors: [Theme.void.opacity(0.3), Theme.void.opacity(0.92), Theme.void],
                           startPoint: .top, endPoint: .bottom)
            GrainOverlay().opacity(0.05).blendMode(.overlay)
        }
        .ignoresSafeArea()
        .onTapGesture {}
    }

    private var stats: some View {
        HStack(spacing: 28) {
            stat("Play time", game.formattedPlayTime)
            stat("Last played", game.lastPlayed?.formatted(.relative(presentation: .named)) ?? "Never")
            stat("Bottle", bottle?.name ?? "Missing")
            stat("Windows", bottle?.windowsVersion.displayName ?? "—")
        }
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title.uppercased()).font(Theme.label(9, weight: .bold)).tracking(1.6).foregroundStyle(Theme.smoke)
            Text(value).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.bone).monospacedDigit()
        }
    }

    private var actions: some View {
        HStack(spacing: 12) {
            if running {
                Button { model.stop(game) } label: { Label("Stop", systemImage: "stop.fill") }
                    .buttonStyle(GhostButtonStyle(destructive: true))
            } else {
                Button { model.play(game) } label: { Label("Play", systemImage: "play.fill") }
                    .buttonStyle(EmberButtonStyle(large: true))
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("detail.play")
            }
            Button { showSettings = true } label: { Image(systemName: "slider.horizontal.3") }
                .buttonStyle(IconButtonStyle())
                .help("Game settings")
                .keyboardShortcut(",", modifiers: [.command, .shift])
            Button {
                var updated = game
                updated.isFavorite.toggle()
                model.update(updated)
            } label: { Image(systemName: game.isFavorite ? "star.fill" : "star") }
                .buttonStyle(IconButtonStyle())
                .help(game.isFavorite ? "Remove from favorites" : "Add to favorites")
            Menu {
                Button("Choose Cover Image…") {
                    if let url = Panels.pickFile(title: "Choose a cover image", types: Panels.images) { model.setCover(game, from: url) }
                }
                Button("Fetch Cover from SteamGridDB") { model.fetchCover(game) }
                    .disabled(model.steamGridDBKey.isEmpty)
                Divider()
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([game.executableURL]) }
                Button("Re-scan for Anti-Cheat") { model.rescanAntiCheat(game) }
                Button("Open Logs") { model.section = .logs }
                Divider()
                Button("Remove from Library…", role: .destructive) { confirmRemove = true }
            } label: {
                Image(systemName: "ellipsis")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .frame(width: 30, height: 30)
            .background(Circle().fill(Color.white.opacity(0.04)))
            .overlay(Circle().strokeBorder(Theme.hairline))
        }
    }

    private var antiCheatPanel: some View {
        let systems = game.antiCheat.compactMap(AntiCheatDetector.system(id:))
        return HStack(alignment: .top, spacing: 16) {
            Image(systemName: "exclamationmark.shield.fill")
                .font(.system(size: 26)).foregroundStyle(Theme.warning)
            VStack(alignment: .leading, spacing: 8) {
                Text("Anti-cheat detected: \(systems.map(\.name).joined(separator: ", "))")
                    .font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.bone)
                ForEach(systems) { system in
                    Text(system.explanation).font(.system(size: 12)).foregroundStyle(Theme.ash)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
        }
        .glassPanel(padding: 18)
        .overlay(RoundedRectangle(cornerRadius: Theme.panelRadius, style: .continuous).strokeBorder(Theme.warning.opacity(0.35)))
    }

    private var detailsPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            Overline(text: "Details", color: Theme.smoke)
            row("Executable", game.executablePath)
            row("Graphics", game.settings.backend.displayName + (model.isToolkitInstalled || game.settings.backend != .d3dMetal ? "" : " → DXVK until D3DMetal is imported"))
            row("Display", game.settings.windowMode == .windowed ? "Windowed · \(game.settings.sanitizedResolution)" : game.settings.windowMode.displayName)
            row("Sync", [game.settings.esync ? "ESync" : nil, game.settings.msync ? "MSync" : nil].compactMap { $0 }.joined(separator: " + ").ifEmpty("Off"))
            if !game.settings.launchArguments.isEmpty { row("Arguments", game.settings.launchArguments) }
        }
        .glassPanel()
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.smoke).frame(width: 110, alignment: .leading)
            Text(value).font(.system(size: 12)).foregroundStyle(Theme.bone).textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

extension String {
    func ifEmpty(_ fallback: String) -> String { isEmpty ? fallback : self }
}

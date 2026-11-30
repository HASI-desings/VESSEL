import AppKit
import SwiftUI
import VesselCore

struct LibraryView: View {
    @EnvironmentObject private var model: AppModel
    @Namespace private var coverSpace
    @State private var search = ""
    @State private var sort: Sort = .recent

    enum Sort: String, CaseIterable, Identifiable {
        case recent = "Recently played", name = "Name", playTime = "Play time", added = "Recently added"
        var id: String { rawValue }
    }

    private var filtered: [Game] {
        let base = search.isEmpty ? model.games : model.games.filter { $0.name.localizedCaseInsensitiveContains(search) }
        switch sort {
        case .recent:
            return base.sorted { ($0.lastPlayed ?? .distantPast, $0.addedAt) > ($1.lastPlayed ?? .distantPast, $1.addedAt) }
        case .name:
            return base.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        case .playTime:
            return base.sorted { $0.totalPlaySeconds > $1.totalPlaySeconds }
        case .added:
            return base.sorted { $0.addedAt > $1.addedAt }
        }
    }

    var body: some View {
        ZStack {
            AuroraBackground(intensity: 0.35)
            if model.games.isEmpty {
                emptyState
            } else {
                grid
            }
            if let game = model.game(model.selectedGameID) {
                GameDetailView(game: game, namespace: coverSpace)
                    .transition(.asymmetric(insertion: .opacity, removal: .opacity))
                    .zIndex(2)
            }
        }
        .animation(Theme.spring, value: model.selectedGameID)
    }

    private var emptyState: some View {
        EmptyStateView(symbol: "gamecontroller.fill",
                       title: "Your library is empty",
                       message: "Install Steam, Epic or another official launcher, run a game installer you own, or import a game folder. You can also drop a .exe anywhere in this window.") {
            Button("Add a Game") { model.showAddGame = true }
                .buttonStyle(EmberButtonStyle())
                .accessibilityIdentifier("library.addGame")
            Button("Scan Bottles") { model.scanAllBottles() }
                .buttonStyle(GhostButtonStyle())
                .disabled(model.bottles.isEmpty)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("library.emptyState")
    }

    private var grid: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                header
                if let hero = filtered.first(where: { $0.lastPlayed != nil }), search.isEmpty {
                    ContinueBanner(game: hero)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 170, maximum: 230), spacing: 26)], spacing: 30) {
                    ForEach(filtered) { game in
                        GameCard(game: game,
                                 isRunning: model.isRunning(game),
                                 namespace: coverSpace,
                                 isSource: model.selectedGameID != game.id,
                                 onOpen: { withAnimation(Theme.spring) { model.selectedGameID = game.id } },
                                 onPlay: { model.play(game) })
                            .contextMenu { GameContextMenu(game: game) }
                            .transition(.scale(scale: 0.9).combined(with: .opacity))
                    }
                }
                .animation(Theme.spring, value: filtered.map(\.id))
                if filtered.isEmpty {
                    Text("No games match “\(search)”.")
                        .font(.system(size: 13)).foregroundStyle(Theme.ash)
                        .frame(maxWidth: .infinity).padding(40)
                }
            }
            .padding(32)
        }
        .scrollContentBackground(.hidden)
    }

    private var header: some View {
        HStack(alignment: .bottom) {
            SectionTitle(overline: "\(model.games.count) game\(model.games.count == 1 ? "" : "s")", title: "Library")
            Spacer()
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Theme.smoke)
                    TextField("Search", text: $search).textFieldStyle(.plain).frame(width: 150)
                        .accessibilityIdentifier("library.search")
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(Capsule().fill(Color.white.opacity(0.05)))
                .overlay(Capsule().strokeBorder(Theme.hairline))
                Menu {
                    Picker("Sort", selection: $sort) {
                        ForEach(Sort.allCases) { Text($0.rawValue).tag($0) }
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                }
                .menuStyle(.borderlessButton)
                .frame(width: 30)
                .help("Sort")
                Button { model.scanAllBottles() } label: { Image(systemName: "arrow.clockwise") }
                    .buttonStyle(IconButtonStyle())
                    .help("Scan bottles for installed games")
                Button { model.showAddGame = true } label: { Label("Add Game", systemImage: "plus") }
                    .buttonStyle(EmberButtonStyle())
                    .accessibilityIdentifier("library.addGame")
            }
        }
    }
}

/// Wide "jump back in" banner for the most recently played game.
struct ContinueBanner: View {
    @EnvironmentObject private var model: AppModel
    let game: Game
    @State private var hovering = false

    var body: some View {
        ZStack(alignment: .leading) {
            CoverArtView(game: game, cornerRadius: 24)
                .frame(maxWidth: .infinity)
                .frame(height: 190)
                .scaleEffect(hovering ? 1.04 : 1.0)
                .blur(radius: 26)
                .opacity(0.8)
                .clipped()
            LinearGradient(colors: [Theme.void.opacity(0.95), Theme.void.opacity(0.4), .clear],
                           startPoint: .leading, endPoint: .trailing)
            HStack(spacing: 22) {
                CoverArtView(game: game, cornerRadius: 12)
                    .frame(width: 104, height: 156)
                    .shadow(color: .black.opacity(0.6), radius: 16, y: 8)
                    .rotation3DEffect(.degrees(hovering ? -6 : 0), axis: (x: 0, y: 1, z: 0))
                VStack(alignment: .leading, spacing: 8) {
                    Overline(text: "Jump back in")
                    Text(game.name).font(Theme.display(26)).foregroundStyle(Theme.bone).lineLimit(1)
                    Text("\(game.formattedPlayTime) played · \(game.settings.backend.shortName)")
                        .font(.system(size: 12)).foregroundStyle(Theme.ash)
                    HStack {
                        if model.isRunning(game) {
                            Pill(text: "Running", symbol: "dot.radiowaves.left.and.right", color: Theme.ion)
                        } else {
                            Button { model.play(game) } label: { Label("Play", systemImage: "play.fill") }
                                .buttonStyle(EmberButtonStyle())
                        }
                        AntiCheatBadge(ids: game.antiCheat)
                    }
                    .padding(.top, 4)
                }
                Spacer()
            }
            .padding(.horizontal, 22)
        }
        .frame(height: 190)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Theme.hairline))
        .onHover { h in withAnimation(Theme.spring) { hovering = h } }
    }
}

struct GameContextMenu: View {
    @EnvironmentObject private var model: AppModel
    let game: Game
    var body: some View {
        Button(model.isRunning(game) ? "Stop" : "Play") {
            model.isRunning(game) ? model.stop(game) : model.play(game)
        }
        Button("Show Details") { model.selectedGameID = game.id }
        Button(game.isFavorite ? "Remove from Favorites" : "Add to Favorites") {
            var updated = game
            updated.isFavorite.toggle()
            model.update(updated)
        }
        Divider()
        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([game.executableURL]) }
        Button("Choose Cover Image…") {
            if let url = Panels.pickFile(title: "Choose a cover image", types: Panels.images) { model.setCover(game, from: url) }
        }
        Divider()
        Button("Remove from Library", role: .destructive) { model.remove(game) }
    }
}

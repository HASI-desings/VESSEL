import AppKit
import SwiftUI
import VesselCore

/// The main window after onboarding: custom sidebar, section content, activity HUD, toasts and drop target.
struct MainView: View {
    @EnvironmentObject private var model: AppModel
    @State private var dropTargeted = false

    var body: some View {
        NavigationSplitView {
            Sidebar()
                .navigationSplitViewColumnWidth(min: 210, ideal: 230, max: 280)
        } detail: {
            ZStack {
                Theme.void.ignoresSafeArea()
                switch model.section {
                case .library: LibraryView()
                case .bottles: BottlesView()
                case .logs: LogsView()
                }
            }
            .frame(minWidth: 720, minHeight: 520)
        }
        .navigationSplitViewStyle(.balanced)
        .overlay(alignment: .bottom) { ActivityHUD().padding(20) }
        .overlay(alignment: .top) { ToastView().padding(.top, 14) }
        .overlay {
            if dropTargeted {
                DropOverlay().transition(.opacity)
            }
        }
        .animation(Theme.snappy, value: dropTargeted)
        .dropDestination(for: URL.self) { urls, _ in
            model.handleDrop(urls)
        } isTargeted: { dropTargeted = $0 }
        .sheet(isPresented: $model.showAddGame) { AddGameSheet() }
        .sheet(isPresented: $model.showNewBottle) { NewBottleSheet() }
        .confirmationDialog("What is \(model.pendingDrop?.lastPathComponent ?? "this program")?",
                            isPresented: Binding(get: { model.pendingDrop != nil }, set: { if !$0 { model.pendingDrop = nil } }),
                            titleVisibility: .visible) {
            if let url = model.pendingDrop {
                Button("Add to Library") { model.addGame(executable: url, name: nil, bottleID: nil) }
                Button("Run as Installer") { model.runInstaller(url, bottleID: nil) }
                Button("Cancel", role: .cancel) { model.pendingDrop = nil }
            }
        } message: {
            Text("Add the game to your library, or run it once to install something into your default bottle.")
        }
        .alert(model.presentedError?.message ?? "",
               isPresented: Binding(get: { model.presentedError != nil }, set: { if !$0 { model.presentedError = nil } }),
               presenting: model.presentedError) { error in
            if let log = error.logURL {
                Button("Open Log") {
                    model.section = .logs
                    LogsSelection.shared.selected = log
                }
            }
            Button("OK", role: .cancel) {}
        } message: { error in
            Text(error.suggestion ?? "")
        }
        .preferredColorScheme(.dark)
    }
}

/// Shared selection so other screens can deep-link into a specific log.
@MainActor
final class LogsSelection: ObservableObject {
    static let shared = LogsSelection()
    @Published var selected: URL?
}

struct Sidebar: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Wordmark(size: 15)
                .padding(.horizontal, 18)
                .padding(.top, 14)
                .padding(.bottom, 26)

            VStack(spacing: 4) {
                ForEach(AppModel.Section.allCases) { section in
                    SidebarRow(section: section, selected: model.section == section,
                               badge: badge(for: section)) {
                        withAnimation(Theme.snappy) { model.section = section }
                    }
                }
            }
            .padding(.horizontal, 10)

            Spacer()

            if !model.runningGames.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Overline(text: "Now playing", color: Theme.ion)
                    ForEach(model.games.filter { model.runningGames.contains($0.id) }) { game in
                        HStack(spacing: 8) {
                            Circle().fill(Theme.ion).frame(width: 6, height: 6)
                                .shadow(color: Theme.ion, radius: 4)
                            Text(game.name).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.bone).lineLimit(1)
                            Spacer()
                            Button { model.stop(game) } label: { Image(systemName: "stop.fill") }
                                .buttonStyle(.plain).foregroundStyle(Theme.ash)
                                .help("Stop \(game.name)")
                        }
                    }
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 14).fill(Theme.ion.opacity(0.07)))
                .padding(.horizontal, 10)
                .padding(.bottom, 10)
            }

            RuntimeStatusFooter()
                .padding(14)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.abyss.ignoresSafeArea())
    }

    private func badge(for section: AppModel.Section) -> String? {
        switch section {
        case .library: return model.games.isEmpty ? nil : "\(model.games.count)"
        case .bottles: return model.bottles.isEmpty ? nil : "\(model.bottles.count)"
        case .logs: return nil
        }
    }
}

struct SidebarRow: View {
    let section: AppModel.Section
    let selected: Bool
    let badge: String?
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: section.symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(selected ? AnyShapeStyle(Theme.emberGradient) : AnyShapeStyle(Theme.ash))
                    .frame(width: 18)
                Text(section.title)
                    .font(.system(size: 13, weight: selected ? .semibold : .medium))
                    .foregroundStyle(selected ? Theme.bone : Theme.ash)
                Spacer()
                if let badge {
                    Text(badge).font(Theme.label(10, weight: .bold)).foregroundStyle(Theme.smoke).monospacedDigit()
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(selected ? Color.white.opacity(0.07) : (hovering ? Color.white.opacity(0.035) : .clear))
            )
            .overlay(alignment: .leading) {
                if selected {
                    Capsule().fill(Theme.emberGradient).frame(width: 3, height: 18).offset(x: -2)
                        .shadow(color: Theme.ember, radius: 6)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityIdentifier("sidebar.\(section.rawValue)")
    }
}

struct RuntimeStatusFooter: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Circle().fill(model.isRuntimeInstalled ? Theme.ion : Theme.danger).frame(width: 6, height: 6)
                Text(model.runtimeInfo?.wineVersionString ?? "Runtime missing")
                    .font(Theme.label(10, weight: .semibold)).foregroundStyle(Theme.ash)
            }
            HStack(spacing: 6) {
                Circle().fill(model.isToolkitInstalled ? Theme.ion : Theme.warning).frame(width: 6, height: 6)
                Text(model.isToolkitInstalled ? "D3DMetal active" : "DXVK (DirectX 11)")
                    .font(Theme.label(10, weight: .semibold)).foregroundStyle(Theme.ash)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.03)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.hairline))
    }
}

/// Bottom HUD for long-running work: title, detail, molten progress bar and cancel.
struct ActivityHUD: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        if let activity = model.activity {
            HStack(spacing: 16) {
                EmberSpinner(size: 20)
                VStack(alignment: .leading, spacing: 6) {
                    Text(activity.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.bone)
                    Text(activity.detail).font(.system(size: 11)).foregroundStyle(Theme.ash).lineLimit(1)
                    EmberProgressBar(value: activity.progress, height: 4)
                }
                .frame(width: 340)
                if activity.cancellable {
                    Button("Cancel") { model.cancelActivity() }.buttonStyle(GhostButtonStyle())
                }
            }
            .glassPanel(radius: 18, padding: 16)
            .shadow(color: .black.opacity(0.5), radius: 30, y: 10)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("activity.hud")
        }
    }
}

struct ToastView: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        if let toast = model.toast {
            HStack(spacing: 10) {
                Image(systemName: "sparkles").foregroundStyle(Theme.solar)
                Text(toast).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.bone)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Capsule().fill(Theme.graphite.opacity(0.95)))
            .overlay(Capsule().strokeBorder(Theme.hairlineStrong))
            .shadow(color: .black.opacity(0.4), radius: 16, y: 6)
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }
}

struct DropOverlay: View {
    var body: some View {
        ZStack {
            Theme.void.opacity(0.75)
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(Theme.emberGradient, style: StrokeStyle(lineWidth: 2, dash: [10, 8]))
                .padding(24)
            VStack(spacing: 12) {
                Image(systemName: "square.and.arrow.down.on.square.fill")
                    .font(.system(size: 44)).foregroundStyle(Theme.emberGradient)
                Text("Drop to add").font(Theme.display(26)).foregroundStyle(Theme.bone)
                Text(".exe adds a game or runs an installer · .msi installs · folders are imported")
                    .font(.system(size: 13)).foregroundStyle(Theme.ash)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

/// Shown instead of everything else on Intel Macs.
struct UnsupportedMacView: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        ZStack {
            AuroraBackground(intensity: 0.6, palette: [Theme.danger, Theme.magma, Color(hex: 0x3B1E7A)])
            VStack(alignment: .leading, spacing: 18) {
                Wordmark(size: 16)
                Overline(text: "Unsupported Mac", color: Theme.danger)
                Text("\(AppIdentity.name) needs Apple Silicon.")
                    .font(Theme.display(42)).foregroundStyle(Theme.bone)
                Text("This Mac reports “\(model.system.chipName)”. Apple's Game Porting Toolkit (D3DMetal) only runs on M1 or newer chips, so \(AppIdentity.name) cannot continue. Nothing has been downloaded or changed.")
                    .font(.system(size: 15)).foregroundStyle(Theme.ash).frame(maxWidth: 560, alignment: .leading)
                Button("Quit \(AppIdentity.name)") { NSApp.terminate(nil) }
                    .buttonStyle(EmberButtonStyle(large: true))
            }
            .padding(60)
        }
        .preferredColorScheme(.dark)
    }
}

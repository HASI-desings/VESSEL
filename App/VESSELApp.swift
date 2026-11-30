import AppKit
import SwiftUI
import VesselCore

@main
struct VESSELApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup(AppIdentity.name, id: "main") {
            RootView()
                .environmentObject(model)
                .onAppear { appDelegate.model = model }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1240, height: 800)
        .commands { VesselCommands(model: model) }

        Settings {
            SettingsView().environmentObject(model)
        }
    }
}

/// Chooses between the unsupported-Mac screen, onboarding and the main window.
struct RootView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Group {
            if !model.system.isAppleSilicon {
                UnsupportedMacView()
            } else if !model.onboarding.completed {
                OnboardingView()
                    .transition(.opacity)
            } else {
                MainView()
                    .transition(.opacity.combined(with: .scale(scale: 1.02)))
            }
        }
        .frame(minWidth: 960, minHeight: 640)
        .background(Theme.void)
        .animation(.easeInOut(duration: 0.5), value: model.onboarding.completed)
        .tint(Theme.ember)
        .task {
            if model.onboarding.completed { model.checkForRuntimeUpdate() }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    weak var model: AppModel?

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    @MainActor
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let model else { return .terminateNow }
        Task { @MainActor in
            await model.prepareForTermination()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}

struct VesselCommands: Commands {
    @ObservedObject var model: AppModel

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Button("Add Game…") { model.section = .library; model.showAddGame = true }
                .keyboardShortcut("n", modifiers: .command)
                .disabled(!model.onboarding.completed)
            Button("Run Installer…") {
                if let url = Panels.pickFile(title: "Choose an installer (.exe or .msi)", types: Panels.installers) {
                    model.runInstaller(url, bottleID: nil)
                }
            }
            .keyboardShortcut("i", modifiers: .command)
            .disabled(!model.onboarding.completed)
            Button("Import Game Folder…") {
                if let url = Panels.pickFolder(title: "Choose a game folder you own") {
                    model.importFolder(url, bottleID: nil)
                }
            }
            .keyboardShortcut("i", modifiers: [.command, .shift])
            .disabled(!model.onboarding.completed)
            Button("New Bottle…") { model.section = .bottles; model.showNewBottle = true }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .disabled(!model.onboarding.completed || !model.isRuntimeInstalled)
        }
        CommandMenu("Game") {
            Button("Play") { if let game = model.game(model.selectedGameID) { model.play(game) } }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(model.game(model.selectedGameID) == nil)
            Button("Stop") { if let game = model.game(model.selectedGameID) { model.stop(game) } }
                .keyboardShortcut(".", modifiers: .command)
                .disabled(model.game(model.selectedGameID).map { !model.isRunning($0) } ?? true)
            Divider()
            Button("Scan Bottles for Games") { model.scanAllBottles() }
                .keyboardShortcut("r", modifiers: [.command, .shift])
            Button("Kill All Wine Processes") { model.killAll() }
                .keyboardShortcut("k", modifiers: [.command, .option])
        }
        CommandGroup(after: .sidebar) {
            ForEach(Array(AppModel.Section.allCases.enumerated()), id: \.element) { index, section in
                Button(section.title) {
                    model.selectedGameID = nil
                    model.section = section
                }
                .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
            }
            Divider()
        }
        CommandGroup(replacing: .help) {
            Button("\(AppIdentity.name) on GitHub") {
                if let url = AppIdentity.repositoryURL { NSWorkspace.shared.open(url) }
            }
            Button("Copy Diagnostics") { model.copyDiagnostics() }
                .keyboardShortcut("d", modifiers: [.command, .option])
            Button("Download Game Porting Toolkit") {
                if let url = GPTKImporter.downloadPage { NSWorkspace.shared.open(url) }
            }
        }
    }
}

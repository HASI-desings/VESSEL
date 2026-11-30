import AppKit
import SwiftUI
import VesselCore

/// Cmd+, settings window.
struct SettingsView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        TabView {
            GeneralSettings().tabItem { Label("General", systemImage: "gearshape") }
            RuntimeSettings().tabItem { Label("Runtime", systemImage: "shippingbox") }
            ArtworkSettings().tabItem { Label("Artwork", systemImage: "photo.on.rectangle") }
            StorageSettings().tabItem { Label("Storage", systemImage: "internaldrive") }
        }
        .frame(width: 600, height: 470)
        .preferredColorScheme(.dark)
    }
}

private struct SettingsPage<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) { content }
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.basalt)
    }
}

private struct SettingRow<Accessory: View>: View {
    let title: String
    let detail: String
    @ViewBuilder var accessory: Accessory
    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.bone)
                Text(detail).font(.system(size: 11)).foregroundStyle(Theme.smoke).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            accessory
        }
    }
}

private struct GeneralSettings: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        SettingsPage {
            Overline(text: "Defaults")
            SettingRow(title: "Graphics backend for new games", detail: "D3DMetal is fastest for DirectX 11/12. WineD3D works without the toolkit.") {
                Picker("", selection: $model.settings.defaultBackend) {
                    ForEach(GraphicsBackend.allCases) { Text($0.shortName).tag($0) }
                }
                .labelsHidden().frame(width: 140)
            }
            SettingRow(title: "Windows version for new bottles", detail: "Windows 10 is the most compatible choice.") {
                Picker("", selection: $model.settings.defaultWindowsVersion) {
                    ForEach(WindowsVersion.allCases) { Text($0.displayName).tag($0) }
                }
                .labelsHidden().frame(width: 140)
            }
            Divider().overlay(Theme.hairline)
            Overline(text: "Behaviour")
            SettingRow(title: "Stop games when \(AppIdentity.name) quits", detail: "Otherwise games keep running after the app closes.") {
                Toggle("", isOn: $model.settings.stopGamesOnQuit).toggleStyle(.switch).tint(Theme.ember).labelsHidden()
            }
            SettingRow(title: "Reduce motion", detail: "Pause animated backgrounds and parallax.") {
                Toggle("", isOn: $model.settings.reduceMotion).toggleStyle(.switch).tint(Theme.ember).labelsHidden()
            }
        }
        .onChange(of: model.settings) { _, _ in model.saveSettings() }
    }
}

private struct RuntimeSettings: View {
    @EnvironmentObject private var model: AppModel
    @State private var confirmReinstall = false

    var body: some View {
        SettingsPage {
            Overline(text: "Wine runtime")
            SettingRow(title: model.runtimeInfo?.wineVersionString ?? "Not installed",
                       detail: "Pinned build \(RuntimeManifest.pinned.version) from \(RuntimeManifest.pinned.sourceName) · SHA-256 \(RuntimeManifest.pinned.sha256.prefix(12))…") {
                Button("Reinstall…") { confirmReinstall = true }.buttonStyle(GhostButtonStyle())
            }
            SettingRow(title: "Check for runtime updates", detail: "Looks for newer Wine builds on launch. \(AppIdentity.name) only installs builds pinned and verified in an app update.") {
                Toggle("", isOn: $model.settings.checkRuntimeUpdates).toggleStyle(.switch).tint(Theme.ember).labelsHidden()
            }
            HStack {
                if let tag = model.runtimeUpdateTag {
                    Pill(text: "Wine \(tag) available", symbol: "arrow.up.circle", color: Theme.solar)
                }
                Spacer()
                Button("Check Now") { model.checkForRuntimeUpdate(force: true) }.buttonStyle(GhostButtonStyle())
            }
            Divider().overlay(Theme.hairline)
            Overline(text: "Game Porting Toolkit")
            SettingRow(title: model.isToolkitInstalled ? "D3DMetal \(model.runtimeInfo?.gptk?.version ?? "") active" : "Not imported",
                       detail: "Download it free from developer.apple.com with your Apple ID, then import the .dmg here.") {
                HStack {
                    Button("Get It") { if let url = GPTKImporter.downloadPage { NSWorkspace.shared.open(url) } }
                        .buttonStyle(GhostButtonStyle())
                    Button(model.toolkitImporting ? "Importing…" : "Import…") {
                        if let url = Panels.pickFileOrFolder(title: "Choose the Game Porting Toolkit .dmg or folder",
                                                             types: Panels.diskImages + [.folder]) {
                            model.importToolkit(from: url)
                        }
                    }
                    .buttonStyle(EmberButtonStyle())
                    .disabled(model.toolkitImporting || !model.isRuntimeInstalled)
                }
            }
            if let error = model.toolkitError {
                ErrorCard(message: error.message, suggestion: error.suggestion, dismiss: { model.toolkitError = nil })
            }
        }
        .onChange(of: model.settings) { _, _ in model.saveSettings() }
        .confirmationDialog("Reinstall the Wine runtime?", isPresented: $confirmReinstall) {
            Button("Reinstall", role: .destructive) { model.reinstallRuntime() }
        } message: {
            Text("The runtime is removed and set-up reopens to download it again. Bottles and games are kept.")
        }
    }
}

private struct ArtworkSettings: View {
    @EnvironmentObject private var model: AppModel
    @State private var key = ""

    var body: some View {
        SettingsPage {
            Overline(text: "Cover art")
            Text("Pick any image as a game's cover from its page. Optionally, connect a free SteamGridDB account to fetch covers automatically.")
                .font(.system(size: 12)).foregroundStyle(Theme.ash)
            SettingRow(title: "SteamGridDB API key", detail: "Create one at steamgriddb.com → Preferences → API. Stored in your Keychain.") {
                EmptyView()
            }
            HStack {
                SecureField("API key", text: $key).vesselField()
                Button("Save") {
                    model.steamGridDBKey = key
                    model.showToast(key.isEmpty ? "API key removed" : "API key saved")
                }
                .buttonStyle(EmberButtonStyle())
            }
            Button("Open SteamGridDB") {
                if let url = URL(string: "https://www.steamgriddb.com/profile/preferences/api") { NSWorkspace.shared.open(url) }
            }
            .buttonStyle(GhostButtonStyle())
        }
        .onAppear { key = model.steamGridDBKey }
    }
}

private struct StorageSettings: View {
    @EnvironmentObject private var model: AppModel
    @State private var cacheSize: Int64 = 0
    @State private var confirmUninstall = false

    var body: some View {
        SettingsPage {
            Overline(text: "Storage")
            SettingRow(title: "Bottles location", detail: model.paths.bottlesRoot.path) {
                HStack {
                    Button("Show") { NSWorkspace.shared.open(model.paths.bottlesRoot) }.buttonStyle(GhostButtonStyle())
                    Button("Move…") {
                        if let url = Panels.pickFolder(title: "Choose where bottles should live", prompt: "Move Here") {
                            model.changeStorageLocation(to: url)
                        }
                    }
                    .buttonStyle(GhostButtonStyle())
                }
            }
            SettingRow(title: "Cache", detail: "Downloaded installers and partial downloads · \(cacheSize.byteString)") {
                Button("Clear Cache") {
                    model.clearCache()
                    cacheSize = model.cacheSize
                }
                .buttonStyle(GhostButtonStyle())
            }
            Divider().overlay(Theme.hairline)
            Overline(text: "Danger zone", color: Theme.danger)
            SettingRow(title: "Uninstall everything", detail: "Stops Wine, deletes all bottles, games installed in them, the runtime, logs, covers and settings. Then reveals the app so you can drag it to the Trash.") {
                Button("Uninstall…") { confirmUninstall = true }.buttonStyle(GhostButtonStyle(destructive: true))
            }
        }
        .onAppear { cacheSize = model.cacheSize }
        .confirmationDialog("Remove all \(AppIdentity.name) data?", isPresented: $confirmUninstall) {
            Button("Delete Everything and Quit", role: .destructive) { model.uninstallEverything() }
        } message: {
            Text("This permanently deletes every bottle and everything installed inside them. It cannot be undone.")
        }
    }
}

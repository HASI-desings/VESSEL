import AppKit
import SwiftUI
import VesselCore

struct BottlesView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ZStack {
            AuroraBackground(intensity: 0.25, palette: [Color(hex: 0x3B1E7A), Theme.magma, Theme.ember, Theme.ion])
            if model.bottles.isEmpty {
                EmptyStateView(symbol: "flask.fill", title: "No bottles yet",
                               message: "A bottle is a self-contained Windows environment. Most people need just one — create it and install your launchers inside.") {
                    Button("Create Bottle") { model.showNewBottle = true }
                        .buttonStyle(EmberButtonStyle())
                        .disabled(!model.isRuntimeInstalled)
                }
            } else {
                HStack(spacing: 0) {
                    list
                    Divider().overlay(Theme.hairline)
                    if let bottle = model.bottle(model.selectedBottleID) {
                        BottleDetail(bottle: bottle).id(bottle.id)
                    } else {
                        Spacer()
                    }
                }
            }
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                SectionTitle(overline: "Windows environments", title: "Bottles")
                Spacer()
            }
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(model.bottles) { bottle in
                        BottleRow(bottle: bottle, selected: model.selectedBottleID == bottle.id,
                                  isDefault: model.defaultBottle?.id == bottle.id,
                                  gameCount: model.games.filter { $0.bottleID == bottle.id }.count) {
                            withAnimation(Theme.snappy) { model.selectedBottleID = bottle.id }
                        }
                    }
                }
            }
            Button { model.showNewBottle = true } label: { Label("New Bottle", systemImage: "plus") }
                .buttonStyle(GhostButtonStyle())
                .disabled(!model.isRuntimeInstalled)
                .keyboardShortcut("n", modifiers: [.command, .shift])
        }
        .padding(28)
        .frame(width: 320)
    }
}

struct BottleRow: View {
    let bottle: Bottle
    let selected: Bool
    let isDefault: Bool
    let gameCount: Int
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(selected ? AnyShapeStyle(Theme.emberDiagonal) : AnyShapeStyle(Color.white.opacity(0.06)))
                    Image(systemName: "flask.fill").foregroundStyle(selected ? Theme.void : Theme.ash)
                }
                .frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(bottle.name).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.bone).lineLimit(1)
                        if isDefault { Image(systemName: "star.fill").font(.system(size: 8)).foregroundStyle(Theme.solar) }
                    }
                    Text("\(bottle.windowsVersion.displayName) · \(gameCount) game\(gameCount == 1 ? "" : "s")")
                        .font(.system(size: 11)).foregroundStyle(Theme.smoke)
                }
                Spacer()
                if !bottle.isInitialized { Pill(text: "Setup", color: Theme.warning) }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(selected ? Color.white.opacity(0.07) : (hovering ? Color.white.opacity(0.035) : .clear)))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(selected ? Theme.hairlineStrong : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

struct BottleDetail: View {
    @EnvironmentObject private var model: AppModel
    let bottle: Bottle
    @State private var name: String
    @State private var confirmDelete = false
    @State private var confirmReset = false
    @State private var size: Int64?

    init(bottle: Bottle) {
        self.bottle = bottle
        _name = State(initialValue: bottle.name)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                if !bottle.isInitialized {
                    ErrorCard(message: "This bottle isn't set up yet.",
                              suggestion: "Click “Finish Setup” to create its Windows environment (takes about a minute).",
                              retry: { model.finishSetup(bottle) })
                }
                configuration
                tools
                runtimes
                danger
            }
            .padding(28)
            .frame(maxWidth: 760, alignment: .leading)
        }
        .scrollContentBackground(.hidden)
        .task(id: bottle.id) {
            let dir = model.bottleStore.location(of: bottle).directory
            size = await Task.detached(priority: .utility) { FileOps.directorySize(dir) }.value
        }
        .confirmationDialog("Delete “\(bottle.name)”?", isPresented: $confirmDelete) {
            Button("Delete Bottle and Its Games", role: .destructive) { model.deleteBottle(bottle) }
        } message: {
            Text("Everything installed inside this bottle (launchers, games, saves stored in it) is permanently removed.")
        }
        .confirmationDialog("Reset “\(bottle.name)”?", isPresented: $confirmReset) {
            Button("Reset Bottle", role: .destructive) { model.resetBottle(bottle) }
        } message: {
            Text("This wipes the Windows environment and creates a fresh one. Programs and games installed inside it will be removed.")
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.emberDiagonal)
                Image(systemName: "flask.fill").font(.system(size: 26)).foregroundStyle(Theme.void)
            }
            .frame(width: 64, height: 64)
            .shadow(color: Theme.ember.opacity(0.5), radius: 18)
            VStack(alignment: .leading, spacing: 6) {
                TextField("Name", text: $name)
                    .textFieldStyle(.plain)
                    .font(Theme.display(26))
                    .foregroundStyle(Theme.bone)
                    .onSubmit { model.renameBottle(bottle, to: name) }
                HStack(spacing: 8) {
                    Pill(text: bottle.windowsVersion.displayName, symbol: "macwindow")
                    if let size { Pill(text: size.byteString, symbol: "internaldrive") }
                    if model.defaultBottle?.id == bottle.id { Pill(text: "Default", symbol: "star.fill", color: Theme.solar) }
                }
            }
            Spacer()
            Button { model.openDriveC(bottle) } label: { Label("Open C: Drive", systemImage: "folder") }
                .buttonStyle(GhostButtonStyle())
        }
    }

    private var configuration: some View {
        VStack(alignment: .leading, spacing: 14) {
            Overline(text: "Configuration", color: Theme.solar)
            HStack {
                Text("Windows version").font(.system(size: 13)).foregroundStyle(Theme.ash)
                Spacer()
                Picker("", selection: Binding(get: { bottle.windowsVersion },
                                              set: { model.setWindowsVersion($0, for: bottle) })) {
                    ForEach(WindowsVersion.allCases) { Text($0.displayName).tag($0) }
                }
                .labelsHidden()
                .frame(width: 180)
            }
            HStack {
                Text("Default bottle for new games").font(.system(size: 13)).foregroundStyle(Theme.ash)
                Spacer()
                Button(model.defaultBottle?.id == bottle.id ? "Is Default" : "Make Default") {
                    model.settings.defaultBottleID = bottle.id
                    model.saveSettings()
                }
                .buttonStyle(GhostButtonStyle())
                .disabled(model.defaultBottle?.id == bottle.id)
            }
            HStack {
                Text("Rename").font(.system(size: 13)).foregroundStyle(Theme.ash)
                Spacer()
                Button("Save Name") { model.renameBottle(bottle, to: name) }
                    .buttonStyle(GhostButtonStyle())
                    .disabled(name == bottle.name)
            }
        }
        .glassPanel()
    }

    private var tools: some View {
        VStack(alignment: .leading, spacing: 14) {
            Overline(text: "Windows tools", color: Theme.solar)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                ForEach(BottleTool.allCases) { tool in
                    ToolButton(title: tool.title, symbol: tool.symbol) { model.openTool(tool, in: bottle) }
                        .disabled(!bottle.isInitialized)
                }
                ToolButton(title: "Scan for Games", symbol: "sparkle.magnifyingglass") { model.scan(bottle) }
                    .disabled(!bottle.isInitialized)
                ToolButton(title: "Stop Processes", symbol: "xmark.octagon") {
                    Task { await model.bottleService.kill(bottle) }
                }
            }
        }
        .glassPanel()
    }

    private var runtimes: some View {
        VStack(alignment: .leading, spacing: 14) {
            Overline(text: "Runtimes", color: Theme.solar)
            Text("Downloaded from Microsoft and installed into this bottle. Install these when a game complains about missing DLLs.")
                .font(.system(size: 12)).foregroundStyle(Theme.smoke)
            ForEach(RuntimeComponent.all) { component in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(component.name).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.bone)
                        Text(component.detail).font(.system(size: 11)).foregroundStyle(Theme.smoke)
                    }
                    Spacer()
                    Button("Install") { model.installComponent(component, in: bottle) }
                        .buttonStyle(GhostButtonStyle())
                        .disabled(!bottle.isInitialized)
                }
                .padding(.vertical, 2)
            }
        }
        .glassPanel()
    }

    private var danger: some View {
        VStack(alignment: .leading, spacing: 14) {
            Overline(text: "Manage", color: Theme.danger)
            HStack(spacing: 10) {
                Button { model.duplicateBottle(bottle) } label: { Label("Duplicate", systemImage: "plus.square.on.square") }
                    .buttonStyle(GhostButtonStyle())
                Button { confirmReset = true } label: { Label("Reset Bottle…", systemImage: "arrow.counterclockwise") }
                    .buttonStyle(GhostButtonStyle(destructive: true))
                Button { confirmDelete = true } label: { Label("Delete…", systemImage: "trash") }
                    .buttonStyle(GhostButtonStyle(destructive: true))
            }
        }
        .glassPanel()
    }
}

struct ToolButton: View {
    let title: String
    let symbol: String
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(hovering && isEnabled ? AnyShapeStyle(Theme.emberGradient) : AnyShapeStyle(Theme.ash))
                    .frame(width: 18)
                Text(title).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.bone).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(hovering ? 0.07 : 0.035)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.hairline))
            .opacity(isEnabled ? 1 : 0.4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

struct NewBottleSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var version: WindowsVersion = .win10
    @State private var validation: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Overline(text: "New bottle")
            Text("Create a Windows environment").font(Theme.display(22)).foregroundStyle(Theme.bone)
            TextField("Name, e.g. Steam Games", text: $name).vesselField()
                .onSubmit(create)
                .accessibilityIdentifier("newBottle.name")
            Picker("Windows version", selection: $version) {
                ForEach(WindowsVersion.allCases) { Text($0.displayName).tag($0) }
            }
            if let validation {
                Text(validation).font(.system(size: 12)).foregroundStyle(Theme.danger)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.buttonStyle(GhostButtonStyle()).keyboardShortcut(.cancelAction)
                Button("Create", action: create).buttonStyle(EmberButtonStyle()).keyboardShortcut(.defaultAction)
            }
        }
        .padding(28)
        .frame(width: 460)
        .background(Theme.basalt)
        .preferredColorScheme(.dark)
        .onAppear { version = model.settings.defaultWindowsVersion }
    }

    private func create() {
        do {
            let clean = try model.bottleStore.validatedName(name)
            model.createBottle(name: clean, windowsVersion: version)
            dismiss()
        } catch {
            validation = VesselError.describe(error).message
        }
    }
}

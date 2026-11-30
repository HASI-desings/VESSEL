import AppKit
import SwiftUI
import VesselCore

struct LogsView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var selection = LogsSelection.shared
    @State private var logs: [LogFile] = []
    @State private var text = ""
    @State private var filter = ""
    @State private var confirmKill = false

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 16) {
                SectionTitle(overline: "Troubleshooting", title: "Logs")
                VStack(spacing: 8) {
                    Button { model.copyDiagnostics() } label: { Label("Copy Diagnostics", systemImage: "doc.on.clipboard") }
                        .buttonStyle(GhostButtonStyle()).frame(maxWidth: .infinity, alignment: .leading)
                    Button { confirmKill = true } label: { Label("Kill All Wine Processes", systemImage: "xmark.octagon.fill") }
                        .buttonStyle(GhostButtonStyle(destructive: true)).frame(maxWidth: .infinity, alignment: .leading)
                    Button { NSWorkspace.shared.open(model.paths.logsRoot) } label: { Label("Open Logs Folder", systemImage: "folder") }
                        .buttonStyle(GhostButtonStyle()).frame(maxWidth: .infinity, alignment: .leading)
                }
                Overline(text: "\(logs.count) launches", color: Theme.smoke)
                if logs.isEmpty {
                    Text("Logs appear here each time a game, installer or tool runs.")
                        .font(.system(size: 12)).foregroundStyle(Theme.smoke)
                }
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(logs) { log in
                            Button { selection.selected = log.url } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(log.title).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.bone).lineLimit(1)
                                    Text("\(log.createdAt.formatted(date: .abbreviated, time: .shortened)) · \(log.sizeBytes.byteString)")
                                        .font(.system(size: 10)).foregroundStyle(Theme.smoke)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(10)
                                .background(RoundedRectangle(cornerRadius: 10)
                                    .fill(selection.selected == log.url ? Color.white.opacity(0.08) : .clear))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(24)
            .frame(width: 300)
            .background(Theme.abyss)

            VStack(spacing: 0) {
                HStack {
                    Image(systemName: "line.3.horizontal.decrease").foregroundStyle(Theme.smoke)
                    TextField("Filter lines (e.g. err:, fixme, dll)", text: $filter).textFieldStyle(.plain)
                    Spacer()
                    if let url = selection.selected {
                        Button { reload(select: url) } label: { Image(systemName: "arrow.clockwise") }.buttonStyle(IconButtonStyle())
                            .help("Reload")
                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(text, forType: .string)
                            model.showToast("Log copied")
                        } label: { Image(systemName: "doc.on.doc") }.buttonStyle(IconButtonStyle())
                            .help("Copy log")
                        Button { NSWorkspace.shared.activateFileViewerSelecting([url]) } label: { Image(systemName: "magnifyingglass") }
                            .buttonStyle(IconButtonStyle()).help("Show in Finder")
                    }
                }
                .padding(14)
                .background(Theme.basalt)
                Divider().overlay(Theme.hairline)
                if selection.selected == nil {
                    EmptyStateView(symbol: "text.alignleft", title: "Pick a log",
                                   message: "Each launch writes Wine's output to its own file. Lines starting with err: usually point at the problem.") {
                        EmptyView()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    LogTextView(text: filtered)
                }
            }
        }
        .background(Theme.void)
        .onAppear { reload(select: selection.selected) }
        .onChange(of: selection.selected) { _, new in reload(select: new) }
        .confirmationDialog("Stop every Wine process?", isPresented: $confirmKill) {
            Button("Kill All", role: .destructive) { model.killAll() }
        } message: {
            Text("Running games and launchers will close immediately without saving.")
        }
    }

    private var filtered: String {
        guard !filter.isEmpty else { return text }
        return text.split(separator: "\n", omittingEmptySubsequences: false)
            .filter { $0.localizedCaseInsensitiveContains(filter) }
            .joined(separator: "\n")
    }

    private func reload(select url: URL?) {
        logs = model.logs.list()
        let target = url ?? logs.first?.url
        if selection.selected != target { selection.selected = target }
        text = target.map { model.logs.read($0) } ?? ""
    }
}

/// NSTextView-backed viewer: fast for multi-megabyte logs, selectable, with err:/warn: highlighting.
struct LogTextView: NSViewRepresentable {
    let text: String

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        scroll.drawsBackground = false
        if let textView = scroll.documentView as? NSTextView {
            textView.isEditable = false
            textView.isSelectable = true
            textView.drawsBackground = false
            textView.textContainerInset = NSSize(width: 18, height: 16)
            textView.isRichText = true
        }
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let textView = scroll.documentView as? NSTextView else { return }
        let base: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 11.5, weight: .regular),
            .foregroundColor: NSColor(Theme.ash)
        ]
        let attributed = NSMutableAttributedString(string: text, attributes: base)
        let ns = text as NSString
        var location = 0
        // Highlight at most the first 20k lines to keep huge logs responsive.
        var lines = 0
        while location < ns.length, lines < 20_000 {
            let range = ns.lineRange(for: NSRange(location: location, length: 0))
            let line = ns.substring(with: range)
            if line.contains("err:") || line.contains("exited with code") && !line.contains("code 0 ") {
                attributed.addAttribute(.foregroundColor, value: NSColor(Theme.danger), range: range)
            } else if line.contains("warn:") || line.contains("fixme:") {
                attributed.addAttribute(.foregroundColor, value: NSColor(Theme.warning).withAlphaComponent(0.85), range: range)
            } else if line.hasPrefix("===") || line.contains(": ") && lines < 14 {
                attributed.addAttribute(.foregroundColor, value: NSColor(Theme.bone), range: range)
            }
            location = NSMaxRange(range)
            lines += 1
        }
        textView.textStorage?.setAttributedString(attributed)
        textView.scrollToEndOfDocument(nil)
    }
}

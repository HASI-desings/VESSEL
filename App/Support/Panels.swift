import AppKit
import UniformTypeIdentifiers

/// Thin wrappers around NSOpenPanel so views stay declarative.
@MainActor
enum Panels {
    static func pickFile(title: String, types: [UTType], directoryURL: URL? = nil) -> URL? {
        let panel = NSOpenPanel()
        panel.title = title
        panel.allowedContentTypes = types
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.directoryURL = directoryURL
        return panel.runModal() == .OK ? panel.url : nil
    }

    static func pickFolder(title: String, prompt: String = "Choose", directoryURL: URL? = nil) -> URL? {
        let panel = NSOpenPanel()
        panel.title = title
        panel.prompt = prompt
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = directoryURL
        return panel.runModal() == .OK ? panel.url : nil
    }

    static func pickFileOrFolder(title: String, types: [UTType]) -> URL? {
        let panel = NSOpenPanel()
        panel.title = title
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowedContentTypes = types
        panel.allowsMultipleSelection = false
        return panel.runModal() == .OK ? panel.url : nil
    }

    static var windowsPrograms: [UTType] {
        ["exe", "msi", "bat", "lnk"].compactMap { UTType(filenameExtension: $0) } + [.item]
    }

    static var installers: [UTType] {
        ["exe", "msi"].compactMap { UTType(filenameExtension: $0) }
    }

    static var images: [UTType] { [.png, .jpeg, .heic, .webP, .tiff, .gif] }
    static var diskImages: [UTType] { [UTType(filenameExtension: "dmg") ?? .diskImage] }
}

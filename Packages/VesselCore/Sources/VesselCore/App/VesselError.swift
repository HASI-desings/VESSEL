import Foundation

/// Every failure VESSEL can surface. Each case carries a human readable message
/// (`errorDescription`) and a concrete suggested fix (`recoverySuggestion`) for the UI.
public enum VesselError: Error, LocalizedError, Equatable, Sendable {
    case unsupportedHardware(String)
    case unsupportedOS(String)
    case rosettaMissing
    case rosettaInstallFailed(String)
    case insufficientDiskSpace(requiredGB: Int, availableGB: Int)
    case network(String)
    case httpStatus(Int, URL)
    case downloadCancelled
    case checksumMismatch(expected: String, actual: String)
    case extractionFailed(String)
    case runtimeNotInstalled
    case runtimeBroken(String)
    case gptkNotFound(String)
    case gptkInvalid(String)
    case diskImageMountFailed(String)
    case bottleNotFound(String)
    case bottleAlreadyExists(String)
    case invalidName(String)
    case fileSystem(String)
    case processFailed(command: String, exitCode: Int32, output: String)
    case processTimedOut(String)
    case executableNotFound(String)
    case invalidExecutable(String)
    case parseError(String)
    case missingAPIKey
    case artworkNotFound(String)
    case gameAlreadyRunning(String)

    public var errorDescription: String? {
        switch self {
        case .unsupportedHardware(let chip):
            return "\(AppIdentity.name) needs an Apple Silicon Mac. This Mac reports: \(chip)."
        case .unsupportedOS(let version):
            return "\(AppIdentity.name) needs macOS 14 Sonoma or newer. You are running macOS \(version)."
        case .rosettaMissing:
            return "Rosetta 2 is not installed."
        case .rosettaInstallFailed(let detail):
            return "Rosetta 2 could not be installed. \(detail)"
        case .insufficientDiskSpace(let required, let available):
            return "Not enough free disk space: \(available) GB available, at least \(required) GB recommended."
        case .network(let detail):
            return "A network error occurred: \(detail)"
        case .httpStatus(let code, let url):
            return "The server for \(url.host ?? url.absoluteString) answered with HTTP \(code)."
        case .downloadCancelled:
            return "The download was cancelled."
        case .checksumMismatch(let expected, let actual):
            return "The downloaded file is corrupted or has been tampered with (expected SHA-256 \(expected.prefix(12))…, got \(actual.prefix(12))…)."
        case .extractionFailed(let detail):
            return "The archive could not be unpacked: \(detail)"
        case .runtimeNotInstalled:
            return "The Wine runtime is not installed yet."
        case .runtimeBroken(let detail):
            return "The Wine runtime is damaged: \(detail)"
        case .gptkNotFound(let detail):
            return "Game Porting Toolkit libraries were not found. \(detail)"
        case .gptkInvalid(let detail):
            return "The selected Game Porting Toolkit is not valid: \(detail)"
        case .diskImageMountFailed(let detail):
            return "The disk image could not be opened: \(detail)"
        case .bottleNotFound(let name):
            return "The bottle “\(name)” no longer exists."
        case .bottleAlreadyExists(let name):
            return "A bottle named “\(name)” already exists."
        case .invalidName(let name):
            return "“\(name)” is not a valid name."
        case .fileSystem(let detail):
            return "A file operation failed: \(detail)"
        case .processFailed(let command, let code, _):
            return "“\(command)” exited with code \(code)."
        case .processTimedOut(let command):
            return "“\(command)” did not finish in time and was stopped."
        case .executableNotFound(let path):
            return "The program could not be found at \(path)."
        case .invalidExecutable(let path):
            return "\(path) is not a Windows program (.exe, .msi, .bat or .lnk)."
        case .parseError(let detail):
            return "A file could not be read: \(detail)"
        case .missingAPIKey:
            return "No SteamGridDB API key is configured."
        case .artworkNotFound(let name):
            return "No cover art was found for “\(name)”."
        case .gameAlreadyRunning(let name):
            return "“\(name)” is already running."
        }
    }

    public var recoverySuggestion: String? {
        switch self {
        case .unsupportedHardware:
            return "Game Porting Toolkit's D3DMetal only runs on M1 or newer chips. Intel Macs are not supported."
        case .unsupportedOS:
            return "Update macOS in System Settings → General → Software Update."
        case .rosettaMissing:
            return "Click “Install Rosetta” — it is a free, one-time download from Apple."
        case .rosettaInstallFailed:
            return "Open Terminal and run: softwareupdate --install-rosetta --agree-to-license"
        case .insufficientDiskSpace:
            return "Free up space by emptying the Trash or removing large files, then try again."
        case .network, .httpStatus:
            return "Check your internet connection and click Retry. Downloads resume where they stopped."
        case .downloadCancelled:
            return "Click Retry to resume the download."
        case .checksumMismatch:
            return "The damaged file was deleted. Click Retry to download a fresh copy."
        case .extractionFailed:
            return "Make sure you have enough free disk space, then retry."
        case .runtimeNotInstalled, .runtimeBroken:
            return "Open Settings → Runtime and click “Reinstall Runtime”."
        case .gptkNotFound, .gptkInvalid:
            return "Download “Game Porting Toolkit” from developer.apple.com/games and pick the .dmg (or the mounted folder containing redist/lib)."
        case .diskImageMountFailed:
            return "Re-download the .dmg from developer.apple.com — the file may be incomplete."
        case .bottleNotFound:
            return "Refresh the Bottles list or create a new bottle."
        case .bottleAlreadyExists, .invalidName:
            return "Choose a different name using letters, numbers, spaces, dashes or underscores."
        case .fileSystem:
            return "Check that the disk is not full and that \(AppIdentity.name) can access the folder."
        case .processFailed:
            return "Open Logs to see what Wine reported. Installing runtimes (Bottles → Runtimes) fixes many problems."
        case .processTimedOut:
            return "Click “Kill All Wine Processes” and try again."
        case .executableNotFound:
            return "Edit the game and pick its executable again."
        case .invalidExecutable:
            return "Pick a Windows program ending in .exe or an installer ending in .msi."
        case .parseError:
            return "The file may be damaged. You can still add games manually."
        case .missingAPIKey:
            return "Add a free SteamGridDB API key in Settings → Artwork, or pick an image file."
        case .artworkNotFound:
            return "Pick a cover image manually from your Mac."
        case .gameAlreadyRunning:
            return "Switch to the game window, or stop it from the game page."
        }
    }

    /// Lightweight bridge so any error can be shown with a message and suggestion.
    public static func describe(_ error: Error) -> (message: String, suggestion: String?) {
        if let vessel = error as? VesselError {
            return (vessel.errorDescription ?? "Something went wrong.", vessel.recoverySuggestion)
        }
        if error is CancellationError {
            return ("The operation was cancelled.", nil)
        }
        let ns = error as NSError
        return (ns.localizedDescription, ns.localizedRecoverySuggestion)
    }
}

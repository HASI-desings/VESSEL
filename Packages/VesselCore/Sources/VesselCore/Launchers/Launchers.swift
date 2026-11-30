import Foundation

/// An official game store launcher, downloaded from the vendor's own servers.
public struct OfficialLauncher: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let vendor: String
    public let installerURL: URL
    public let installerFileName: String
    /// Silent-install arguments, when the vendor supports them.
    public let installerArguments: [String]
    /// Where the launcher ends up inside the bottle (Windows path).
    public let installedExecutable: String
    public let launchArguments: String
    public let accentHex: String
    public let symbol: String
    public let note: String

    public func installedURL(in location: BottleLocation) -> URL? {
        BottleStore.unixPath(forWindowsPath: installedExecutable, in: location.directory)
            .map(BottleStore.resolveCaseInsensitive)
    }

    public func matches(executable: URL) -> Bool {
        let file = (installedExecutable.replacingOccurrences(of: "\\", with: "/") as NSString).lastPathComponent
        return executable.lastPathComponent.caseInsensitiveCompare(file) == .orderedSame
    }
}

public enum Launchers {
    private static func url(_ string: String) -> URL {
        URL(string: string) ?? URL(fileURLWithPath: "/")
    }

    public static let steam = OfficialLauncher(
        id: "steam", name: "Steam", vendor: "Valve",
        installerURL: url("https://cdn.cloudflare.steamstatic.com/client/installer/SteamSetup.exe"),
        installerFileName: "SteamSetup.exe", installerArguments: ["/S"],
        installedExecutable: #"C:\Program Files (x86)\Steam\steam.exe"#,
        launchArguments: "-cef-disable-gpu-compositing -cef-disable-sandbox",
        accentHex: "#66C0F4", symbol: "cloud",
        note: "After Steam opens, sign in and install games from your Steam library.")

    public static let epic = OfficialLauncher(
        id: "epic", name: "Epic Games Launcher", vendor: "Epic Games",
        installerURL: url("https://launcher-public-service-prod06.ol.epicgames.com/launcher/api/installer/download/EpicGamesLauncherInstaller.msi"),
        installerFileName: "EpicGamesLauncherInstaller.msi", installerArguments: ["/qn"],
        installedExecutable: #"C:\Program Files (x86)\Epic Games\Launcher\Portal\Binaries\Win64\EpicGamesLauncher.exe"#,
        launchArguments: "-opengl -SkipBuildPatchPrereq",
        accentHex: "#E7E7E7", symbol: "square.stack.3d.up",
        note: "Sign in with your Epic account, then install games you own.")

    public static let gog = OfficialLauncher(
        id: "gog", name: "GOG Galaxy", vendor: "CD PROJEKT",
        installerURL: url("https://webinstallers.gog-statics.com/download/GOG_Galaxy_2.0.exe"),
        installerFileName: "GOG_Galaxy_2.0.exe", installerArguments: [],
        installedExecutable: #"C:\Program Files (x86)\GOG Galaxy\GalaxyClient.exe"#,
        launchArguments: "", accentHex: "#B565F5", symbol: "circle.hexagongrid",
        note: "GOG games are DRM-free — you can also import their installers directly.")

    public static let ea = OfficialLauncher(
        id: "ea", name: "EA app", vendor: "Electronic Arts",
        installerURL: url("https://origin-a.akamaihd.net/EA-Desktop-Client-Download/installer-releases/EAappInstaller.exe"),
        installerFileName: "EAappInstaller.exe", installerArguments: [],
        installedExecutable: #"C:\Program Files\Electronic Arts\EA Desktop\EA Desktop\EADesktop.exe"#,
        launchArguments: "", accentHex: "#FF4747", symbol: "bolt.circle",
        note: "Some EA titles use EA Javelin anti-cheat online.")

    public static let ubisoft = OfficialLauncher(
        id: "ubisoft", name: "Ubisoft Connect", vendor: "Ubisoft",
        installerURL: url("https://static3.cdn.ubi.com/orbit/launcher_installer/UbisoftConnectInstaller.exe"),
        installerFileName: "UbisoftConnectInstaller.exe", installerArguments: ["/S"],
        installedExecutable: #"C:\Program Files (x86)\Ubisoft\Ubisoft Game Launcher\UbisoftConnect.exe"#,
        launchArguments: "", accentHex: "#2E8BFF", symbol: "circle.circle",
        note: "Sign in with your Ubisoft account to download your games.")

    public static let battleNet = OfficialLauncher(
        id: "battlenet", name: "Battle.net", vendor: "Blizzard",
        installerURL: url("https://www.battle.net/download/getInstallerForGame?os=win&gameProgram=BATTLENET_APP&version=Live"),
        installerFileName: "Battle.net-Setup.exe", installerArguments: [],
        installedExecutable: #"C:\Program Files (x86)\Battle.net\Battle.net Launcher.exe"#,
        launchArguments: "", accentHex: "#148EFF", symbol: "shield.lefthalf.filled",
        note: "Many Blizzard games run, but Warden-protected online play may not.")

    public static let all: [OfficialLauncher] = [steam, epic, gog, ea, ubisoft, battleNet]

    public static func launcher(id: String) -> OfficialLauncher? {
        all.first { $0.id == id }
    }
}

/// Microsoft runtimes many games need. All files come from Microsoft's own download servers.
public struct RuntimeComponent: Identifiable, Hashable, Sendable {
    public struct Step: Hashable, Sendable {
        public let url: URL?
        public let fileName: String
        public let arguments: [String]
        /// A Windows path to run instead of the downloaded file (used after extraction).
        public let runWindowsPath: String?
    }

    public let id: String
    public let name: String
    public let detail: String
    public let steps: [Step]

    private static func url(_ string: String) -> URL? { URL(string: string) }

    public static let vcRedist = RuntimeComponent(
        id: "vcredist", name: "Visual C++ 2015–2022", detail: "x64 and x86 redistributables (most modern games)",
        steps: [
            Step(url: url("https://aka.ms/vs/17/release/vc_redist.x64.exe"), fileName: "vc_redist.x64.exe",
                 arguments: ["/install", "/quiet", "/norestart"], runWindowsPath: nil),
            Step(url: url("https://aka.ms/vs/17/release/vc_redist.x86.exe"), fileName: "vc_redist.x86.exe",
                 arguments: ["/install", "/quiet", "/norestart"], runWindowsPath: nil)
        ])

    public static let directX = RuntimeComponent(
        id: "directx-jun2010", name: "DirectX (June 2010)", detail: "Legacy D3DX9/10/11, XAudio2 and XInput DLLs",
        steps: [
            Step(url: url("https://download.microsoft.com/download/8/4/A/84A35BF1-DAFE-4AE8-82AF-AD2AE20B6B14/directx_Jun2010_redist.exe"),
                 fileName: "directx_Jun2010_redist.exe", arguments: ["/Q", #"/T:C:\windows\temp\dxjun2010"#], runWindowsPath: nil),
            Step(url: nil, fileName: "DXSETUP.exe", arguments: ["/silent"], runWindowsPath: #"C:\windows\temp\dxjun2010\DXSETUP.exe"#)
        ])

    public static let dotNetDesktop8 = RuntimeComponent(
        id: "dotnet8", name: ".NET Desktop Runtime 8", detail: "For launchers and tools built on modern .NET",
        steps: [
            Step(url: url("https://aka.ms/dotnet/8.0/windowsdesktop-runtime-win-x64.exe"),
                 fileName: "windowsdesktop-runtime-8-win-x64.exe", arguments: ["/install", "/quiet", "/norestart"],
                 runWindowsPath: nil)
        ])

    public static let dotNet48 = RuntimeComponent(
        id: "dotnet48", name: ".NET Framework 4.8", detail: "Older tools and mod managers (slow to install)",
        steps: [
            Step(url: url("https://go.microsoft.com/fwlink/?linkid=2088631"), fileName: "ndp48-x86-x64-allos-enu.exe",
                 arguments: ["/q", "/norestart"], runWindowsPath: nil)
        ])

    public static let all: [RuntimeComponent] = [vcRedist, directX, dotNetDesktop8, dotNet48]
}

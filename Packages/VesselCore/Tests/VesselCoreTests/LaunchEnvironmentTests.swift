import XCTest
@testable import VesselCore

final class LaunchEnvironmentTests: XCTestCase {
    let wine = URL(fileURLWithPath: "/VESSEL/Runtime/d3dmetal/bin/wine")
    let prefix = URL(fileURLWithPath: "/VESSEL/Bottles/ABC")
    let game = URL(fileURLWithPath: "/VESSEL/Bottles/ABC/drive_c/Games/Hades/Hades.exe")
    let host = ["PATH": "/usr/bin:/bin", "HOME": "/Users/me", "SECRET_TOKEN": "nope", "USER": "me"]

    func testDefaults() {
        var plain = GameSettings()
        plain.windowMode = .fullscreen
        let config = LaunchEnvironment.build(wine: wine, prefix: prefix, program: game, settings: plain,
                                             effectiveBackend: .d3dMetal, host: host)
        XCTAssertEqual(config.executable, wine)
        XCTAssertEqual(config.arguments, [game.path])
        XCTAssertEqual(config.workingDirectory?.path, game.deletingLastPathComponent().path)
        XCTAssertEqual(config.environment["WINEPREFIX"], prefix.path)
        XCTAssertEqual(config.environment["WINEDEBUG"], "fixme-all")
        XCTAssertEqual(config.environment["WINEESYNC"], "1")
        XCTAssertEqual(config.environment["WINEMSYNC"], "1")
        XCTAssertNil(config.environment["MTL_HUD_ENABLED"])
        XCTAssertNil(config.environment["WINE_D3D_CONFIG"], "D3DMetal does not use WineD3D")
        XCTAssertNil(config.environment["SECRET_TOKEN"], "Unrelated host variables must not leak into games")
        XCTAssertEqual(config.environment["HOME"], "/Users/me")
        XCTAssertTrue(config.environment["PATH"]?.hasPrefix("/VESSEL/Runtime/d3dmetal/bin:") ?? false)
        XCTAssertEqual(config.environment["DYLD_FALLBACK_LIBRARY_PATH"],
                       "/VESSEL/Runtime/d3dmetal/lib/external:/VESSEL/Runtime/d3dmetal/lib:/usr/lib")
    }

    func testTogglesArgumentsAndOverrides() {
        var settings = GameSettings()
        settings.esync = false
        settings.msync = false
        settings.metalHUD = true
        settings.advertiseAVX = true
        settings.verboseLogging = true
        settings.launchArguments = #"-windowed "-profile C:\My Saves" -fps 60"#
        settings.environment = ["WINEDEBUG": "-all", "DXVK_HUD": "1", "bad key": "x", "": "y"]
        settings.windowMode = .fullscreen
        let config = LaunchEnvironment.build(wine: wine, prefix: prefix, program: game, settings: settings,
                                             effectiveBackend: .wineD3D, host: host)
        XCTAssertNil(config.environment["WINEESYNC"])
        XCTAssertNil(config.environment["WINEMSYNC"])
        XCTAssertEqual(config.environment["MTL_HUD_ENABLED"], "1")
        XCTAssertEqual(config.environment["ROSETTA_ADVERTISE_AVX"], "1")
        XCTAssertEqual(config.environment["WINEDEBUG"], "-all", "Custom variables win over defaults")
        XCTAssertEqual(config.environment["DXVK_HUD"], "1")
        XCTAssertNil(config.environment["bad key"])
        XCTAssertNil(config.environment["DYLD_FALLBACK_LIBRARY_PATH"], "WineD3D needs no D3DMetal library path")
        XCTAssertEqual(config.environment["WINE_D3D_CONFIG"], "renderer=vulkan",
                       "The pinned Wine build has no OpenGL, so WineD3D must use Vulkan")
        XCTAssertEqual(config.arguments, [game.path, "-windowed", #"-profile C:\My Saves"#, "-fps", "60"])
    }

    func testDXVKEnvironment() {
        let config = LaunchEnvironment.build(wine: wine, prefix: prefix, program: game, settings: GameSettings(),
                                             effectiveBackend: .dxvk, host: host)
        XCTAssertEqual(config.environment["WINEDLLOVERRIDES"], "d3d11,d3d10core=n,b")
        XCTAssertEqual(config.environment["WINE_D3D_CONFIG"], "renderer=vulkan")
        XCTAssertEqual(config.environment["DXVK_ASYNC"], "1")
        XCTAssertNil(config.environment["DYLD_FALLBACK_LIBRARY_PATH"])
    }

    func testDXVKDeploymentCopiesDLLsIntoBottle() throws {
        let paths = try TestSupport.paths()
        let runtime = RuntimeManager(paths: paths)
        try TestSupport.write("dxvk64", to: runtime.dxvkDirectory.appendingPathComponent("x64/d3d11.dll"))
        try TestSupport.write("dxvk32", to: runtime.dxvkDirectory.appendingPathComponent("x32/d3d11.dll"))
        let bottle = paths.bottlesRoot.appendingPathComponent("B")
        try TestSupport.write("wine", to: bottle.appendingPathComponent("drive_c/windows/system32/d3d11.dll"))
        try FileManager.default.createDirectory(at: bottle.appendingPathComponent("drive_c/windows/syswow64"),
                                                withIntermediateDirectories: true)
        XCTAssertTrue(runtime.isDXVKInstalled)
        try runtime.deployDXVK(into: bottle)
        XCTAssertEqual(try String(contentsOf: bottle.appendingPathComponent("drive_c/windows/system32/d3d11.dll"), encoding: .utf8), "dxvk64")
        XCTAssertEqual(try String(contentsOf: bottle.appendingPathComponent("drive_c/windows/syswow64/d3d11.dll"), encoding: .utf8), "dxvk32")
    }

    func testWindowedModeUsesVirtualDesktop() {
        var settings = GameSettings()
        settings.windowMode = .windowed
        settings.virtualDesktopResolution = "2560 × 1440"
        let config = LaunchEnvironment.build(wine: wine, prefix: prefix, program: game, settings: settings,
                                             effectiveBackend: .d3dMetal, host: host)
        XCTAssertEqual(config.arguments, ["explorer", "/desktop=VESSEL,2560x1440", game.path])
    }

    func testFullscreenWindowUsesScreenSizedDesktop() {
        XCTAssertEqual(GameSettings().windowMode, .desktop, "New games default to the most compatible mode")
        let config = LaunchEnvironment.build(wine: wine, prefix: prefix, program: game, settings: GameSettings(),
                                             effectiveBackend: .dxvk, host: host, screenResolution: "3024x1964")
        XCTAssertEqual(config.arguments, ["explorer", "/desktop=VESSEL,3024x1964", game.path])
    }

    func testInvalidResolutionFallsBack() {
        var settings = GameSettings()
        settings.virtualDesktopResolution = "huge"
        XCTAssertEqual(settings.sanitizedResolution, "1920x1080")
    }

    func testInstallerKinds() {
        var plain = GameSettings()
        plain.windowMode = .fullscreen
        let msi = URL(fileURLWithPath: "/tmp/Setup.msi")
        let bat = URL(fileURLWithPath: "/tmp/run.bat")
        XCTAssertEqual(LaunchEnvironment.build(wine: wine, prefix: prefix, program: msi, settings: plain,
                                               effectiveBackend: .wineD3D, host: host).arguments,
                       ["msiexec", "/i", msi.path])
        XCTAssertEqual(LaunchEnvironment.build(wine: wine, prefix: prefix, program: bat, settings: plain,
                                               effectiveBackend: .wineD3D, host: host).arguments,
                       ["cmd", "/c", bat.path])
        XCTAssertNil(ProgramKind(url: URL(fileURLWithPath: "/tmp/readme.txt")))
    }

    func testArgumentSplitting() {
        XCTAssertEqual(ArgumentParser.split(""), [])
        XCTAssertEqual(ArgumentParser.split("  -a   -b  "), ["-a", "-b"])
        XCTAssertEqual(ArgumentParser.split(#"'single quoted' "it's""#), ["single quoted", "it's"])
        XCTAssertEqual(ArgumentParser.split(#"-path C:\Games\X """#), ["-path", #"C:\Games\X"#, ""])
        XCTAssertEqual(ArgumentParser.quoteIfNeeded("plain"), "plain")
        XCTAssertEqual(ArgumentParser.quoteIfNeeded("a b"), "'a b'")
    }

    func testCommandLineIsQuoted() {
        var plain = GameSettings()
        plain.windowMode = .fullscreen
        let config = LaunchEnvironment.build(wine: wine, prefix: prefix,
                                             program: URL(fileURLWithPath: "/Games/My Game/game.exe"),
                                             settings: plain, effectiveBackend: .wineD3D, host: host)
        XCTAssertEqual(config.commandLine, "/VESSEL/Runtime/d3dmetal/bin/wine '/Games/My Game/game.exe'")
    }
}

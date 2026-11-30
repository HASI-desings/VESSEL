import XCTest
@testable import VesselCore

final class SettingsTests: XCTestCase {
    func testDefaultsWhenMissing() throws {
        let paths = try TestSupport.paths()
        let settings = SettingsStore(paths: paths).load()
        XCTAssertEqual(settings, AppSettings())
        XCTAssertEqual(settings.defaultBackend, .d3dMetal)
        XCTAssertEqual(settings.defaultWindowsVersion, .win10)
        XCTAssertTrue(settings.checkRuntimeUpdates)
    }

    func testRoundTrip() throws {
        let paths = try TestSupport.paths()
        let store = SettingsStore(paths: paths)
        var settings = AppSettings()
        settings.customDataRoot = "/Volumes/Games/VESSEL"
        settings.checkRuntimeUpdates = false
        settings.stopGamesOnQuit = true
        settings.defaultBackend = .wineD3D
        settings.defaultWindowsVersion = .win11
        settings.useSteamGridDB = true
        settings.reduceMotion = true
        settings.defaultBottleID = UUID()
        try store.save(settings)
        XCTAssertEqual(SettingsStore(paths: paths).load(), settings)
        XCTAssertEqual(settings.dataRootURL?.path, "/Volumes/Games/VESSEL")
    }

    func testForwardCompatibleDecoding() throws {
        let paths = try TestSupport.paths()
        try TestSupport.write(#"{"stopGamesOnQuit": true, "someFutureKey": 42}"#, to: paths.settingsFile)
        let settings = SettingsStore(paths: paths).load()
        XCTAssertTrue(settings.stopGamesOnQuit)
        XCTAssertTrue(settings.checkRuntimeUpdates, "Missing keys keep their defaults")
    }

    func testCorruptFileFallsBackToDefaults() throws {
        let paths = try TestSupport.paths()
        try TestSupport.write("{ not json", to: paths.settingsFile)
        XCTAssertEqual(SettingsStore(paths: paths).load(), AppSettings())
    }

    func testOnboardingStateIsResumable() throws {
        let paths = try TestSupport.paths()
        XCTAssertEqual(OnboardingState.load(paths).step, .welcome)
        try OnboardingState(step: .toolkit, completed: false, toolkitSkipped: false).save(paths)
        let restored = OnboardingState.load(paths)
        XCTAssertEqual(restored.step, .toolkit)
        XCTAssertFalse(restored.completed)
        XCTAssertTrue(OnboardingStep.runtime < OnboardingStep.toolkit)
    }

    func testGameSettingsDecodeOldFormat() throws {
        let data = Data(#"{"backend":"wineD3D","retinaMode":true}"#.utf8)
        let settings = try JSONStore.decoder.decode(GameSettings.self, from: data)
        XCTAssertEqual(settings.backend, .wineD3D)
        XCTAssertTrue(settings.retinaMode)
        XCTAssertTrue(settings.esync)
        XCTAssertEqual(settings.windowMode, .fullscreen)
    }

    func testPathsHonourOverride() {
        let paths = AppPaths.standard(environment: ["VESSEL_HOME": "/tmp/vessel-ui"])
        XCTAssertEqual(paths.configRoot.path, "/tmp/vessel-ui")
        XCTAssertEqual(paths.bottlesRoot.path, "/tmp/vessel-ui/Bottles")
        let standard = AppPaths.standard(environment: [:])
        XCTAssertTrue(standard.bottlesRoot.path.hasSuffix("Application Support/VESSEL/Bottles"))
    }
}

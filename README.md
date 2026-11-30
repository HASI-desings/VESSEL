<p align="center">
  <img src="docs/icon.png" width="160" alt="VESSEL icon">
</p>

<h1 align="center">VESSEL</h1>
<p align="center"><b>Windows games on your Apple Silicon Mac.</b><br>
Wine + DXVK (+ optional D3DMetal), wrapped in a native, cinematic macOS app. Everything it needs is inside the download.</p>

<p align="center">
  <a href="https://github.com/HASI-desings/VESSEL/releases/latest"><b>⬇ Download the latest .dmg</b></a> ·
  <a href="#first-run-setup">Setup guide</a> ·
  <a href="#troubleshooting">Troubleshooting</a>
</p>

---

## What is VESSEL?

VESSEL is a free Mac app that runs Windows games — through Steam, Epic, GOG, EA, Ubisoft or Battle.net, from any installer, or from a game folder you already have.

Under the hood it uses two pieces of technology:

- **Wine** — translates Windows programs into something macOS understands.
- **DXVK** — translates DirectX 10/11 graphics to Vulkan/Metal, so DirectX 11 games start without anything extra.

Both ship **inside VESSEL.app** (pinned, SHA-256-verified builds) — nothing is downloaded after you install the app.
- **D3DMetal (optional)** — Apple's DirectX 11/12 → Metal translator from Game Porting Toolkit. Faster and adds DirectX 12. Apple's license doesn't allow bundling it, so if you have the toolkit `.dmg`, VESSEL imports it in one drag. Without it, games use the included DXVK.

Think of a **bottle** as a little Windows PC living inside a folder on your Mac. You install launchers and games into it, and VESSEL plays them.

### Will my game work?

The short version: **single-player and story games usually work. Online games with kernel anti-cheat don't.** VESSEL scans every game folder and shows a badge if it finds anti-cheat software (Easy Anti-Cheat, BattlEye, Ricochet, Vanguard, EA Javelin and more). It never blocks you from trying.

| Game | Mode | Expected | Why |
|---|---|---|---|
| GTA V | Story mode | ✅ Works | DirectX 11 runs well on D3DMetal |
| GTA V | GTA Online | ❌ Doesn't | BattlEye anti-cheat (since 2024) |
| Forza Horizon 4 / 5 | Campaign | ✅ Works | Good D3DMetal support |
| Elden Ring | Offline | ✅ Usually works | Launch offline; EAC blocks online play |
| Cyberpunk 2077, The Witcher 3, Hades, Hollow Knight | Single-player | ✅ Works | No kernel anti-cheat |
| The Finals | Any | ❌ Doesn't | Easy Anti-Cheat (kernel level) |
| Call of Duty | Multiplayer / Warzone | ❌ Doesn't | Ricochet kernel anti-cheat |
| Valorant / League of Legends | Any | ❌ Doesn't | Riot Vanguard (kernel driver) |
| Fortnite, Apex Legends, PUBG | Any | ❌ Doesn't | EAC / BattlEye online-only |

*"Works" means it's known to run under Wine + D3DMetal; performance depends on your Mac and the game. Results change with game updates.*

<p align="center"><img src="docs/screenshots/05-library.png" width="820" alt="Library screenshot (placeholder — see docs/screenshots)"></p>

---

## Requirements

- A Mac with **Apple Silicon** (M1, M2, M3, M4 or newer). Intel Macs are not supported — VESSEL will tell you and stop.
- **macOS 14 Sonoma or newer.**
- *Optional:* a Game Porting Toolkit `.dmg` (2.0+) or a folder containing `D3DMetal.framework`, for faster DirectX 11/12 graphics.
- About **20 GB of free space** for the runtime and a bottle, **plus the size of your games**.
- No internet needed for setup (Rosetta 2 is installed for you if it's missing; launchers like Steam of course need internet).

---

## Install VESSEL

1. Go to **[Releases](https://github.com/HASI-desings/VESSEL/releases/latest)** and download `VESSEL-x.y.z.dmg`.
2. Open the `.dmg` and **drag VESSEL into the Applications folder**.
3. **First launch:** VESSEL isn't notarized by Apple (that needs a paid developer account), so macOS will warn you the first time:
   - Open **Applications**, **right-click (or Control-click) VESSEL → Open**, then click **Open** in the dialog. You only need to do this once.
   - On macOS 15 and later, if you only see "Move to Trash", open **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to VESSEL.
   - Still blocked? Open **Terminal** and run this once, then open VESSEL normally:

```bash
xattr -dr com.apple.quarantine /Applications/VESSEL.app
```

---

## First-run setup

VESSEL guides you through four short steps. You can quit at any time — next launch picks up exactly where you stopped, and half-finished downloads resume.

<p align="center"><img src="docs/screenshots/01-welcome.png" width="720" alt="Welcome step (placeholder)"></p>

### 1. System check
VESSEL checks your chip, macOS version, Rosetta 2 and free disk space.
If **Rosetta 2** is missing, click **Install Rosetta** and confirm. (It's Apple's free Intel-to-Apple-Silicon translator; Wine needs it.)

### 2. Wine runtime
Wine and DXVK are already inside VESSEL. This step checks their **SHA-256 fingerprints**, unpacks them and test-runs Wine — automatically, in a few seconds, with no download. (Builds made from source without the bundled files download the same pinned archives instead, with resume support.)

### 3. D3DMetal (optional)
D3DMetal gives much better graphics performance in DirectX 11/12 games. It's part of Game Porting Toolkit; VESSEL doesn't bundle it.

1. If you have the **Game Porting Toolkit `.dmg`** (version 2.0 or newer), **drag it onto the drop zone**, or click **Choose File…**.
2. You can also pick a mounted toolkit volume or **any folder that contains `redist/lib`** with `D3DMetal.framework` inside.
3. VESSEL opens the disk image in the background, finds `D3DMetal.framework`, checks it's a genuine Mac library and copies it in. You'll see **"D3DMetal is connected"**.

Don't have it? Click **Skip for now** — DirectX 10/11 games run through the included DXVK, and you can add D3DMetal later in **Settings → Runtime**.

### 4. Done
Click **Enter Library**. VESSEL creates your first bottle ("Main", Windows 10) in the background — it takes about a minute.

---

## Installing games with Steam, Epic & co.

1. In the Library, click **Add Game** (⌘N) → **Store Launcher**.
2. Pick **Steam**, **Epic Games Launcher**, **GOG Galaxy**, **EA app**, **Ubisoft Connect** or **Battle.net**.
   VESSEL downloads the installer straight from the store's servers and runs it inside your bottle.
3. When the launcher opens, **sign in with your account** and install games **exactly like on a Windows PC**.
4. Back in VESSEL, click the **↻ (Scan)** button in the Library. Steam games are found automatically from Steam's own records; other games are found from their Start Menu shortcuts.
5. Click a game's cover, then **Play**.

**Tip:** You can always launch the store itself from the Library — it's added as a game tile.

## Adding games from installers or folders

**From an installer** (GOG offline installers, discs, any setup `.exe`/`.msi`):
Add Game → **Installer** → choose the `.exe` or `.msi`. When it finishes, VESSEL scans the bottle and adds the game. You can also simply **drag a `.msi` onto the window**.

**From a game folder** (e.g. copied from another PC or an external drive):
1. Add Game → **Game Folder** → choose the folder.
2. VESSEL lists every `.exe` inside, ranks them and pre-selects the real game (uninstallers, crash reporters and redistributables are marked *Helper*).
3. Check the selection and click **Add to Library**.

Picking the right `.exe`:

| Game | Pick | Notes |
|---|---|---|
| GTA V | `PlayGTAV.exe` (or `GTA5.exe`) | `PlayGTAV.exe` starts the Rockstar launcher, which then starts `GTA5.exe`. |
| Unreal Engine games | `<Name>-Win64-Shipping.exe` in `Binaries/Win64` | If the top-level `.exe` does nothing, use this one. |
| Unity games | `<GameName>.exe` | Not `UnityCrashHandler64.exe`. |
| Anything | The largest `.exe` with the game's name | Avoid `unins000.exe`, `setup.exe`, `vc_redist.exe`. |

You can change it any time in the game's settings (**Executable → Change…**). You can also **drag any `.exe` onto the VESSEL window** and choose *Add to Library* or *Run as Installer*.

---

## Playing

- **Play:** hover a cover and click **Play**, or open the game and press **Return** (⌘R also works). Play time and "last played" are tracked automatically.
- **Stop:** from the game page, the sidebar's *Now playing* panel, or ⌘. (period).
- **Per-game settings** (slider icon on the game page, ⌘⇧,):

| Setting | What it does | Recommended |
|---|---|---|
| Graphics backend | **D3DMetal** (Apple, fastest, DX11/12 — needs the toolkit), **DXVK** (included, DX10/11) or **WineD3D** (legacy) | D3DMetal if imported, otherwise DXVK (automatic) |
| Retina mode | Renders at full Retina resolution | Off for performance; on for older/lighter games |
| Metal performance HUD | FPS / GPU overlay | On while tuning |
| ESync / MSync | Faster thread synchronisation | On |
| Advertise AVX | Lets games that require AVX start (macOS 15+) | Only if the game refuses to start mentioning AVX |
| Display mode | Fullscreen, or windowed inside a virtual desktop at a resolution you choose | Fullscreen; windowed for launchers that misbehave |
| Launch arguments & environment | Passed straight to the game | e.g. `-windowed`, `-skipintro` |

**Recommended in-game graphics settings:** start with the game's *Medium* preset, turn on the game's own upscaler (FSR/XeSS) if it has one, cap the frame rate at 60 (or 30 on base M1/M2), and play at a lower in-game resolution with Retina mode off — macOS scales it nicely.

**Fullscreen:** most games go fullscreen by themselves. If a game opens in a small window, use the game's own display settings, or set *Display mode → Windowed* with your screen's resolution.

**Controllers:** Xbox, PlayStation (DualShock 4 / DualSense) and most MFi controllers connect via Bluetooth in **System Settings → Bluetooth** and show up in games as an Xbox controller. Connect the controller **before** launching the game.

---

## Troubleshooting

Every launch writes a log. Open **Logs** in the sidebar (⌘3): lines with `err:` are highlighted in red and usually point at the problem. **Copy Diagnostics** puts a full report (Mac, runtime, bottles, games and the latest log) on your clipboard for bug reports.

| Problem | Try this |
|---|---|
| **"DX11 feature level 10.0 is required"** | Update to VESSEL 1.1+ — DirectX 11 now runs through the included DXVK. Make sure the game's backend is D3DMetal or DXVK (not WineD3D). |
| **Black screen** | Switch the graphics backend between **DXVK** and **D3DMetal**. Turn **Retina mode off**. Try *Windowed* mode. |
| **Crashes on launch** | Bottles → your bottle → **Runtimes** → install **Visual C++ 2015–2022** and **DirectX (June 2010)**. Check the log for `err:module` lines naming a missing DLL. |
| **"Missing DLL" / "MSVCP140.dll not found"** | Install **Visual C++ 2015–2022**. For `d3dx9_43.dll`, `xinput1_3.dll`, `XAudio2_7.dll` install **DirectX (June 2010)**. For launchers built on .NET, install **.NET Desktop Runtime 8**. |
| **Low FPS** | Import D3DMetal if you can (sidebar shows **D3DMetal active**). Lower in-game resolution, Retina mode off, enable the Metal HUD to see GPU load, close other apps, plug in your MacBook. |
| **Game needs AVX** | Turn on **Advertise AVX** (requires macOS 15+). |
| **Launcher window is blank or flickers** | Set the launcher's Display mode to **Windowed**; for Steam keep the default arguments VESSEL adds. |
| **Online mode won't connect / "anti-cheat error"** | Expected for kernel anti-cheat games (see the badge). Story/offline modes may still work. |
| **Something is stuck** | Logs → **Kill All Wine Processes** (⌥⌘K). |
| **A bottle is broken** | Bottles → **Reset Bottle…** (fresh Windows; installed programs inside are removed) or create a new bottle. |
| **Video cutscenes are black** | Some games need GStreamer. Install the free *GStreamer runtime* package from gstreamer.freedesktop.org. |
| **Runtime damaged** | Settings → Runtime → **Reinstall…** |

Advanced users: every bottle has **Wine Configuration (winecfg)**, **Registry Editor**, **Command Prompt**, **Task Manager**, **Control Panel**, **Explorer** and **Open C: Drive** in Finder.

---

## Settings (⌘,)

- **General** — default graphics backend and Windows version, stop games on quit, reduce motion.
- **Runtime** — runtime version, reinstall, update check (informational: VESSEL only installs Wine builds that are pinned and checksum-verified in an app release), Game Porting Toolkit import.
- **Artwork** — optional [SteamGridDB](https://www.steamgriddb.com) API key (stored in your Keychain) to fetch covers automatically. You can always pick any image yourself.
- **Storage** — move bottles to another drive, clear the download cache, **Uninstall everything**.

Data lives in `~/Library/Application Support/VESSEL` (bottles in `Bottles/<id>`, plus `Runtime`, `GPTK`, `Logs`, `Covers`), and downloads in `~/Library/Caches/VESSEL`.

---

## Building from source

Requirements: macOS 14+, Xcode 16+, [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
```

```bash
git clone https://github.com/HASI-desings/VESSEL.git && cd VESSEL && xcodegen generate && open VESSEL.xcodeproj
```

Run the core unit tests (no Xcode project needed):

```bash
cd Packages/VesselCore && swift test
```

The headless `vesselctl` tool drives the same core pipeline as the app (used by CI):

```bash
cd Packages/VesselCore && swift run vesselctl install-runtime && swift run vesselctl create-bottle Test
```

### Project layout

```
App/                      SwiftUI app (MVVM): Theme, Onboarding, Main, Library, Bottles, Logs, Settings
Packages/VesselCore/      Core logic as a Swift package (no UI)
  Runtime/                Pinned Wine manifest, resumable downloader, SHA-256, install, GPTK import
  Bottles/                Bottle model + on-disk CRUD
  Process/                Launch environment assembly, Wine process runner, logs, process tracking
  Library/                Games, Steam .acf/.vdf parser, .lnk parser, executable ranking, artwork
  AntiCheat/              Anti-cheat signature scanner
  Launchers/              Official launchers + Microsoft runtimes, install service
  Settings/               Settings & resumable onboarding state
  Tests/                  XCTest suites + fixture folders
UITests/                  XCUITest: onboarding navigation/resume, empty library, add-game sheet
.github/workflows/        CI (build, tests, real-Wine integration) and Release (.dmg)
```

**Renaming:** the app name lives in one constant — `AppIdentity.name` in `Packages/VesselCore/Sources/VesselCore/App/AppIdentity.swift` — plus `PRODUCT_NAME` in `project.yml`.

### What CI verifies on every push

1. **Core** — release build with warnings as errors + all unit tests (checksums, bottle CRUD, Steam manifests, `.lnk` parsing, anti-cheat fixtures, launch environment, settings persistence, GPTK validation, executable ranking).
2. **App** — universal (arm64 + x86_64) Release build with **zero warnings**, then UI tests.
3. **Integration on a real Apple Silicon Mac** — downloads the pinned Wine runtime, verifies its SHA-256, creates a bottle with `wineboot`, runs `wine --version`, then runs a `hello.exe` compiled with mingw-w64 in CI inside the bottle and checks its output. Logs are uploaded as artifacts.

Tagging `v*` builds, ad-hoc signs and packages a `.dmg` with an Applications shortcut and publishes a GitHub Release.

---

## Credits & legal

- **License:** VESSEL is released under the **MIT License** (see [LICENSE](LICENSE)). It was written from scratch and does **not** reuse code from Whisky or CrossOver.
- **[Wine](https://www.winehq.org)** — the Wine project, LGPL-2.1+. Source: winehq.org; the macOS build is from Gcenx.
- **[Gcenx macOS Wine builds](https://github.com/Gcenx/macOS_Wine_builds)** — prebuilt Wine for macOS by Gcenx (LGPL); bundled unmodified.
- **[DXVK-macOS](https://github.com/Gcenx/DXVK-macOS)** — DXVK (zlib license) for MoltenVK by Gcenx; bundled unmodified.
- **Apple Game Porting Toolkit / D3DMetal** — © Apple Inc. Not bundled with VESSEL; you import it yourself.
- **[Whisky](https://github.com/Whisky-App/Whisky)** and **CrossOver** — inspiration for what a great Wine front-end can be. No code was copied.
- **[SteamGridDB](https://www.steamgriddb.com)** — optional cover art.

All trademarks belong to their owners; VESSEL is not affiliated with Apple, Valve, Epic Games, CD PROJEKT, Electronic Arts, Ubisoft, Blizzard or Microsoft.

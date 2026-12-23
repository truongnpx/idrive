# iDrive Architecture

This document explains how iDrive turns cloud storage into local macOS volumes, the main design decisions, and where to look when changing the code.

## Goals and non-goals

**Goals**

- Real filesystem volumes that any macOS app can read and write (`open`, `ls`, `cp`, editors, media tools…).
- No kernel extension, no system extension, no administrator password for normal use, no Apple Developer ID required to build or run.
- Self-contained: one `.app` with its sync engine embedded, no external service or account.
- Native SwiftUI app that builds with the Command Line Tools alone (SwiftPM, no `.xcodeproj`).
- Full feature set for daily use: 12 providers, OAuth in the browser, own OAuth client support, file manager, transfers, VFS tuning, bandwidth limits, health checks, auto-remount with backoff, Finder Locations integration, menu bar, logs, updates.

**Non-goals**

- Replacing the provider's web UI (sharing, permissions, Google Docs online export, version history…).
- Two-way background sync of the whole drive (the volume gives on-demand access instead).
- Supporting macOS versions older than 13.

## High-level view

```
┌──────────────────────────────── iDrive.app ────────────────────────────────┐
│  iDrive (executable)                                                       │
│    @main iDriveApp (SwiftUI)  ── WindowGroup(RootView) + Settings          │
│         │  .commands { AppCommands }                                       │
│         │  .environmentObject(AppModel.shared, Localizer.shared)           │
│         ▼                                                                  │
│  iDriveKit (library)                                                       │
│    AppModel (@MainActor, ObservableObject)  ← single source of UI truth    │
│      ├── DriveStore        drives.json                                     │
│      ├── SettingsStore     settings.json                                   │
│      ├── RcloneEngine      binary lookup, config, OAuth, lsjson, rc, copy  │
│      ├── MountService      per-drive rclone serve webdav + mount_webdav    │
│      ├── TransferCenter    upload/download queue with progress             │
│      ├── RemoteBrowser     per-drive file listing & mutations              │
│      ├── StatusBarController (AppKit NSStatusItem)                         │
│      ├── AppLog / Notifier / UpdateChecker / LoginItem                     │
│      └── health loop (15 s) and stats loop (2 s)                           │
│                                                                            │
│  Views: RootView, SidebarView, DashboardView, DriveDetailView,             │
│         FileBrowserView, TransfersView, AddDriveSheet, SettingsView, LogsView │
└────────────────────────────────────────────────────────────────────────────┘
        │ Process (Foundation)                        │ Network (loopback)
        ▼                                             ▼
  rclone serve webdav  ────────────────────────▶  http://127.0.0.1:<port>/<token>/
        │
        ▼
  /sbin/mount_webdav  ──▶  ~/iDriveVolumes/<volume name>   (type: webdav)
```

## Mounting: how a drive becomes a volume

1. **Pick ports and a token.** `Ports.swift` asks the kernel for a free TCP port for `rclone serve webdav` and another for rclone's `--rc` control API, and generates a random token (`swift─random` hex). The token is part of the URL base path so nothing else on the machine can talk to the WebDAV server.
2. **Start rclone.** `MountService.mount` launches the embedded binary:

   ```
   rclone --config <support>/rclone.conf serve webdav <remote>:<root> \
     --addr 127.0.0.1:<port> --baseurl /<token> \
     --vfs-cache-mode <off|minimal|writes|full> \
     --cache-dir <support>/cache/<drive-id> \
     --dir-cache-time <n> --vfs-cache-max-size <size> \
     [--bwlimit <limit>] [--read-only] [extra flags] \
     --rc --rc-addr 127.0.0.1:<rc-port> --rc-no-auth \
     --log-file <support>/logs/drive-<id>.log \
     --timeout 10m --contimeout 30s --stats 0 --umask 022
   ```

   `--stats 0` turns off rclone's own periodic stats because the app polls `core/stats` on the `rc` port when it needs numbers (every 2 s for mounted drives and during transfers).
3. **Wait for the server.** The app polls `http://127.0.0.1:<port>/<token>/` until it answers (up to 60 s), watching the rclone process at the same time. If rclone exits early, `MountService.startupFailure` reads stderr plus only the log written since this attempt and maps DNS failures, expired tokens/401/`invalid_grant` and port clashes to actionable messages. On timeout the process is terminated and cleaned up. `AppModel` then retries failed mounts with exponential backoff (5/10/20/40/60 s) while `autoReconnect` is on, so a transient network/DNS hiccup recovers without user action.
4. **Mount it.** `/sbin/mount_webdav -S "http://127.0.0.1:<port>/<token>/" "<mount path>"`. This is the same WebDAV client macOS uses in Finder; it is a normal user-space mount, no root needed.
5. **Verify.** `MountService.isVolumeMounted(path)` calls `statfs`, checks `f_fstypename == "webdav"` and compares the mount point with the requested path. The comparison resolves symlinks and **case-folds** both paths, because the default macOS filesystem is case-insensitive: `statfs` can report a different capitalisation than the one the app passed to `mount_webdav`, which would otherwise produce false negatives. If verification fails, the helper process is terminated, `diskutil unmount force` cleans up, and the error is surfaced to the UI.
6. **Unmount.** `diskutil unmount <path>` (falling back to `umount -f`) → terminate rclone → remove the session. The mount directory itself is kept (it may contain no data).
7. **Crash recovery.** On startup `MountService.cleanStaleMounts` unmounts any WebDAV volume under the mount root that does not belong to a live session and `pkill -f "serve webdav <remote>:"` for orphaned rclone servers from a previous run.

Volume names are sanitised (`/` → `-`, leading dots stripped, empty → "Drive") and `MountService.uniqueMountPath` appends ` (2)`, ` (3)`… when two drives would share a name.

### Mount roots

| Setting | Path | Notes |
| --- | --- | --- |
| `home` (default) | `~/iDriveVolumes` | Always writable, no privileges. |
| `volumes` | `/Volumes/iDrive` | Created with one `osascript … with administrator privileges` prompt; falls back to `home` if cancelled. |
| `custom` | user-chosen | Must exist and be writable. |

`/Volumes` itself is not writable by normal users on modern macOS, hence the default under the home folder. In Finder, volumes under `~/iDriveVolumes` are reachable by path but are not listed in the **Locations** sidebar; mounting under `/Volumes/iDrive` makes them appear there like any network volume. The dashboard shows a banner (dismissable) and **Settings › Mount point** has the button; both call `SystemSetup.enableVolumesRoot()` (a single `/usr/bin/osascript … with administrator privileges` `mkdir`/`chown`, no installed helper). On success the app switches to `.volumes` and remounts mounted drives there.

## Providers and credentials

`ProviderCatalog` (`Models/Provider.swift`) declares 12 providers with their rclone type, OAuth or field-based auth, fixed parameters (`scope=drive`, `drive_type=personal`, `vendor=nextcloud`…), and docs link.

- **OAuth providers** use `rclone authorize <type> [clientID clientSecret] --config <conf>` via `RcloneEngine.authorize`. rclone prints an authorization URL, opens the browser, waits for the callback on fixed port `127.0.0.1:53682` and prints the resulting token JSON. `RcloneEngine.authorize` streams the output to `DriveComposer` for status display, has a 10-minute timeout, and can be cancelled (the process is terminated). Because only one helper can own port 53682, `RcloneEngine` keeps a generation counter (so a late result/error from a cancelled attempt can't overwrite a new one), serialises attempts, terminates the previous helper and sweeps leftover `rclone authorize` helpers from this app on startup, before each sign-in and on quit. `DriveComposer` uses its own generation token; closing or cancelling the add-drive sheet always calls `cancelSignIn()`. `parseToken(from:)` extracts the token; `DriveComposer.submit()` then writes it with `rclone config create <name> <type> token=… <params>` and, for Google Drive / OneDrive with a custom app, `client_id` / `client_secret`.
- **Google Drive / OneDrive OAuth client**: one-click sign-in uses rclone's shared clients, so `useCustomClient` defaults to `false` for every provider. `AddDriveSheet` keeps an optional **Use your own OAuth app (optional)** disclosure; for Google Drive it shows concise Google Cloud Console steps and a link only when the toggle is on. `DriveComposer` requires both Client ID and secret when `useCustomClient` is on (sign-in stays disabled, and submit re-validates), and `RcloneEngine.friendlyMessage` maps Google's sign-in rate-limit error to guidance to open that disclosure. rclone's shared Google client will be heavily rate-limited from 1 April 2027.
- **OneDrive drive selection**: rclone's `config create` flow asks which drive to use and silently selects the first entry from Microsoft Graph `/me/drives` when stdin is closed. Some Microsoft accounts list unreachable phantom drives first (SharePoint-style `b!…` IDs), which makes rclone retry forever and the add-drive sheet stay on “Creating…”. `OneDriveResolver` therefore queries Graph directly (`/me/drive`, falling back to valid roots from `/me/drives`) and passes the working ID as `config_driveid=…` (plus `config_drive_ok=true`) for both create and update. `RcloneEngine.runConfigCommand` additionally puts a 75-second deadline on every `rclone config create/update` call and terminates the process on timeout, so a stuck engine can never hang the UI indefinitely.
- **Field providers** simply collect values and pass them as `key=value` pairs to `rclone config create`.
- Remote names are generated as `idrive-<provider-id>-<4 hex>` and kept separate from the display name, so renaming a drive does not touch `rclone.conf`.
- `rclone.conf` is written by rclone; `RcloneEngine.secureConfigFile()` sets permissions to `0600`.

## Data model

- `Drive` (Codable): `id`, `name`, `providerID`, `remoteName`, `rootPath`, `options: MountOptions`, `autoMount`, `createdAt`, optional `volumeName`. Stored in `drives.json` (no secrets).
- `MountOptions`: `readOnly`, `cacheMode` (`off`/`minimal`/`writes`/`full`), `cacheMaxSize`, `dirCacheTime`, `bandwidthLimit`, `extraFlags`.
- `AppSettings`: language, launch at login, notifications, menu bar visibility, mount root, auto-reconnect, health interval, default cache/bandwidth settings, concurrent transfers, automatic update checks. Decoding is tolerant: missing keys fall back to defaults (`init(from:)`), which keeps settings forward/backward compatible.
- `MountState`: `unmounted`, `mounting`, `mounted(path, since)`, `failed(message)` — held in `AppModel.states`.
- `Transfer`: id, title, detail, direction, state (`queued`, `running`, `completed`, `failed`, `cancelled`), bytes/total/speed, timestamps, driveID.

Files (all under `~/Library/Application Support/iDrive/`): `drives.json`, `settings.json`, `rclone.conf`, `logs/`, `cache/`.

## Concurrency and app lifecycle

- `AppModel` is `@MainActor` and `ObservableObject`; views observe it via `@EnvironmentObject`. All state mutations happen on the main actor.
- `bootstrap()` runs once from `RootView.task`: localise, install the status bar, resolve the engine (`RcloneEngine.refresh()` → `rclone version`), clean stale mounts, request notification permission, register login item, start the health and stats loops, then auto-mount drives sequentially (with a short delay between mounts so Finder/mount_webdav do not race).
- **Health loop**: every `max(5, healthInterval)` seconds, for each mounted drive check `session.isAlive` and `isVolumeMounted`. If either fails, mark failed, log, and if `autoReconnect` remount with a backoff (1.5 s × attempt, up to 3 attempts, then notify).
- **Stats loop**: every 2 s, call `core/stats` on each mounted drive's rc port and publish `TransferStats` for the detail view.
- **Transfers**: `TransferCenter` holds a queue and a `running` set; `pump()` starts queued jobs up to `maxConcurrent`. Each job is a `Task` running `rclone copy <src> <dst> --stats 600ms --stats-log-level NOTICE --use-json-log --transfers 1 --checkers 8 --log-level ERROR --create-empty-src-dirs`; JSON stat lines are parsed by `RcloneEngine.consumeStatsLine` into `TransferStats` (bytes, total, speed, ETA). `cancel` cancels the task and terminates the rclone process (`cancelTransfer(id:)`); finished jobs call `onFinished` so the file browser reloads.
- **Processes**: `ShellTask` runs `Process` with pipes read on background queues until EOF, then resolves the continuation once the process exited **and** both pipes closed. This fixes the classic race where a fast process (`echo`) exits before pipes are drained. It also supports line callbacks used for OAuth output and JSON stats.
- **Shutdown**: `AppDelegate.applicationShouldTerminate` returns `.terminateLater`, awaits `AppModel.shutdown()` (cancels loops and unmounts all drives), then replies `true` so no stale volumes are left behind.

### SwiftUI scene & crash notes

- SwiftUI's `MenuBarExtra(isInserted:)` bound to an `ObservableObject` triggered a scene-graph recursion crash on macOS 26/27 (`AppGraph.sceneList → … → AppCommands.body` with ~1700 recursion levels). The app therefore hosts the menu bar with a native `NSStatusItem` (`StatusBarController`) and keeps `Commands` builders small (a fixed set of buttons, not observing high-frequency state). Avoid reintroducing `MenuBarExtra` with dynamic bindings or large `Commands` builders without testing on the latest macOS.
- The Command Line Tools SDK ships `SwiftUI.State` but not the `SwiftUIMacros` compiler plugin, so `@State` fails to expand with CLT-only toolchains. `Core/Theme.swift` defines `public typealias UIState<Value> = State<Value>` and views use `@UIState`; this resolves to the ordinary `State` property wrapper on every toolchain and keeps `swift build` working without Xcode.
- Window size: `.defaultSize(width: 1140, height: 740)` plus `.frame(minWidth: 960, minHeight: 620)`. The saved window frame is restored by AppKit.

## File browser

`RemoteBrowser` (per drive, `ObservableObject`) wraps `RcloneEngine.lsjson`, `mkdir`, `deleteFile`/`purge`, `moveTo`, and a temporary preview download. It keeps `entries`, `path`, back/forward stacks, `sortKey`/`ascending`, `viewMode` (list/grid), `searchText`, `selection`, `isReadOnly`, and a breadcrumb list. Search filters the loaded entries locally. `FileBrowserView` supports multi-select with `⌘`/`⇧`, double-click open/preview, context menu actions, drag-and-drop upload via `.dropDestination(for: URL.self)`, new-folder and rename sheets, and a delete confirmation.

## Security model

- WebDAV server binds **only** `127.0.0.1`, on a random ephemeral port, behind a random 32-hex-character path token; rclone's `rc` port is also loopback-only and is required for stats/cancel only.
- No inbound network exposure, no privileged helper, no kernel code, no LaunchDaemon. `mount_webdav` runs as the user.
- Credentials and OAuth tokens live only in `rclone.conf` (`0600`) in the user's Application Support folder; `drives.json` and `settings.json` contain no secrets.
- The only outbound traffic is to the configured cloud provider and `api.github.com` for update checks.
- Code is ad-hoc signed. Users with a Developer ID can re-sign and notarize (see README).

## UI structure

- `RootView` is a `NavigationSplitView`: `SidebarView` (overview, transfers, drives, add drive, logs, settings) and a detail area switching on `AppModel.route` (`dashboard`, `transfers`, `drive(UUID)`, `logs`, `settings`).
- `DashboardView`: gradient hero, four `StatTile`s (drives, total storage, active transfers, engine version), drive cards with usage bar, mount/unmount/reveal/edit, and recent activity.
- `DriveDetailView`: drive header with quota, mount path, cache mode, bandwidth and auto-mount summary; tabs for Files (`FileBrowserView`), Activity (stats + rclone status), and Settings (edit drive).
- `AddDriveSheet`: provider picker with icons and localised taglines, form for name/root, auth section (OAuth button with status or fields), advanced options, create/save.
- `TransfersView`: running and finished sections with progress bars, speed, ETA, cancel and clear.
- `SettingsView`: General (language, launch at login, menu bar, notifications, auto-reconnect, updates), Mount point (home folder, `/Volumes/iDrive`, custom; health-check interval), Performance (cache defaults, bandwidth, concurrent transfers), Engine (version, path, config file, re-check, reveal config, unmount all), About.
- `LogsView`: app log and per-drive rclone logs with copy/clear/refresh.
- Theme: indigo/violet accent, rounded cards, SF Symbols, system materials; supports dark and light appearance.

## Localisation

`Localizer` is an `ObservableObject` mapping English keys to Vietnamese strings in a dictionary, applied across all views via `loc.t("…")`. Missing keys fall back to the English key itself, so partial translations are safe. Language can be `system`, `en`, or `vi`. Provider taglines, cache-mode explanations and errors are included.

## Formatting and helpers

- `Fmt.bytes`, `Fmt.speed`, `Fmt.bandwidth`, `Fmt.duration`, `Fmt.relativeDate` — consistent binary/decimal formatting in the UI.
- `Shell.run` is the one-shot helper (`Process` + pipes + timeout); `ShellTask` is the streaming variant.
- `Ports.free()` binds port 0, reads the assigned port and closes the socket; `Ports.token()` returns random hex.
- `Notifier` wraps `UNUserNotificationCenter`; `LoginItem` wraps `SMAppService.mainApp`; `UpdateChecker` compares `CFBundleShortVersionString` with the latest GitHub release tag.
- `AppLog` is a `@MainActor` ring buffer (300 lines) mirrored to `logs/idrive.log`.

## Tests

`Tests/iDriveKitTests/CoreTests.swift`, `ShellTests.swift`, `OneDriveResolverTests.swift` (the live Graph check only runs when `IDRIVE_TEST_ONEDRIVE_TOKEN` is set) and `RecoveryTests.swift` (serialised) use `swift-testing` because `XCTest` is not available in a Command-Line-Tools-only install (the package is declared in `Package.swift` as a test-only dependency).

32 tests cover OAuth token parsing and fallback, OneDrive drive-ID token parsing and candidate ordering, rclone nanosecond dates, `RemoteEntry` decoding, transfer stats decoding, remote target path joining, volume-name sanitising, unique mount path against existing files/dirs, version comparison, bandwidth formatting, settings round-trip and tolerant decoding, provider catalog integrity, breadcrumbs, localisation fallback, transfer finish states, cache-mode coverage, mount startup failure diagnostics (DNS, expired sign-in, stderr fallback, log offset), Google rate-limit messaging, shared-client defaults and own-client gating, stale OAuth helper cleanup, cancellation, and real process execution (`/bin/echo`, `rclone version`, fake OAuth helper). `RcloneEngine` accepts an injectable binary URL so tests never mutate global environment variables.

## Build and release

- `Package.swift`: one executable target `iDrive` (thin `@main` app), one library `iDriveKit`, one test target. Swift 6 tools, Swift 5 language mode per target, macOS 13 minimum.
- `scripts/fetch-rclone.sh`: downloads pinned rclone v1.76.1 zips from `downloads.rclone.org`, verifies pinned SHA-256 checksums (plain `case` lookup for bash 3.2 compatibility), installs `Vendor/rclone[-arm64|-amd64]`, and for `universal` runs `lipo` to produce a fat binary.
- `scripts/build-app.sh`: `swift build` (optionally `--arch arm64 --arch x86_64`), generates the icon if missing (`scripts/make-icon.swift` → `Resources/icon-1024.png` → `sips` + `iconutil` → `Resources/AppIcon.icns`), assembles `iDrive.app/Contents/{MacOS,Resources,Info.plist,PkgInfo}`, embeds `rclone` in `Contents/Resources/bin/rclone`, strips symbols, and ad-hoc signs (`codesign --force --sign -`, rclone first, then the bundle with `--identifier com.truongnpx.idrive`, verified with `--verify --deep --strict`).
- `scripts/make-dmg.sh`: stages `iDrive.app`, an `Applications` symlink and a short `Read me.txt`, creates a compressed HFS+ DMG with `hdiutil`, and writes a `.sha256`.
- GitHub Actions:
  - `.github/workflows/ci.yml`: on push to `main`, pull requests and manual dispatch — `swift build` + `swift test` on `macos-15`.
  - `.github/workflows/release.yml`: on `v*` tags or manual dispatch with a version input — tests, universal rclone fetch, universal app build, DMG creation, and `gh release create` with the DMG and `.sha256` attached (using `GITHUB_TOKEN` with `contents: write`).
- Local helper targets: `Makefile` (`build`, `test`, `run`, `engine`, `universal`, `app`, `app-universal`, `dmg`, `release`, `clean`).

## Future work

- Additional provider presets (OneDrive for Business, shared drives, R2/Wasabi/MinIO presets).
- Selective sync / exclusion rules and per-drive status items in the menu bar.
- Sparkle-based updates once releases are Developer ID signed and notarized.
- More localisations and accessibility labels.

<p align="center">
  <img src="Resources/icon-1024.png" width="128" alt="iDrive icon">
</p>

<h1 align="center">iDrive</h1>

<p align="center">
  <b>Every cloud, one Finder.</b><br>
  Mount Google Drive, OneDrive, Dropbox, WebDAV, S3… as real volumes on macOS.<br>
  A native SwiftUI macOS app — no kext, no admin password, no subscription.
</p>

<p align="center">
  <a href="https://github.com/truongnpx/idrive/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/truongnpx/idrive?style=flat-square"></a>
  <a href="https://github.com/truongnpx/idrive/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/truongnpx/idrive/actions/workflows/ci.yml/badge.svg"></a>
  <img alt="macOS 13+" src="https://img.shields.io/badge/macOS-13%2B-blue?style=flat-square">
  <img alt="Apple Silicon + Intel" src="https://img.shields.io/badge/Apple%20Silicon%20%2B%20Intel-universal-lightgrey?style=flat-square">
  <a href="LICENSE"><img alt="MIT" src="https://img.shields.io/badge/license-MIT-green?style=flat-square"></a>
</p>

<p align="center">
  <a href="README.md">Tiếng Việt</a> · <b>English</b>
</p>

![iDrive dashboard](docs/screenshots/dashboard.jpg)

---

## Why iDrive?

Apps like Mountain Duck, CloudMounter or ExpanDrive are handy, but they cost a subscription and still make you install their software. iDrive does one job — turn cloud storage into a real disk — using native macOS tools and a bundled open-source engine:

- **A real volume in Finder.** Any app (Terminal, VS Code, Final Cut, Word…) can read and write through `~/iDriveVolumes/<Drive name>` without syncing everything to local disk first.
- **No kext, no admin rights.** iDrive runs a private WebDAV server on `127.0.0.1` (random port + secret token) and mounts it with macOS's built-in `/sbin/mount_webdav`. Works on Apple Silicon and Intel.
- **No third-party service in the middle.** The whole stack is open source, the rclone engine ships inside the app, and there is no iDrive account, server or telemetry.
- **Modern, bilingual SwiftUI UI** (English / Vietnamese), dark and light mode, built for quick work.

## Screenshots

| File browser & drive | Add a drive |
| --- | --- |
| ![File browser](docs/screenshots/file-browser.jpg) | ![Add drive](docs/screenshots/add-drive.jpg) |
| **Transfers** | **Settings** |
| ![Transfers](docs/screenshots/transfers.jpg) | ![Settings](docs/screenshots/settings.jpg) |

> Screenshots use illustrative data (two demo drives backed by a local folder).

## Features

### Drives & mounting
- **12 built-in providers**: Google Drive, OneDrive, Dropbox, Box, pCloud, Yandex Disk, MEGA, Nextcloud, WebDAV, Amazon S3, Backblaze B2 and SFTP.
- **Browser-based OAuth** for Google Drive, OneDrive, Dropbox, Box, pCloud and Yandex Disk; credential / key fields for the rest.
- **Custom OAuth app** (Client ID / secret): required for Google Drive (Google rate-limits rclone's shared client and it will stop working during 2026), optional for OneDrive.
- Mount only a **sub-folder** of a drive (e.g. `Projects` or `Work/2026`).
- **Auto-mount on launch**, mount / unmount one or all drives, reveal in Finder, copy mount path.
- Per-drive **read-only** mode.
- **Auto reconnect**: health check every 15 s (configurable); if a volume disappears iDrive remounts it; if an initial mount fails (flaky network, DNS, freshly expired token…), iDrive retries automatically with backoff (5 → 10 → 20 → 40 → 60 s) instead of giving up.
- **Finder integration**: enable once from the dashboard or **Settings › Mount point** to create `/Volumes/iDrive` (one admin prompt). Drives mounted there appear under **Finder › Locations** as real network volumes.
- **Crash cleanup**: on launch, stale WebDAV volumes, orphaned rclone servers and leftover `rclone authorize` helpers from a previous sign-in are cleaned up (freeing port 53682 so the next sign-in can't get stuck).
- **Storage quota / usage** per drive when the provider reports it.

### Visual file manager
- **List and grid** views, sort by name / size / modified, instant search.
- **Upload** files and whole folders, or **drag and drop** from Finder; **download** to your Downloads folder.
- **Open files** with the default app (previewing a temporary copy when needed) and reveal them in Finder.
- **Rename**, **delete** (with confirmation), **new folder**, copy path.
- Back / forward / up navigation, clickable **breadcrumbs**, editable path.

### Transfers
- Upload / download queue with **live progress, speed and time** (read from rclone's `core/stats`).
- **Cancel** a transfer, clear finished rows, limit concurrent transfers.

### Tuning & control
- **VFS cache modes**: Off / Minimal / Writes / Full, explained right in the UI.
- **Cache size limit** (e.g. `10G`) and **directory cache time** (e.g. `1m`).
- **Bandwidth limit** per drive (e.g. `10M`, `500K`).
- **Extra rclone flags** for power users.
- **Mount root**: `~/iDriveVolumes` by default (no privileges needed), optional `/Volumes/iDrive` (one-time admin prompt to create the folder) or any custom folder.

### System integration
- Native AppKit **menu bar icon**: see drives, mount / unmount, open the app, jump to Transfers / Settings, quit.
- **System notifications** when a drive cannot be reconnected.
- **Launch at login** via `SMAppService`.
- **Log viewer** for the app log and each drive's rclone log, with copy and clear.
- **Update checker** against GitHub Releases, automatic or manual (`iDrive ▸ Check for Updates…`).
- **English / Vietnamese UI**, following the system language or chosen manually.

## Supported providers

| Provider | Sign-in | Notes |
| --- | --- | --- |
| Google Drive | Browser OAuth | **Own OAuth client (Desktop app) required** — shared client is rate-limited |
| OneDrive | Browser OAuth | Personal accounts; custom OAuth app supported |
| Dropbox | Browser OAuth | |
| Box | Browser OAuth | |
| pCloud | Browser OAuth | |
| Yandex Disk | Browser OAuth | |
| MEGA | Email + password | |
| Nextcloud | Server URL + user + app password | |
| WebDAV | URL + user + password | Works with any WebDAV server |
| Amazon S3 | Access key + secret + region/endpoint | S3-compatible services (MinIO, R2, Wasabi…) via endpoint |
| Backblaze B2 | Account ID/key + application key | |
| SFTP | Host + user + password | |

> The bundled rclone engine supports 40+ other backends; version 1.0 ships UI presets for the providers above.

## Installation

### Option 1: Download a build (recommended)

1. Open **[Releases](https://github.com/truongnpx/idrive/releases/latest)** and download `iDrive-<version>.dmg`.
2. Open the DMG and drag **iDrive.app** into **Applications**.
3. Launch iDrive from Applications.

> **Gatekeeper note:** free GitHub builds are *ad-hoc signed* (no Apple Developer ID certificate), so on first launch macOS may say *"iDrive can't be opened because Apple cannot check it for malicious software"*.
> To open it: **right-click iDrive.app › Open › Open**, or run:
>
> ```bash
> xattr -dr com.apple.quarantine /Applications/iDrive.app
> ```
>
> If you have a Developer ID certificate, see [Signing & notarizing](#signing--notarizing).

**Requirements:** macOS 13 Ventura or later, Apple Silicon or Intel (releases are universal).

### Option 2: Build from source

Requirements: macOS 13+ and the **Command Line Tools** (`xcode-select --install`) — full Xcode is not required. `swift test` fetches the `swift-testing` package via SwiftPM.

```bash
git clone https://github.com/truongnpx/idrive.git
cd idrive

# App for the current architecture -> dist/iDrive.app
make app

# Or universal app + DMG -> dist/iDrive-1.0.2.dmg
make release

# Try it
open dist/iDrive.app
```

| Command | What it does |
| --- | --- |
| `make engine` | Download pinned rclone v1.76.1 for the host arch into `Vendor/rclone` and verify SHA-256 |
| `make universal` | Download both arm64 + amd64 and `lipo` them into a universal rclone |
| `make app` | Build `dist/iDrive.app` for the host |
| `make app-universal` | Build a universal `dist/iDrive.app` |
| `make dmg` | Package `dist/iDrive-1.0.2.dmg` from the app |
| `make release` | Universal app + DMG in one go |
| `make test` | Run the 32 tests (`swift-testing`) |
| `make clean` | Remove `.build/`, `dist/`, generated icon |

Useful environment variables for `scripts/build-app.sh`:

| Variable | Default | Purpose |
| --- | --- | --- |
| `VERSION` | `1.0.2` | `CFBundleShortVersionString` |
| `BUILD_NUMBER` | `3` | `CFBundleVersion` |
| `APP_PATH` | `dist/iDrive.app` | Output bundle path |
| `RCLONE_BIN` | `Vendor/rclone` | rclone binary to embed |
| `IDRIVE_RCLONE` | — | Runtime env var: force a specific rclone binary |

## Quick start

1. Click **Add Drive** (sidebar, toolbar or `⌘N`).
2. Pick a **provider** on the left (e.g. Google Drive).
3. Give the drive a **name** (shown in Finder) and optionally a **root folder** — e.g. `Projects` to mount only that sub-folder.
4. **Connect your account**:
   - OneDrive / Dropbox / Box / pCloud / Yandex Disk: click **Sign in with …**, finish in the browser window that opens; iDrive picks up the result and shows *Signed in*.
   - Google Drive: use your own OAuth client as described just below, paste the **Client ID** and **Client secret**, then click **Sign in with Google Drive**.
   - MEGA / Nextcloud / WebDAV / S3 / B2 / SFTP: fill in the fields.
5. Click **Create drive** — the volume mounts immediately at `~/iDriveVolumes/<Drive name>`.

> ### Google Drive: create your own OAuth client (free, one-time)
>
> Google rate-limits sign-ins through rclone's shared OAuth client — your browser may show *“This app has reached its sign-in rate limit”*. iDrive therefore turns on **Use my own OAuth client** for Google Drive by default. How to create one:
>
> 1. Open [Google Cloud Console](https://console.cloud.google.com/apis/credentials) → create or pick a project → **APIs & Services › Library** → enable the **Google Drive API**.
> 2. **Google Auth Platform / OAuth consent screen**: choose **External**, fill in an app name and email; add yourself under **Test users** (or click **Publish app** so tokens don't expire after 7 days).
> 3. **Credentials › Create credentials › OAuth client ID** → Application type **Desktop app** → Create → paste the **Client ID** and **Client secret** into iDrive, then click **Sign in with Google Drive**.
>
> No billing account and no Google verification wait are needed for personal use. Original guide: [rclone.org/drive/#making-your-own-client-id](https://rclone.org/drive/#making-your-own-client-id).

Open Finder (`⌘⇧G`, paste the path) or use **Reveal in Finder** in the app. The drive behaves like any WebDAV volume: drag and drop in Finder, use it from Terminal (`ls`, `cp`, `cat`…), open files from any app.

To make drives appear in the **Finder › Locations** sidebar, click **Enable Finder integration** on the dashboard banner (or **Settings › Mount point › Enable /Volumes mounting**) and enter your administrator password once. iDrive creates `/Volumes/iDrive`, moves mounted drives there and remounts them.

### Tips

- **Per-drive options** live in the add/edit sheet: cache mode, cache size, bandwidth limit, cache dir, read-only, extra flags.
- Click a drive in the sidebar to open its detail page with **Files** (file browser), **Activity** (transfer stats) and **Settings** (edit the drive).
- **Multi-select** with `⌘`-click or `⇧`-click; double-click to open a folder or preview a file; right-click to rename, delete, download, copy path or reveal in Finder. The trash button in the footer deletes the selection.
- **Menu bar**: click the iDrive icon to mount/unmount or open the app. Can be turned off in **Settings › General**.
- **Shortcuts**: `⌘N` add drive, `⌘⇧M` mount/unmount the selected drive, `⌘R` refresh, `⌘⇧F` reveal in Finder.
- **Logs**: the **Logs** page shows the app log and per-drive rclone logs — handy for troubleshooting.
- **Mount root**: **Settings › Mount points**. Choose `~/iDriveVolumes` (default, no privileges), `/Volumes/iDrive` (one admin prompt) or a custom folder.

## How it works

```
┌──────────────────────────── iDrive.app ────────────────────────────┐
│  SwiftUI (iDriveKit)                                               │
│  AppModel ── MountService ── TransferCenter ── RemoteBrowser       │
│                  │              │                                  │
│                  ▼              ▼                                  │
│          rclone serve webdav (127.0.0.1:<random port>/<token>)     │
│                  │                                                 │
│                  ▼                                                 │
│          /sbin/mount_webdav  ──▶  ~/iDriveVolumes/<Drive name>     │
└────────────────────────────────────────────────────────────────────┘
```

1. iDrive starts `rclone serve webdav` per drive, bound to `127.0.0.1` with a random port and token, plus an internal `rc` port for stats and cancellation.
2. It mounts the server with `/sbin/mount_webdav` as a real WebDAV volume — no kext, no root, no Privacy & Security permissions.
3. On unmount, iDrive runs `diskutil unmount`, stops the rclone server and cleans up.
4. All filesystem I/O from Finder and other apps flows through rclone, so any provider rclone supports can be mounted.

More details: [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md).

## Data & privacy

Everything lives in `~/Library/Application Support/iDrive/`:

| File / folder | Contents |
| --- | --- |
| `drives.json` | Drive list (name, provider, root folder, options) — **no passwords** |
| `settings.json` | App settings |
| `rclone.conf` | Provider credentials, mode `0600` (owner-only) |
| `logs/idrive.log`, `logs/drive-<id>.log` | App and rclone logs |
| `cache/<id>/` | VFS cache (safe to delete while unmounted) |
| `~/iDriveVolumes/` | Default mount points |

- iDrive sends **no** data to the author; no analytics, no telemetry.
- Network connections go only to your cloud provider and (for update checks) `api.github.com`.
- OAuth tokens and access keys are stored in `rclone.conf` readable only by your user — protect your macOS account like with any app that stores credentials.
- iDrive is **not sandboxed**: it needs to call `mount_webdav` / `diskutil` and write to user-chosen folders. Releases are ad-hoc signed.

### Uninstall

```bash
# Unmount all drives in the app first, then:
rm -rf /Applications/iDrive.app
rm -rf "$HOME/Library/Application Support/iDrive"
rm -rf "$HOME/iDriveVolumes"
```

## Known limitations

- **Not notarized** — GitHub releases are ad-hoc signed; on first launch use right-click › Open or remove the quarantine attribute. See [Signing & notarizing](#signing--notarizing).
- **OAuth:** Google Drive requires your own OAuth client (Desktop app) because rclone's shared client is rate-limited and being retired during 2026 — the add-drive sheet opens the Client ID/secret fields for Google Drive. OneDrive supports an optional custom client under **Advanced**; Dropbox/Box/pCloud/Yandex Disk use rclone's default clients.
- **Provider-specific features are not exposed** (sharing & permissions, Google Docs online export, versions, trash…). You can still use them through the rclone CLI with the same `rclone.conf`.
- **OneDrive personal** is preset (`drive_type = personal`); OneDrive for Business is not in the preset list yet — add it via `rclone.conf` or open an issue.
- **Performance depends on macOS WebDAV.** Use the *Writes* or *Full* cache mode for large files.
- **Logs** keep the last 300 lines in memory; full files are in `logs/`.
- **Vietnamese translation** lives in `Sources/iDriveKit/Core/Localizer.swift`; PRs for missing strings are welcome.

## Signing & notarizing

With an Apple Developer account:

```bash
codesign --force --deep --options runtime --timestamp \
  --sign "Developer ID Application: Your Name (TEAMID)" dist/iDrive.app
xcrun notarytool submit dist/iDrive-1.0.2.dmg \
  --apple-id "you@example.com" --team-id "TEAMID" --password "app-specific-password" --wait
xcrun stapler staple dist/iDrive-1.0.2.dmg
```

For automated releases, add a signing/notarization step before the DMG step in `.github/workflows/release.yml` (or open an issue so an optional secrets-based job can be added).

## Development

```bash
swift build                 # debug build
swift test                  # 32 swift-testing tests
make app                    # build the .app bundle
scripts/build-app.sh --debug # fast debug bundle
make release                # universal + DMG
```

### Source layout

```
Sources/
  iDrive/main.swift              @main App: WindowGroup, Settings, Commands
  iDriveKit/
    App/AppModel.swift           App state, lifecycle, bootstrap, health loop
    App/AppCommands.swift        Menu commands (⌘N, ⌘⇧M, ⌘R, ⌘⇧F, Check for Updates…)
    App/DriveComposer.swift      Add/edit sheet logic (OAuth, form, validation)
    Core/Format.swift            Byte / speed / date formatting
    Core/Localizer.swift         English → Vietnamese dictionary
    Core/Ports.swift             Free TCP port, random token
    Core/Shell.swift             Process runner, line-based stdout/stderr
    Core/Theme.swift             Colors, icons, StatTile, shared components
    Models/Drive.swift           Drive, MountOptions, CacheMode, MountState
    Models/Provider.swift        12 providers and their auth fields
    Models/AppSettings.swift     Settings, app paths
    Services/AppSupport.swift    Logging, notifications, AppKit menu bar, updates
    Services/DriveStore.swift    drives.json persistence
    Services/RcloneEngine.swift  Binary lookup, config, OAuth, lsjson, streaming copy
    Services/MountService.swift  serve webdav → mount_webdav → verify → unmount
    Services/RemoteBrowser.swift File listing, mkdir, rename, delete
    Services/TransferCenter.swift Upload/download queue, concurrency, cancel
    Views/*.swift                Dashboard, DriveDetail, FileBrowser, Transfers,
                                 AddDriveSheet, Settings, Logs, Sidebar, Root
Tests/iDriveKitTests/            CoreTests.swift, ShellTests.swift
scripts/                         build-app.sh, make-dmg.sh, fetch-rclone.sh, make-icon.swift
Resources/                       Info.plist, icon-1024.png, AppIcon.icns
.github/workflows/               ci.yml, release.yml
docs/                            ARCHITECTURE.md, screenshots/
```

### Tests

`swift test` runs 32 tests covering OAuth token parsing, rclone nanosecond dates, `RemoteEntry` decoding, transfer stats, volume-name sanitising and mount-path collision avoidance, version comparison, bandwidth formatting, settings round-trips (including partial JSON), provider catalog integrity, breadcrumbs, localisation fallback, transfer states and cache modes — mount startup diagnostics (DNS, expired token, Google rate limit) and localisation, Google's own-client requirement, orphan `rclone authorize` cleanup and sign-in cancellation, plus real process tests (`/bin/echo`, `rclone version`, a fake OAuth helper). CI runs on GitHub Actions macOS on every push to `main` and every pull request.

### Releasing

```bash
git tag v1.0.2
git push origin v1.0.2
```

The **Release** workflow (`.github/workflows/release.yml`) will:

1. Run `swift test`.
2. Download rclone v1.76.1 for arm64 and amd64, verify SHA-256, `lipo` into a universal binary.
3. Build a universal `dist/iDrive.app` (app + rclone) and ad-hoc sign it.
4. Create `dist/iDrive-<version>.dmg` with a `.sha256` file.
5. Publish a GitHub Release with the DMG and checksum.

You can also trigger it manually from **Actions › Release › Run workflow** and enter a version.

## Roadmap

- [ ] Presets for OneDrive for Business, Google Shared Drives, more S3-compatible services (R2, Wasabi, MinIO)
- [ ] In-app auto-update (Sparkle) for Developer ID–signed builds
- [ ] Selective two-way sync and per-drive exclusion rules
- [ ] Per-drive status icons in the menu bar
- [ ] Japanese / Chinese / Spanish translations

## Contributing

Issues and pull requests are welcome! When adding a provider, update `ProviderCatalog` in `Sources/iDriveKit/Models/Provider.swift` and add Vietnamese strings in `Localizer.swift`. Before sending a PR, run `swift test` and `make app` to make sure everything still builds cleanly.

If iDrive is useful to you, a ⭐ on the repo is much appreciated.

## License

[MIT](LICENSE) © 2026 truongnpx.

iDrive bundles [rclone](https://rclone.org) (MIT) as its sync engine.

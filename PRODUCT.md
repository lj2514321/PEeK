# Product

<!-- impeccable:product-schema 1 -->

## Platform

adaptive

## Users

- **Primary users:** Personal and household self-hosted media library enthusiasts who manage hybrid Jellyfin / Emby servers alongside local disk or LAN/NAS folders.
- **Core jobs:** Quickly discover and resume movies/shows in an immersive desktop cinema environment, and efficiently organize, search, deduplicate, and batch-manage large personal libraries without dropping back to browser web UIs or external file managers.

## Product Purpose

PEeK (Chinese window title / subtitle: 放映台) is a desktop-first personal cinema and media library client connecting local media folders with Jellyfin and Emby servers. Success means fast entry into playback, quiet and reliable `media_kit / libmpv` playback across local files, STRM, Direct Play, Direct Stream, and server Transcode, and responsive everyday library management.

## Positioning

Unlike browser-based Jellyfin/Emby web clients or standalone local video players, PEeK unifies remote Jellyfin/Emby servers and local/LAN folders inside a native Flutter desktop client powered by `libmpv` — combining zero-friction playback fallback, multi-window / floating mini-player with live progress sync, Bangumi/danmaku integration, library deduplication, analytics, and deep Windows media controls in one local-first app.

## Operating Context

- **Primary environment:** Windows 10 2004+ (x64) desktop displays, operated with mouse, scroll wheel, full keyboard shortcuts (`Ctrl+1`–`Ctrl+6`, `Ctrl+B`, `Ctrl+K`, playback transport keys), and hardware media keys via Windows SMTC and independent app audio-session volume control.
- **Future trajectory:** Windows-first today, with `adaptive` cross-platform expansion (including Android support already scaffolded in the repository) planned as secondary targets.
- **Content sources & rituals:** LAN or reverse-proxy Jellyfin/Emby servers (including multi-account switching and session-expiry recovery) mixed with local/NAS video, audio, and `.strm` directories, watched in dark-room or desktop viewing sessions.

## Capabilities and Constraints

- **Confirmed capabilities:** Server discovery & multi-account auth, home feed (daily recommendations, continue watching, per-library recently added, fresh episodes), unified remote/local media library browsing (pagination, folder hierarchy, filtering, sorting, grid density, bulk actions), global search, actor filmographies, detail pages, `libmpv` playback (audio/subtitle/chapter/speed/quality switching, episode queues, skip-intro, floating mini-player, multi-window playback), Bangumi & danmaku integration, media deduplication, offline downloads, playback analytics, and on-demand diagnostics.
- **Platform & distribution constraints:** Windows 10 2004 (`10.0.19041.0`) minimum for x64 MSIX / App Installer builds; currently in `0.1.x` preview (code signing, HDR, weak-network, and broader codec hardware verification remain ongoing before public 1.0 release).
- **Hard product constraints (confirmed):**
  - Local media library management is strictly non-destructive: removing a local library deletes only PEeK's directory record, never underlying disk files; any bulk delete requires explicit user confirmation.
  - Privacy and local-first architecture: credentials are stored locally in encrypted storage, media/image caches live locally, diagnostic logs rotate and strip sensitive data, and no cloud account is required.
  - Desktop interaction & responsiveness bar: full keyboard shortcut coverage, native Windows SMTC / media key integration, and 60 FPS responsive UI under heavy media browsing and transitions.
- **Open / undecided product facts:** Formal public 1.0 release scope (code-signing certificate pipeline, exact Android feature parity timeline, and multi-language localization beyond Simplified Chinese primary UI) remain open.

## Brand Commitments

- **Official name:** `PEeK` (Chinese display/window title: `放映台`).
- **Primary language:** Simplified Chinese (`zh-CN`), with English media metadata and optional English UI support (`msix_config` lists `zh-cn,en-us`).
- **Existing brand assets:** Application icon at `assets/branding/peek_app_icon.png` and Windows icon at `windows/runner/resources/app_icon.ico`.
- **Voice:** Direct, quiet, and cinema-focused — controls state exact actions, and errors name the concrete cause and recovery path.

## Evidence on Hand

- **Live repository & implementation:** `README.md`, `pubspec.yaml`, `lib/src/features/` (home, library, details, player, search, people, favorites, downloads, dedupe, analytics, danmaku, bangumi, servers, settings, local_library), `docs/ROADMAP.md`, `docs/WINDOWS_RELEASE.md`, and 458 automated tests under `test/`.
- **Existing design-system documentation (incumbent, outside PRODUCT.md scope):** `design-system/default/MASTER.md` and `design-system/default/pages/*.md`.
- **Absences not to fabricate:** No published third-party testimonials, external press quotes, user-count claims, or commercial pricing/licensing tiers exist; future work must not invent them.

## Product Principles

1. **Local-First & Non-Destructive Trust:** User media files, credentials, and playback state stay under local user control; destructive actions always require explicit confirmation and never silently touch local disks.
2. **Unified Hybrid Library:** Local/NAS folders and remote Jellyfin/Emby servers feel like one coherent cinema library rather than disconnected tabs or external tools.
3. **Quiet Cinema, Instant Control:** Stay calm and unobtrusive during playback while keeping desktop keyboard shortcuts, Windows media controls, and deep playback tuning immediately reachable.
4. **60 FPS Desktop Responsiveness:** Input handling, scrolling, and navigation transitions never block user clicks or sacrifice desktop fluidity for heavy effects.
5. **Graceful Degradation & Honest Diagnostics:** Prefer Direct Play / local playback with transparent fallback to Direct Stream or Transcode, and surface clear, privacy-safe diagnostics and recovery steps when networks or servers fail.

# Changelog

## Unreleased

## 1.2.13 — 2026-12-28

- Fix expired or missing Claude quotas when newer Claude Desktop stops updating `plan-usage-history.json` by adding a zero-dependency Swift Zstandard / Chromium Simple Cache v5 reader to decode cached official `/api/organizations/.../usage` responses (zstd/br/gzip/identity) with exact reset times, alongside existing CLI and history sources. (#57)

## 1.2.12 — 2026-12-14

- Streamline the macOS menu bar popover top area by removing the standalone `AI Usage` header row and placing refresh status beside the drag-to-reorder hint. (#54)
- Add bilingual repository readmes, macOS menu bar examples, and setup guides for Kimi Code, Claude Code, and viewing local usage without entering an API key. (#51)

## 1.2.11 — 2026-12-01

- Reduce redundant background work with cached/coalesced Codex quota reads, event-backed log and MiniMax cache indexes, change-only publication and menu-bar image reuse. Remove Claude's two-second polling and refresh-on-menu-open; retain Windows controls and coalesce provider-specific file events with bounded refresh cadence. (#48)

## 1.2.10 — 2026-11-27

- Fix automated release PR contract validation across macOS runners with differing XcodeGen versions by allowing and normalizing known XcodeGen metadata (`LastUpgradeCheck`, `LastUpgradeVersion`, and default `buildArchitectures = "Automatic"`) in `project.pbxproj` and `AIUsage.xcscheme` while still rejecting any tampering, and verify tagged checkouts before regenerating the project in `release.yml`. (#45)
- Refine the Windows floating dock with Win32 `SetWindowRgn` capsule/card contours, a native triangular caret aligned to the active ring, 2.6 DIP rings with monochrome `BitmapIcon` foregrounds, `Storyboard` transitions with reentry protection, a single consolidated system tray icon, and responsive `SetWindowPos` full-dock dragging. (#38)
- Publish the Windows x64 portable preview ZIP and SHA-256 alongside the macOS DMG, building both platforms from the same release tag and requiring both to pass before publication. Backfill the verified v1.2.8 Windows assets. (#33)
- Add cross-platform anonymous shared usage fixtures (`Tests/Fixtures/shared/`) and parity test harnesses for macOS (Swift) and Windows (.NET Core) covering Codex, Claude Code, and Kimi Code; align the macOS 7-day history cutoff (`today-6 ~ today`) and Windows Claude `Cached` token accounting (`cache_read + cache_creation`) so all 15 shared fixtures pass with zero platform exemptions. (#39)

## 1.2.9 — 2026-11-23

- Upgrade the Windows floating window to a frosted-glass capsule dock and hover detail popover with empty-space dragging, aligned active indicator, pin toggle, light/dark glass palettes, and refresh/main-panel/hide menu actions. (#35)

## 1.2.8 — 2026-11-16

- Add Grok personal subscription weekly quota display from the active Grok Bot account’s local cache, with accurate weekly rings, account isolation, expiry handling, and no API key or browser-cookie access. (#30)

- Add Google Antigravity usage monitoring with local transcript token aggregation, 7-day history, and multi-group model quota windows (Gemini 5-hour/weekly, Gemini 4 Argon weekly, and Claude/GPT 5-hour/weekly) from the local Antigravity language server. (#26)

## 1.2.7 — 2026-11-16

- Add a separate Windows 11 x64 preview using C# / WinUI 3, model-ring tray icons, a persistent floating window, isolated provider tests, and native Windows CI artifacts. Codex, Claude Code and Kimi are adapted; MiniMax and WSL are explicitly unsupported in this preview.

## 1.2.6 — 2026-11-14

- Enforce Issue preparation before implementation, unify branch conventions, reject duplicate change numbers, and release through reviewed version PRs compatible with protected main.

## 1.2.5 — 2026-11-14

- Simplify the README with technology badges, concise setup instructions, a detailed usage guide, and a theme-aware GitHub star history chart.

## 1.2.4 — 2026-11-14

- 常规维护更新。

## 1.2.3 — 2026-11-12

- Share ISO date parsing across Codex, Claude and Kimi without cross-provider utility dependencies, preserving offsets, fractional seconds and failure fallbacks. (#8)

- Share Claude quota reset inference while preserving each window’s zero and negative-boundary policy and expiry protection. (#7)

- Share incremental line I/O across providers while preserving scan and aggregation policies, bounded file snapshots, partial-line retries and rewrite recovery. (#6)

- Decode complete MiniMax cache response bodies directly as JSON and isolate the legacy embedded-JSON fallback. (#5)

- Centralize Kimi verification state and reject stale responses after key changes, removal or a newer verification request. (#4)

- Refresh only Claude on its file changes, share result merging, queue overlapping requests and reject results invalidated by selection changes or stopping. (#3)

- Remove the unused MiniMax API-key and region authorization UI while retaining Desktop quota collection and Kimi authorization. (#9)

- Fix MiniMax Desktop quota refresh by decoding Brotli cache responses and percentage strings, showing unlimited weekly quotas explicitly, and retaining marked stale samples during incomplete writes.

- Read current Codex quotas through the installed CLI’s official read-only app-server interface, retain local-log fallback with a bounded timeout, refresh when opening the panel, and explain expired windows instead of reporting missing data.

## 1.2.2 — 2026-11-12

- Automatically prepare a patch version and build number on main updates, synchronize release records, push the version commit and tag atomically, and call the existing Release workflow without extra credentials.
- Make GPU-dependent preview export opt-in so Intel hosted runners can complete all quota logic and menu-ring image tests without a Metal assertion crash.
- Add automated universal DMG releases for version tags and manual rebuilds, preserving version/test gates and uploading DMG plus SHA-256 to Actions and GitHub Releases.
- Import the complete `standard-dev-flow` skill from `ai_novel_agent`, including Issue/design templates and agent metadata, while retaining the current project's development workflow.
- Adopt native macOS 26 Liquid Glass with persistent background transparency, accessible material fallback, and model-logo rings for 5-hour quota usage in the menu bar and detail cards.
- Adopt MacEverything's About/changelog update workflow, numbered change records, shared Make targets, and dual-architecture PR checks; pin the test language without changing user preferences.
- Stop displaying expired Claude quota samples as current values after refresh, and explain how to collect a new sample.
- Select Claude quota sources per window so newer snapshots with missing fields do not hide available limits.
- Keep local Claude token totals visible when quota snapshots are unavailable.

Detailed change records and validation: [change index](docs/changelog/README.md).

## 1.2.1 — 2026-09-26

- Re-register the launch-at-login item when AI Usage runs from a new location, so macOS no longer keeps starting an outdated copy (such as an Xcode build) at login.
- Keep Debug builds from taking over the installed app's launch-at-login item.

## 1.2.0 — 2026-08-27

- Add MiniMax API Key authorization for Mainland China and Global regions, with credentials stored in macOS Keychain and verified only through official model-list endpoints.
- Make MiniMax Desktop quota-cache parsing tolerate JSON whitespace and reordered top-level fields.
- Fix missing Claude Code token history in large transcripts by scanning backward to the seven-day boundary and parsing new records incrementally.
- Remove expired Claude history from in-memory caches while keeping the last valid quota sample displayed normally until Claude records a newer call.
- Prevent outdated MiniMax authorization responses from overwriting the result after the selected region or API Key changes.
- Add release-version validation for tags, project metadata, the About view, built apps, and GitHub tag builds.

## 1.1.0 — 2026-07-27

- Add Kimi Code local token usage, menu bar display, provider selection, and seven-day history.
- Parse current `usage.record` events incrementally and support legacy `StatusUpdate` events with message-level deduplication.
- Show Kimi Desktop subscription usage and reset time from its local application log.
- Add the Kimi Code icon and document its local-only, credential-free data collection.
- Allow usage cards to be reordered by dragging and remember the preferred provider priority after relaunch.
- Add MiniMax Desktop subscription usage as the sole MiniMax data source, showing official 5-hour and weekly usage percentages and reset times from its local HTTP cache without reading credentials, API logs, or conversation content.
- Limit menu bar usage display to the first three selected providers in the saved detail-card priority order; additional providers remain available in the detail view.
- Enlarge the Settings window and fit all General and Integration content without requiring scrolling.
- Infer Claude Code seven-day reset time from Claude Desktop usage transitions when the official status-line reset timestamp is unavailable.
- Show calendar dates instead of weekday names for reset times more than 24 hours away.
- Treat Kimi Desktop's subscription expiry as a date-only refresh value instead of displaying a misleading timezone-derived clock time.
- Add official Kimi Code 5-hour and weekly quota windows through the Kimi usage API, with API keys stored in macOS Keychain.

## 1.0.1 — 2026-07-23

- Fix Claude Code usage being missing or visually indistinguishable in history.
- Give Codex and Claude Code independent charts and vertical scales.
- Improve the history window size, equal-height provider layout, and seven-day bar proportions.
- Add provider icons, daily values, seven-day totals, and provider-specific empty states.
- Bring an existing or minimized history window to the foreground when History is clicked again.
- Add regression coverage for Claude Code daily history aggregation.

## 1.0.0 — 2026-07-22

- Add Codex and Claude Code usage monitoring.
- Add Claude Desktop plan-usage support.
- Add multi-provider menu bar display.
- Add Simplified Chinese and English interfaces.
- Add light, dark, and system appearance modes.
- Add configurable refresh interval and provider selection.
- Add local Claude Code status line integration.
- Add usage history, launch-at-login support, and macOS AppIcon assets.

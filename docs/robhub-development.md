# RobHub — development kickoff
Repository approved: **Novakanator/RobHub**, public fork of edde746/plezy.
Status: This is the initial development branch, not an installable app. Changes are not compiled or approved for release.
Upstream snapshot: `b3d4e66da12e340c8653c777f85aef5bb777ad97`, version 2.26.0+160, main.
Original source: https://github.com/edde746/plezy/tree/b3d4e66da12e340c8653c777f85aef5bb777ad97

## Findings
| Area | Source and decision |
| --- | --- |
| License | GPL-3.0, LICENSE and TRADEMARKS.md. Retain license, attribution, change notices and corresponding source for distributed versions; replace upstream name/logo, store IDs, URL schemes and operator-specific endpoints. Verify native library notices and corresponding sources before distributing. |
| Framework | Flutter >=3.47.0, Dart >=3.12.0 <4.0.0, Provider, Drift and shared_preferences. Release workflow specifies Flutter 3.47.1. Keep cross-platform structure. |
| Authentication | lib/services/plex_auth_service.dart and lib/screens/auth/plex_pin_auth_flow.dart. Plex PIN/QR, resource discovery, account tokens, profile selection and server connections must remain. Preserve credential vault and redacted logs. |
| Connection | lib/connection/connection_registry.dart, lib/services/multi_server_manager.dart, lib/profiles/active_profile_binder.dart. Use authorized Plex resources only; enforce at registry, runtime manager, deep links, search, caches, and profile binds. |
| Browsing | lib/providers/discover_provider.dart, lib/screens/discover_screen.dart and lib/navigation/navigation_tabs.dart. Internal Discover means home and server hubs; retain personal media home, reject non-library items and external catalogs. External Explore is distinct. |
| Catalog | lib/providers/explore_provider.dart, lib/screens/catalog_search_screen.dart, lib/services/plex_discover_client.dart. Disable external catalog fetching, watchlists and requests at startup, service and UI boundaries; do not rely on hiding Explore. |
| Playback | lib/screens/video_player_screen.dart; lib/services/playback_coordinator.dart, plex_client.dart, playback_progress_tracker.dart. ExoPlayer on Android by default, mpv fallback/native across platforms. Preserve versions, codecs, resume, track choice, transcode and server-side entitlement requirements. |
| Remote | lib/focus, lib/services/device_performance.dart, TV detection and platform-specific back handling. Reuse TV focus management and test physical ONN remotes. |
| Network privacy | lib/main.dart initializes optional Sentry, trackers and Discord; pubspec includes sentry_flutter, dart_discord_presence, openwatchparty and purchases. TRADEMARKS.md names bugs.plezy.app and ice.plezy.app. Remove external services and dependencies only after tracing consumers. Review first-party Plex account/cloud calls that are necessary for authentication, relay or permissions. |
| Updates | lib/services/update_service.dart points at upstream repo and CDN appcast. Do not enable the upstream updater. Use releases from our repo only, after signing and verifying installer behavior. |
| Android | android/app/build.gradle.kts uses min SDK 25, Java 17 source compatibility, NDK 29.0.14206865, CMake 4.1.2, build tools 36.1.0; upstream CI uses Java 21. Existing CI builds arm64-v8a, armeabi-v7a and x86_64 split APKs. Preserve native checksum validation. |

Verified upstream file links: [README](https://github.com/edde746/plezy/blob/main/README.md), [license](https://github.com/edde746/plezy/blob/main/LICENSE), [trademarks](https://github.com/edde746/plezy/blob/main/TRADEMARKS.md), [dependencies](https://github.com/edde746/plezy/blob/main/pubspec.yaml), [build workflow](https://github.com/edde746/plezy/blob/main/.github/workflows/build.yml).

## Patch 0001
Enable with `--dart-define=PLEX_ALT_SERVER_ONLY=true`. The feature is opt-in to retain upstream test compatibility until the fork's build policy is enforced. It rejects non-Plex connection writes and ignores existing non-Plex records, hides Jellyfin/Emby connection cards and sign-in choices, hides Explore and its startup destination, and blocks the upstream updater including its forced-check path. It does not delete stored accounts.

This is only the first boundary: it does not yet disable all external providers, all server hubs, all alternate connection entry paths, or all outbound calls. The registry guard does not by itself prove every manager or deep-link path is isolated. No release should be built until the release checklist passes. The code does not bypass official Plex authentication, remote access restrictions or server permissions.

## Implementation milestones
1. Create approved public fork. Retain upstream remote and exact commit. Disable inherited release workflows until reviewed. Use a fresh package ID, URL scheme, display name, new icon, and signing key; no SportsHub changes.
2. Apply first patch on a development branch. Run Flutter analyze, existing tests in upstream-compatible mode, then server-only regression tests. Extend tests into backend authorization, imports, profile switching, search and deep links. Build namespace and dependency decisions must work across platforms.
3. Remove external catalog services, third-party trackers, donation/supporter purchase UI, Discord, watch party relay, unnecessary external logs, Sentry, upstream account registrations, proxy endpoints and analytics. Keep server-supplied extras, collections, playlists, music, DVR and Live TV where authorized. Disable online subtitle search and external extras by default. Server-only search and home hubs must filter by authorized server/library identity, not just labels. Restrict redirect and artwork URL handling to trusted sources.
4. Implement original TV visuals: dark slate background, cool blue-green accent, compact vertical navigation rail, selected-library visibility, large artwork and readable type. Preserve familiar concepts of Home, Continue Watching, Recently Added, libraries, search, profiles and settings. Use distinct iconography, spacing, layout details and interaction styling rather than reproducing the proprietary Plex UI. Build a movie/show details layout with backdrop, metadata, resume/play, episodes and accessible focus.
5. TV usability: D-pad left/right/up/down, center select, Back restores previous focus and scroll, long lists virtualized, lightweight 1080p UI assets, poster cache limits. Compare memory, input lag, startup and first-frame time against unmodified Plezy. Use actual ONN 4K Streaming Box and ONN 4K Pro; check ABI via adb, not assumptions.
6. Playback: direct play first, transcode fallback based on capabilities and server permissions, subtitle and sound track switching, progress/seek, Dolby Vision/HDR/AV1 only when actual device supports it, Ethernet/Wi-Fi, local/remote access and profile isolation. Use authorized fixture media and local test library. Test interruptions, repeated play/back, audio sync, resume, next episode, server disconnect and remote reconnect.
7. Build and publish only after rebranding, privacy and licensing checks. Use dedicated durable release keystore with securely stored backup and CI secrets, never commit key files or tokens. Protect trusted main; no release signing on untrusted PRs. Enforce release signing (no debug fallback), monotonic Android versionCode, package ID and certificate validation, SHA-256 assets, provenance and corresponding source link. Split ARM APKs for both ONN devices; x86_64 emulator for tests. Preserve stable signed-key identity and use rollback-compatible versioning.
8. Settings > Update: fetch only a published release from Novakanator/RobHub, check versionCode, ABI, checksum, expected package and pinned signing certificate, then use Android package installer with required user confirmation. Do not silently install, use arbitrary URLs, bypass unknown-app permissions, or send credentials. First test APK delivered privately for user verification; public release after explicit approval.

## Applying and checking
The initial changes are on dev/server-only. Clone the fork and check out the branch:
```sh
git checkout dev/server-only
flutter pub get --enforce-lockfile --no-example
flutter analyze
flutter test
flutter test --dart-define=PLEX_ALT_SERVER_ONLY=true test/plex_alt/server_only_navigation_test.dart
```
Do not distribute the development build. Flutter/Android SDK were not available in the audit workspace; the patch was checked with git apply, reverse apply and exact Git blob SHA matching for all five changed upstream source files, but not compiled or run. The included test is a planned Dart regression, not a verified runtime result.

## Release acceptance gates
- All content shown on Home, Search, libraries, watch history and details is traceable to authorized personal server libraries.
- No unexpected egress (including Plex Discover catalogs, upstream crash reporting, telemetry, trackers, proxy or updater); documented permitted endpoints are necessary Plex auth/resource/relay, authorized server streaming/artwork, and our own release checks.
- Credentials never appear in logs, crash reports, releases, URLs shared to external services, or source.
- Parental/profile permissions maintained; no stale cross-profile media or cached artwork exposure.
- D-pad and back navigation tested on both physical ONN devices.
- Signed APK installs alongside Plex/SportsHub, then updates over its own previous build without data loss.
- Source and license notices available with matching released build.

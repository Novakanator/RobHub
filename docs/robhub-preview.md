# RobHub Android TV preview — implementation status

RobHub is an independent GPL-3.0 fork of Plezy, with user-approved Plex-only behavior. Do not publish this branch as a stable release.

## Changes
- Server-only flavor enabled by default. Blocks non-Plex connection creation and restoration, external Plex Discover catalog requests, tracker profile hydration and playback scrobbling, Seerr requests, Discord presence, log uploads and public watch-party creation. Sentry startup is disabled, plus Android automatic initialization metadata; donation/purchase UI disabled. Known external service origins blocked by common Dart HTTP transports. Keep Plex auth, local/remote connections, authorized media playback, progress sync, system-shelf and local diagnostic logs.
- Home recommendations use per-library server hubs only; Continue Watching, search and hub items must match server library section IDs and numeric PMS rating keys. Search explicitly declines external media. External artwork URL/token forwarding is restricted to the configured server origin. This may omit individually shared items without a section ID, or artwork hosted on external URLs.
- UI: black default background, charcoal surfaces and golden-yellow (#FFB800) selection, progress and controls, improved expanded/collapsed rail, accent focus, compact squared buttons, RobHub brand and TV launcher banner. Retains existing functional movie/details/player structure and remote navigation. This is an initial distinct style, not a pixel-copy of Plex.
- Android package com.novakanator.robhub, provider authorities and Android deep-link scheme changed. Separate launcher artwork. Cross-platform code remains but non-Android launcher/bundle identifiers and native deep links are not yet rebranded/tested.
- Upstream updates stay disabled. Signed Android releases use the [RobHub update workflow](robhub-updates.md). A preview can check manually but uses a temporary signing key.

## Plex free Live TV
The only online TV source in RobHub is the [Plex free Live TV guide](https://watch.plex.tv/live-tv). The online tab has a full guide, four channel shortcuts and four category links. It does not probe server DVRs or accept tuner deep links. Regular library recordings remain personal media.

Pressing Select hands a fixed public URL to Plex (or a browser). No tokens are passed. Plex controls regional availability, profile access, ads and playback. It uses its own session, so external launching is unavailable inside a restricted Plex Home profile. A TV without a URL handler offers the installed Plex launcher and a QR link instead. This is an external handoff, not a native FAST player or guide feed. Test on ONN with and without the Plex app. Verify that Back returns to the expected screen, and confirm the actual Plex app link behavior for this device.

## Validation
The initial preview is intentionally limited: disabled integrations remain present as dormant code/dependencies for shared types and upstream maintenance. No complete network-egress capture or physical TV test has been run yet. Native dependencies and direct native/redirect paths require review. A successful build is not proof of zero telemetry. Do not remove GPL notices, source, or required Plex authentication and server-side access requirements.

## Tests and build
Run:
```sh
flutter pub get --enforce-lockfile --no-example
flutter analyze --no-fatal-infos --no-fatal-warnings
flutter test --dart-define=PLEX_ALT_SERVER_ONLY=true test/plex_alt test/theme/mono_theme_test.dart test/providers/multi_server_provider_test.dart
ROBHUB_PREVIEW=true flutter build apk --release --split-per-abi --build-name=0.1.0 --build-number=1 --dart-define=PLEX_ALT_SERVER_ONLY=true --dart-define=ENABLE_SENTRY=false --dart-define=ENABLE_DONATIONS=false --dart-define=ENABLE_UPDATE_CHECK=false
```
Preview CI uses an ephemeral debug signing key. A later preview may require uninstalling the previous preview, which clears app data. Production updates will require a persistent RobHub-specific key. Upstream parity tests may be run with `--dart-define=PLEX_ALT_SERVER_ONLY=false` (some Android native identities deliberately differ). Test both ONN devices with authorized Plex media before public release. Verify startup, home, libraries, search, direct play, fallback transcode, audio/subtitle selection, progress sync, profiles, remote playback and network destinations. 

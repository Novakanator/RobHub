# RobHub Android updates

RobHub checks for a signed release after 12 seconds of idle time on Home, once per app launch. A video, profile picker, inactive app, another page or an offline device postpones the check. The automatic check can be turned off in Settings. A matching newer release shows **Update available** with **Download & Install** and **Later**. Later dismisses the offer for that launch. Only an explicit selection downloads the APK.

**Settings → Update → Check for Update** runs a manual check. If Android requests permission, choose **Open settings**, allow RobHub to install apps, return and select **Install**. Android confirms installation. **Settings → Update → Install downloaded update** retries a cached download, even offline, until Android evicts it. Verification runs on every attempt.

## First signed install

1. On a trusted Windows computer, install a JDK (Java 21 recommended) with keytool and GitHub CLI. Sign into github.com with `gh auth login` as the RobHub repository owner. Download or check out the RobHub development branch and review [the setup helper](../scripts/Setup-RobHubSigning.ps1).
2. In PowerShell at the checkout root, run `& .\scripts\Setup-RobHubSigning.ps1`. It creates the RobHub signing key once. The local backup is in `%LOCALAPPDATA%\RobHubSigning`, restricted to the current user. Back up both the PKCS12 file and the password securely in encrypted offline storage. Do not commit either file or paste them into chat. The helper stores the key and password in RobHub Actions secrets only. If upload was interrupted, inspect the output and use `-Resume` on the same machine. Existing secrets are never intentionally replaced.
3. Publish the first signed release using the tag process below. Install its **RobHub.apk** manually. A preview was signed with a temporary key. Uninstalling a preview clears its local settings and downloads, so plan for a fresh sign-in. Preview builds provide manual checks but cannot upgrade into a differently signed release.
4. Install later releases through the popup. Avoid switching back to a temporary preview build.

## Release process

Use a reviewed commit that contains the release workflow. Restrict tag creation and changes to Actions workflows to trusted maintainers. After a successful preview, push a new lightweight tag of the form `robhub-vX.Y.Z`, with each part between 0 and 99. For example, to publish version 0.2.0 from a checked-out, reviewed commit:

```sh
git tag robhub-v0.2.0
git push origin refs/tags/robhub-v0.2.0
```

Only a release tag triggers publication. Branch commits continue to build disposable previews. The [release workflow](../.github/workflows/robhub-release.yml) builds a universal APK, signs it on a separate runner using ROBHUB_KEYSTORE_BASE64 and ROBHUB_KEYSTORE_PASSWORD (PKCS12 alias robhub), checks the previous release, and publishes RobHub.apk and update.json to Novakanator/RobHub. Do not mark unrelated releases as latest.

The updater requests the latest update.json over HTTPS. A specific release tag fixes the APK path. No Plex server credentials, viewing history, or device identifiers are added. The update host receives ordinary network request information including the client IP. The installer verifies SHA-256, package, increasing Android version code, version name and the actual APK signing certificate against this installation. It never opens the Plex client updater or a SportsHub feed.

## Device acceptance

Install two successively tagged builds on a test ONN box. Check Later, manual retry, unknown-source permission, installer cancellation, focus and Back, playback interruption protection, stale or invalid APK rejection, and preservation of local settings after successful installation. An APK build or a mocked dialog test alone cannot validate the system installer.

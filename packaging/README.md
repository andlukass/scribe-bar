# Packaging and releases

[App overview](../README.md) · [Development and tests](../mac/README.md)

Run packaging commands from the repository root. The universal app includes Whisper Small, whisper.cpp, Python, yt-dlp, Node.js, FFmpeg and ffprobe.

## Universal disk image

Build the universal package on an Apple Silicon Mac with macOS 14 or later, Xcode Command Line Tools and Rosetta for the Intel Python interpreter. Run `./packaging/prepare-universal.sh`, then use the absolute runtime path printed at the end.

```bash
./packaging/package-universal.sh "/absolute/path/to/runtime" "$PWD/Scribe-Bar-Universal.dmg"
```

Use a fresh destination. The packaging script creates and verifies the disk image. Both architectures share one Whisper Small model. Apple Silicon uses Metal. Intel uses the CPU and may take several minutes on older Macs.

The app is ad hoc signed and has not been notarized by Apple. To verify a downloaded DMG, save it and `SHA256SUMS` from the same release in one folder. Run this command in that folder.

```bash
grep " Scribe-Bar-Universal.dmg$" SHA256SUMS | shasum -a 256 -c -
```

## Automatic updates

[Sparkle](https://sparkle-project.org/) checks for updates at launch and every hour while the app runs. You can also choose **Check for Updates…** in the menu. If you use a version older than 2.0.0, install the universal DMG manually once.

Both architectures use the same signed [appcast.xml](https://github.com/andlukass/scribe-bar/releases/latest/download/appcast.xml) on GitHub Releases. Sparkle downloads a signed incremental update when available. It falls back to the full DMG if the installed version has no matching patch or the patch cannot be applied. It schedules installation on quit. Scribe Bar also requests an automatic relaunch when the app is inactive, the input is empty, and there is no running job or open transcript. Use **Back** and clear the input to allow a pending restart. macOS may still require permission to replace the application. Run it from a writable location outside the disk image.

## Publish a new version

Install the Google Cloud CLI and run `gcloud auth login` with an authorized account. Configure this checkout once with `git config --local scribebar.signingProject PROJECT_ID`. The release script reads version 1 of `scribe-bar-sparkle-private-key` from Secret Manager and verifies it against `packaging/sparkle.pub` before signing. Grant release operators Secret Manager Secret Accessor on this secret only. Keep the original Keychain entry as a backup. Never commit the private key. Changing the signing key requires planning a Sparkle key transition.

1. Increase `VERSION` using three numeric components, for example `2.0.4`. Commit and push the release commit to `main`.
2. Run `./packaging/prepare-universal.sh` if you need a new runtime. Otherwise reuse the existing runtime when its dependencies have not changed.
3. On a clean checkout of the published commit, run the following command using the runtime's absolute path.

```bash
./packaging/release.sh /absolute/path/to/runtime --publish
```

Omit `--publish` to prepare a local release only. The script runs tests, builds one universal app, signs the DMG, incremental updates and XML feed, and generates checksums. Publishing uses the authenticated GitHub CLI. Always include the signed feed and universal DMG in the latest stable release. A release uploaded manually without them will break update checks.

The Sparkle signatures are separate from Apple Developer ID signing and notarization. Each release includes a full DMG for new installs and signed Sparkle deltas for up to five previous stable universal releases, starting with 2.0.2. The release script uses the authenticated GitHub CLI even for local preparation. It reuses disk images under `dist/` when their SHA-256 matches GitHub, downloading any missing images. It applies each patch to the corresponding old app and checks the resulting signature and contents against the new app before signing the feed. Patches at least as large as the DMG are omitted. Include every referenced `.delta` file when publishing manually.

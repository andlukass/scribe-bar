# Scribe Bar

Get a transcript from a YouTube link, a TikTok link, or a local video directly in the macOS menu bar. Scribe Bar checks for captions first. When no suitable track is available, it runs Whisper Small on your Mac. No API key is required.

[Download the universal DMG](https://github.com/andlukass/scribe-bar/releases/latest/download/Scribe-Bar-Universal.dmg) · [Release notes and checksums](https://github.com/andlukass/scribe-bar/releases/latest) · [Build on Apple Silicon](#build-on-apple-silicon)

## Install

Use the same download for both types of Mac. Open the DMG, drag Scribe Bar into Applications, eject the disk image, then launch the app.

| Mac | Requirements |
| --- | --- |
| Apple Silicon | macOS 14 Sonoma or later |
| Intel | macOS 12 Monterey or later, AVX2, FMA, F16C and BMI2 |

The universal app includes the model, whisper.cpp, Python, yt-dlp, Node.js, FFmpeg and ffprobe. It is ad hoc signed and has not been notarized by Apple. macOS may block the first launch. To check the download, save the DMG and `SHA256SUMS` in the same folder and run `grep " Scribe-Bar-Universal.dmg$" SHA256SUMS | shasum -a 256 -c -` there.

## Use the app

1. Click the waveform in the menu bar and paste a video link, drop a file, or click **Choose file**.
2. Select a language and click **Transcribe**. The default is Portuguese.
3. Read the text in the panel, select a passage or click **Copy transcript**. Use **Back** to return to recent videos.

Click a recent video to reopen a saved transcript. Right-click a row to copy the original URL or choose **Remove from Recents**. Removal clears cached media, captions and transcripts for that URL in all languages. Original files are left untouched. The app removes temporary output files after reading the result.

## Build on Apple Silicon

Install Xcode Command Line Tools and [Homebrew](https://brew.sh/), then run the following in Terminal.

```bash
git clone https://github.com/andlukass/scribe-bar.git
cd scribe-bar
brew install cmake ffmpeg yt-dlp deno
./setup.sh
./build-mac.sh
open "Scribe Bar.app"
```

The [setup script](setup.sh) downloads a pinned [whisper.cpp](https://github.com/ggml-org/whisper.cpp) source archive and the [multilingual Small Q8_0 model](https://huggingface.co/ggerganov/whisper.cpp/blob/5359861c739e955e79d9a303bcbc70fb988958b1/ggml-small-q8_0.bin) (264 MB). It checks both SHA-256 digests before use and builds the engine under `.deps/whisper`. The model stays out of Git. Subsequent runs reuse verified downloads.

The local app references that directory. Keep it in place and rerun `./build-mac.sh` after moving the checkout or changing source files. To use an existing installation, set `WHISPER_ROOT` to a directory containing `whisper.cpp/build/bin/whisper-cli` and `models/ggml-small-q8_0.bin`. The CLI also accepts `WHISPER_CPP_BIN` and `WHISPER_MODEL` paths.

## Command line

```bash
./scribe-bar "https://www.youtube.com/watch?v=VIDEO_ID"
./scribe-bar -l pt "https://www.tiktok.com/@creator/video/VIDEO_ID"
./scribe-bar -l en -o ~/Documents/Transcripts "Interview.mov"
```

The CLI prints the text and writes TXT and SRT files next to local inputs or in the current directory for URLs. Use `-o` to choose another folder. Existing files are preserved. Allow about 115 MB of temporary space per hour of audio plus space for any download.

## Captions, downloads and privacy

- The app and CLI share a local cache. They check for a completed transcript, cached subtitles and cached media before contacting the video platform.
- For new URLs, yt-dlp checks the preferred language, English, then the original language or a single available track. Manual captions take priority within each language. Captions can contain errors.
- If captions are unavailable, Scribe Bar requests a single item, preferring low-bitrate MP3, then audio-only, then video with audio. Speech recognition runs locally. The app does not import browser cookies. Login requirements or site restrictions can prevent downloads.
- Local files work offline. The cache stores original URLs including query parameters, media, subtitles and results under `~/.cache/scribe-bar` or `$XDG_CACHE_HOME/scribe-bar`. The limit is 500 MB. Least recently used entries are evicted first. To clear history, remove the cache folder while the app and CLI are idle.

## Tests and universal packaging

Run `python3 -B -m unittest -v` for offline tests of caption selection, URL validation and caching.

Build the universal package on an Apple Silicon Mac with macOS 14 or later, Xcode Command Line Tools and Rosetta for the Intel Python interpreter. Run `./packaging/prepare-universal.sh`, then use the absolute runtime path printed at the end.

```bash
./packaging/package-universal.sh "/absolute/path/to/runtime" "$PWD/Scribe-Bar-Universal.dmg"
```

Use a fresh destination. The packaging script creates and verifies the disk image. Both architectures share one Whisper Small model. Apple Silicon uses Metal. Intel uses the CPU and may take several minutes on older Macs.


## Automatic updates

[Sparkle](https://sparkle-project.org/) checks for updates at launch and every hour while the app runs. You can also choose **Check for Updates…** in the menu. If you use a version older than 2.0.0, install the universal DMG manually once.

Both architectures use the same signed [appcast.xml](https://github.com/andlukass/scribe-bar/releases/latest/download/appcast.xml) on GitHub Releases. Sparkle downloads a signed incremental update when available. It falls back to the full DMG if the installed version has no matching patch or the patch cannot be applied. It schedules installation on quit. Scribe Bar also requests an automatic relaunch when the app is inactive, the input is empty, and there is no running job or open transcript. Use **Back** and clear the input to allow a pending restart. macOS may still require permission to replace the application. Run it from a writable location outside the disk image.

### Publish a new version

Install the Google Cloud CLI and run `gcloud auth login` with an authorized account. Configure this checkout once with `git config --local scribebar.signingProject PROJECT_ID`. The release script reads version 1 of `scribe-bar-sparkle-private-key` from Secret Manager and verifies it against `packaging/sparkle.pub` before signing. Grant release operators Secret Manager Secret Accessor on this secret only. Keep the original Keychain entry as a backup. Never commit the private key. Changing the signing key requires planning a Sparkle key transition.

1. Increase `VERSION` using three numeric components, for example `2.0.1`. Commit and push the release commit to `main`.
2. Run `./packaging/prepare-universal.sh` if you need a new runtime. Otherwise reuse the existing runtime when its dependencies have not changed.
3. On a clean checkout of the published commit, run the following command using the runtime's absolute path.

```bash
./packaging/release.sh /absolute/path/to/runtime --publish
```

Omit `--publish` to prepare a local release only. The script runs tests, builds one universal app, signs the DMG and XML feed, and generates checksums. Publishing uses the authenticated GitHub CLI. Always include the signed feed and universal DMG in the latest stable release. A release uploaded manually without them will break update checks.

The Sparkle signatures are separate from Apple Developer ID signing and notarization. Each release includes a full DMG for new installs and signed Sparkle deltas for up to five previous stable universal releases, starting with 2.0.2. The release script uses the authenticated GitHub CLI even for local preparation. It reuses disk images under `dist/` when their SHA-256 matches GitHub, downloading any missing images. It applies each patch to the corresponding old app and checks the resulting signature and contents against the new app before signing the feed. Patches at least as large as the DMG are omitted. Include every referenced `.delta` file when publishing manually.

## Credits

[Whisper](https://github.com/openai/whisper) ([model license](packaging/Whisper-LICENSE.txt)), [whisper.cpp](https://github.com/ggml-org/whisper.cpp), [yt-dlp](https://github.com/yt-dlp/yt-dlp) and [FFmpeg](https://ffmpeg.org/) power the transcription pipeline. Platform icons come from SVG Logos via Iconify ([YouTube](https://doop.design/icons/iconify/logos/youtube-icon.svg), [TikTok](https://doop.design/icons/iconify/logos/tiktok-icon.svg)). Third-party components retain their respective licenses.

# Scribe Bar for macOS

[App overview](../README.md) · [Packaging and releases](../packaging/README.md)

Run build and test commands from the repository root.

## App structure

- [Panel.swift](Panel.swift) contains the menu bar interface, recent videos and transcript viewer.
- [ScribeBar.swift](ScribeBar.swift) manages transcription jobs and cached results. Apple Silicon uses SwiftUI’s MenuBarExtra. [IntelMenu.swift](IntelMenu.swift) hosts the same panel in an AppKit popover on Monterey.
- [Updates.swift](Updates.swift) coordinates Sparkle checks and waits for the app to be idle before restarting.
- The app runs a [bundled transcription script](engine/scribe-bar) with [media.py](engine/media.py) and [captions.py](engine/captions.py). It reads the transcript from a temporary job directory and removes that directory when the job ends.

## Build on Apple Silicon

Install Xcode Command Line Tools and [Homebrew](https://brew.sh/), then run the following in Terminal.

```bash
git clone https://github.com/andlukass/scribe-bar.git
cd scribe-bar
brew install cmake ffmpeg yt-dlp deno
./mac/scripts/setup.sh
SCRIBE_OUTPUT="Scribe Bar Dev.app" ./mac/scripts/build-mac.sh
open "Scribe Bar Dev.app"
```

The [setup script](scripts/setup.sh) downloads a pinned [whisper.cpp](https://github.com/ggml-org/whisper.cpp) source archive and the [multilingual Small Q8_0 model](https://huggingface.co/ggerganov/whisper.cpp/blob/5359861c739e955e79d9a303bcbc70fb988958b1/ggml-small-q8_0.bin) (264 MB). It checks both SHA-256 digests before use and builds the engine under `.deps/whisper`. The model stays out of Git. Subsequent runs reuse verified downloads.

The local app references that directory. Keep it in place and rerun the build command above after moving the checkout or changing source files. To use an existing installation, set `WHISPER_ROOT` to a directory containing `whisper.cpp/build/bin/whisper-cli` and `models/ggml-small-q8_0.bin`.

## Tests

Run `PYTHONPATH=mac/engine python3 -B -m unittest discover -s mac/tests -v` for offline tests of caption selection, URL validation, caching and update source selection.

## Captions, downloads and privacy

- The app checks for a completed transcript, cached subtitles and cached media before contacting the video platform.
- For new URLs, yt-dlp checks the preferred language, English, then the original language or a single available track. Manual captions take priority within each language. Captions can contain errors.
- If captions are unavailable, Scribe Bar requests a single item, preferring low-bitrate MP3, then audio-only, then video with audio. Speech recognition runs locally. The app does not import browser cookies. Login requirements or site restrictions can prevent downloads.
- Local files work offline. The cache stores original URLs including query parameters, media, subtitles and results under `~/.cache/scribe-bar` or `$XDG_CACHE_HOME/scribe-bar`. The limit is 500 MB. Least recently used entries are evicted first. To clear history, remove the cache folder while the app is closed.

Allow about 115 MB of temporary space per hour of audio plus space for any download.

## Credits

[Whisper](https://github.com/openai/whisper) ([model license](../packaging/Whisper-LICENSE.txt)), [whisper.cpp](https://github.com/ggml-org/whisper.cpp), [yt-dlp](https://github.com/yt-dlp/yt-dlp) and [FFmpeg](https://ffmpeg.org/) power the transcription pipeline. Platform icons come from SVG Logos via Iconify ([YouTube](https://doop.design/icons/iconify/logos/youtube-icon.svg), [TikTok](https://doop.design/icons/iconify/logos/tiktok-icon.svg)). Third-party components retain their respective licenses.

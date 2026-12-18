"""Select preferred captions and turn timed cues into readable plain text."""
import html
import json
from pathlib import Path
import re
import subprocess
import sys
from urllib.parse import parse_qs, urlsplit

YTDLP = ["yt-dlp", "--ignore-config", "--no-cache-dir", "--no-playlist",
         "--playlist-items", "1", "--no-warnings"]


LANGUAGES = {
    "por": "pt", "eng": "en", "spa": "es", "fra": "fr", "fre": "fr",
    "deu": "de", "ger": "de", "ita": "it", "jpn": "ja", "zho": "zh", "chi": "zh",
}


def language_code(tag):
    base = tag.lower().replace("_", "-").split("-")[0]
    return LANGUAGES.get(base, base)


def select_track(info, language="pt"):
    tracks = []
    for field in ("subtitles", "automatic_captions"):
        for code, variants in (info.get(field) or {}).items():
            if code == "live_chat" or not variants:
                continue
            if any("tlang" in parse_qs(urlsplit(v.get("url") or "").query)
                   or "translated" in (v.get("name") or "").lower() for v in variants):
                continue
            tracks.append((field, code))
    original = next((code[:-5] for _, code in tracks if code.endswith("-orig")), None)
    if not original:
        original = next((f["language"] for f in info.get("formats", [])
                         if f.get("language") and (f.get("language_preference") or 0) >= 10),
                        info.get("language"))
    for preferred in (language, "en", original):
        if not preferred:
            continue
        matches = [(field, code) for field, code in tracks
                   if language_code(code) == language_code(preferred)]
        if matches:
            return min(matches, key=lambda t: (t[0] != "subtitles",
                       not t[1].endswith("-orig"), t[1] != preferred, t[1]))
    return tracks[0] if len(tracks) == 1 else None


def plain_text(srt):
    lines = []
    previous = []
    for block in re.split(r"\n\s*\n", srt.strip()):
        cue = block.splitlines()
        if len(cue) < 3 or "-->" not in cue[1]:
            continue
        words = html.unescape(re.sub(r"<[^>]*>", "", " ".join(cue[2:]))).split()
        # Automatic captions often carry the previous line into the next cue.
        overlap = min(len(previous), len(words))
        while overlap and previous[-overlap:] != words[:overlap]:
            overlap -= 1
        if words[overlap:]:
            lines.append(" ".join(words[overlap:]))
        previous = words
    return "\n".join(lines)


def original_captions(url, folder, language="pt"):
    print("Checking captions...", file=sys.stderr)
    try:
        data = subprocess.check_output(YTDLP + ["--simulate", "--write-subs",
            "--write-auto-subs", "-J", "--", url], timeout=60)
        info = json.loads(data)
        track = select_track(info, language)
        if not track:
            return None
        field, code = track
        metadata = folder / "info.json"
        metadata.write_bytes(data)
        subprocess.run(YTDLP + ["--load-info-json", str(metadata), "--skip-download",
            "--write-subs" if field == "subtitles" else "--write-auto-subs",
            "--sub-langs", re.escape(code), "--sub-format", "srt/vtt/best",
            "--convert-subs", "srt", "-P", str(folder), "-o", "%(title).150B.%(ext)s"],
            stdout=subprocess.DEVNULL, check=True, timeout=60)
        for file in folder.glob("*.srt"):
            if plain_text(file.read_text(encoding="utf-8-sig")):
                return file.rename(file.with_name(file.stem.removesuffix("." + code) + ".srt"))
    except (subprocess.SubprocessError, ValueError, OSError) as exc:
        print(f"Caption lookup failed ({type(exc).__name__}).", file=sys.stderr)
    return None


if __name__ == "__main__":
    print(plain_text(Path(sys.argv[1]).read_text(encoding="utf-8-sig")))

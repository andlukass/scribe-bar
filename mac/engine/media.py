"""Fetch one media file and keep a bounded, per-user download cache."""

from captions import original_captions
import fcntl
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
from urllib.parse import urlsplit

LIMIT = 500_000_000
CACHE = Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache") / "scribe-bar"
FORMATS = "worstaudio[ext=mp3]/worstaudio/worst"


UNSUPPORTED = "Unsupported URL. Only YouTube and TikTok are supported for now."


def platform(url):
    try:
        parts = urlsplit(url)
        host = (parts.hostname or "").lower()
        if parts.scheme not in ("http", "https") or parts.username is not None or parts.password is not None:
            return None
        if parts.port not in (None, 80, 443):
            return None
    except ValueError:
        return None
    for domain, label in (("youtube.com", "YouTube"), ("youtu.be", "YouTube"),
                          ("tiktok.com", "TikTok")):
        if host == domain or host.endswith("." + domain):
            return label
    return None


def reuse_or_save(prefix, folder, source=None, url=None, *, transcript=False):
    extension = ".transcript" if transcript else ".media"
    service = platform(url) if url else "Web"
    metadata = (url or "").encode()
    # Serialize eviction and publication, but allow independent downloads.
    CACHE.mkdir(mode=0o700, parents=True, exist_ok=True)
    with (CACHE / ".lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        (CACHE / ".partial").unlink(missing_ok=True)
        for entry in CACHE.glob(prefix + "*" + extension):
            name = entry.stem[len(prefix):]
            if name.startswith("cc-@"):
                continue
            tag = f"@{service}@"
            if not name.startswith(tag):
                entry = entry.rename(CACHE / (prefix + tag + name + extension))
            else:
                name = name[len(tag):]
            destination = folder / name
            if source is None:
                shutil.copyfile(entry, destination)
            if metadata and not entry.with_suffix(".url").exists():
                entry.with_suffix(".url").write_bytes(metadata)
            entry.touch()
            return destination

        if source is None or source.stat().st_size + len(metadata) > LIMIT:
            return source

        entries = [p for p in CACHE.iterdir() if p.suffix in (".media", ".transcript")]
        entries.sort(key=lambda p: p.stat().st_mtime_ns)
        total = sum(p.stat().st_size for p in entries) + source.stat().st_size + len(metadata)
        total += sum(p.stat().st_size for p in CACHE.glob("*.url"))
        for entry in entries:
            if total <= LIMIT:
                break
            total -= entry.stat().st_size
            entry.unlink()
            record = entry.with_suffix(".url")
            if record.exists():
                total -= record.stat().st_size
                record.unlink()

        staging = CACHE / ".partial"
        try:
            shutil.copyfile(source, staging)
            target = CACHE / (prefix + f"@{service}@" + source.name + extension)
            staging.replace(target)
            if metadata:
                target.with_suffix(".url").write_bytes(metadata)
        finally:
            staging.unlink(missing_ok=True)
        return source


def cache_prefix(url, language="pt"):
    return hashlib.sha256((url + "\n" + language).encode()).hexdigest() + "-"


def save_result(url, name, work, language="pt"):
    text = (work / "result.txt").read_text()
    subtitles = (work / "result.srt").read_text()
    if not text.strip() or not subtitles.strip():
        return
    folder = work / "completed"
    folder.mkdir()
    record = folder / name
    record.write_text(json.dumps({"text": text, "srt": subtitles}, ensure_ascii=False))
    if url:
        prefix = cache_prefix(url, language)
    else:
        # History from before URLs were stored still has the original cache key.
        key = os.environ.get("SCRIBE_BAR_HISTORY_KEY", "")
        if len(key) != 64 or any(c not in "0123456789abcdef" for c in key):
            return
        prefix = key + "-"
    reuse_or_save(prefix + "result-", folder, record, url, transcript=True)


def fetch(url, folder, language="pt"):
    if not platform(url):
        sys.exit("scribe-bar: " + UNSUPPORTED)
    prefix = cache_prefix(url, language)
    folder.mkdir()
    record = reuse_or_save(prefix + "result-", folder, url=url, transcript=True)
    if record:
        result = json.loads(record.read_text())
        (folder.parent / "result.txt").write_text(result["text"])
        (folder.parent / "result.srt").write_text(result["srt"])
        print("Using cached transcript.", file=sys.stderr)
        return record

    captions = reuse_or_save(prefix + "cc-", folder, url=url)
    if not captions:
        cached = reuse_or_save(prefix, folder, url=url)
        if cached:
            print("Using cached media.", file=sys.stderr)
            return cached
        if not shutil.which("yt-dlp"):
            sys.exit("scribe-bar: Install yt-dlp to transcribe URLs.")
        captions = original_captions(url, folder, language)
        if captions:
            reuse_or_save(prefix + "cc-", folder, captions, url)
    if captions:
        print("Using captions.", file=sys.stderr)
        return captions

    print("Downloading media...", file=sys.stderr)
    path = subprocess.check_output([
        "yt-dlp", "--ignore-config", "--no-cache-dir", "--no-playlist",
        "--playlist-items", "1", "-f", FORMATS, "-P", str(folder),
        "-o", "%(title).160B.%(ext)s", "--print", "after_move:filepath", "--", url,
    ], text=True).rstrip("\n")
    source = Path(path)
    if not source.is_file() or source.parent != folder:
        sys.exit("No media downloaded.")
    reuse_or_save(prefix, folder, source, url)
    return source


if __name__ == "__main__":
    try:
        if sys.argv[1] == "--save":
            save_result(sys.argv[2], sys.argv[3], Path(sys.argv[4]), sys.argv[5])
        else:
            print(fetch(sys.argv[1], Path(sys.argv[2]).resolve(), sys.argv[3]))
    except subprocess.CalledProcessError:
        sys.exit("scribe-bar: Download failed. Check the URL and video access.")
    except OSError as error:
        sys.exit(str(error))

import os
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

import captions
import media


class CaptionTests(unittest.TestCase):
    def test_prefers_original_manual(self):
        info = {"subtitles": {"de": [{}], "en": [{}]},
                "automatic_captions": {"en-orig": [{}]}}
        self.assertEqual(captions.select_track(info), ("subtitles", "en"))
        del info["subtitles"]["en"]
        self.assertEqual(captions.select_track(info), ("automatic_captions", "en-orig"))

    def test_no_translation_or_ambiguous_choice(self):
        self.assertIsNone(captions.select_track({"subtitles": {"de": [{}], "fr": [{}]}}))
        self.assertIsNone(captions.select_track({"automatic_captions": {
            "en": [{"url": "https://example.com/?tlang=en"}]}}))

    def test_tiktok(self):
        self.assertEqual(captions.select_track({"subtitles": {"por-PT": [{}]}}),
                         ("subtitles", "por-PT"))

    def test_rolling_cues(self):
        data = "1\n00 --> 01\n<b>One two</b>\n\n2\n01 --> 02\nOne two\nthree"
        self.assertEqual(captions.plain_text(data), "One two\nthree")

    def test_caption_cache_skips_media_and_network(self):
        with TemporaryDirectory() as directory:
            root = Path(directory)
            item = root / "Hello.srt"
            item.write_text("captions")
            with patch.object(media, "CACHE", root / "cache"), \
                 patch.object(media, "original_captions", return_value=item) as lookup, \
                 patch.object(media.subprocess, "check_output") as download:
                for name in ("first", "second"):
                    self.assertEqual(media.fetch("https://youtu.be/example", root / name).read_text(), "captions")
                lookup.assert_called_once()
                download.assert_not_called()

    def test_lru_limit(self):
        with TemporaryDirectory() as directory:
            root = Path(directory)
            item = root / "clip.mp4"
            item.write_bytes(b"12345")
            with patch.object(media, "CACHE", root / "cache"), patch.object(media, "LIMIT", 10):
                for key in ["a-", "b-"]:
                    media.reuse_or_save(key, root, item)
                    os.utime(next(media.CACHE.glob(key + "*")), (1, 1))
                media.reuse_or_save("a-", root)
                media.reuse_or_save("c-", root, item)
                self.assertIsNone(media.reuse_or_save("b-", root))
                self.assertEqual(sum(f.stat().st_size for f in media.CACHE.glob("*.media")), 10)

    def test_allowed_hosts(self):
        for url in ["https://youtu.be/abcd", "https://m.youtube.com/watch?v=abc"]:
            self.assertEqual(media.platform(url), "YouTube")
        self.assertEqual(media.platform("https://vt.tiktok.com/abc"), "TikTok")

    def test_invalid_urls_do_not_start_downloads(self):
        with patch.object(media, "original_captions") as lookup:
            for url in ["https://vimeo.com/123", "https://youtube.com.example.org/test",
                        "https://tiktok.com@example.org", "ftp://youtube.com/test"]:
                with self.assertRaisesRegex(SystemExit, "Unsupported URL"):
                    media.fetch(url, None)
            lookup.assert_not_called()

    def test_url_stored_exactly_and_evicted_with_entry(self):
        url = "https://youtu.be/abc?si=123&start=7"
        with TemporaryDirectory() as directory:
            root = Path(directory)
            item = root / "example.srt"
            item.write_text("test")
            with patch.object(media, "CACHE", root / "cache"), patch.object(media, "LIMIT", 50):
                media.reuse_or_save("a-", root, item, url)
                record = next(media.CACHE.glob("a-*.url"))
                self.assertEqual(record.read_text(), url)
                media.reuse_or_save("b-", root, item, "https://vt.tiktok.com/abc/")
                self.assertFalse(record.exists())

    def test_completed_result_skips_network_and_model(self):
        for name in ("Talk.mp4", "Talk.srt"):
            with self.subTest(name=name), TemporaryDirectory() as directory:
                root = Path(directory)
                url = "https://youtu.be/example"
                (root / "result.txt").write_text("Olá!\n")
                (root / "result.srt").write_text("1\n00 --> 01\nOlá!\n")
                with patch.object(media, "CACHE", root / "cache"), \
                     patch.object(media, "original_captions") as lookup, \
                     patch.object(media.subprocess, "check_output") as download:
                    media.save_result(url, name, root)
                    job = root / "replay"
                    job.mkdir()
                    self.assertEqual(media.fetch(url, job / "media").name, name)
                    for ext in ("txt", "srt"):
                        file = "result." + ext
                        self.assertEqual((job / file).read_bytes(), (root / file).read_bytes())
                    lookup.assert_not_called()
                    download.assert_not_called()

    def test_cached_media_skips_caption_probe(self):
        with TemporaryDirectory() as directory:
            root = Path(directory)
            url = "https://youtu.be/example"
            item = root / "clip.mp4"
            item.write_bytes(b"audio")
            with patch.object(media, "CACHE", root / "cache"), \
                 patch.object(media, "original_captions") as lookup:
                media.reuse_or_save(media.cache_prefix(url), root, item, url)
                self.assertEqual(media.fetch(url, root / "offline").read_bytes(), b"audio")
                lookup.assert_not_called()

    def test_tiktok_language_preference(self):
        for codes in (["por-PT", "eng-US"], ["eng-US", "por-PT"]):
            info = {"subtitles": {code: [{}] for code in codes}}
            self.assertEqual(captions.select_track(info), ("subtitles", "por-PT"))
            for language in ("en", "fr"):
                self.assertEqual(captions.select_track(info, language), ("subtitles", "eng-US"))

    def test_preferred_language_precedes_manual_english_and_original(self):
        info = {"language": "de", "subtitles": {"de": [{}], "en": [{}]},
                "automatic_captions": {"pt-BR": [{}]}}
        self.assertEqual(captions.select_track(info, "pt"), ("automatic_captions", "pt-BR"))
        self.assertEqual(captions.select_track(info, "it"), ("subtitles", "en"))

    def test_cache_separates_languages(self):
        url = "https://vt.tiktok.com/abc/"
        self.assertEqual(media.cache_prefix(url), media.cache_prefix(url, "pt"))
        self.assertNotEqual(media.cache_prefix(url, "pt"), media.cache_prefix(url, "en"))

import unittest
from runpy import run_path
from pathlib import Path


previous = run_path(str(Path(__file__).resolve().parents[2] / "packaging/deltas.py"))["previous"]


def release(version, **options):
    asset = dict(name="Scribe-Bar-Universal.dmg", state="uploaded", digest=version)
    record = dict(tag_name="v" + version, draft=False, prerelease=False, assets=[asset])
    return dict(record, **options)


class DeltaTests(unittest.TestCase):
    def test_selects_five_stable_sources_in_version_order(self):
        releases = [release(f"2.0.{i}") for i in range(2, 11)]
        releases.extend([release("2.0.11", draft=True), release("2.0.12", prerelease=True),
                         release("2.0.13", assets=[]), release("2.0.14"), release("3.0.0")])
        self.assertEqual(previous(releases, "2.0.14"),
                         [(v, v) for v in ("2.0.10", "2.0.9", "2.0.8", "2.0.7", "2.0.6")])

    def test_full_image_only_when_no_supported_source(self):
        self.assertEqual(previous([release("2.0.1"), release("test")], "2.0.3"), [])

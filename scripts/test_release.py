from pathlib import Path
import json
import tempfile
import unittest
import zipfile

from release import PLUGINS, check_product, digest, plan


class ReleaseTests(unittest.TestCase):
    def test_independent_manifests(self):
        import tomllib
        for plugin in PLUGINS:
            v = tomllib.loads(Path(plugin, "mud.toml").read_text())["version"]
            self.assertEqual(plan(f"{plugin}-v{v}"), (plugin, v))
            with self.assertRaises(ValueError):
                plan(f"{plugin}-v{v}.1")

    def test_no_suite_or_test_releases(self):
        for tag in ["v0.1.2", "Spectrum-v0.1.2", "Grains-v0.1.2", "../C60-v0.1.2"]:
            with self.assertRaises(ValueError):
                plan(tag)

    def test_reject_relabelled_or_damaged_packages(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            package = root / "C60-windows-x64.zip"
            with zipfile.ZipFile(package, "w") as z:
                for name in ["C60.exe", "C60.vst3/Contents/x86_64-win/C60.vst3", "LICENSE", "AGPL-3.0.txt"]:
                    z.writestr(f"C60/{name}", "fixture")
                z.writestr("C60/C60.vst3/Contents/Resources/moduleinfo.json", '{"Version":"1.2.3",}')
            (root / "windows-x64.sha256").write_text(digest(package))
            (root / "validation.json").write_text(json.dumps([dict(name="C60", reference=True, ok=True)]))

            def check(version):
                return check_product(root, "C60", version, "windows-x64", "zip")
            self.assertEqual(check("1.2.3"), package)
            with self.assertRaisesRegex(ValueError, "version"):
                check("1.2.4")
            package.write_bytes(b"modified")
            with self.assertRaisesRegex(ValueError, "Checksum"):
                check("1.2.3")

import tempfile
import unittest
import warnings
import zipfile
from pathlib import Path
from verify_apk import verify

FILES = {
    "AndroidManifest.xml": b"manifest",
    "lib/arm64-v8a/libgodot_android.so": b"ELF",
    "assets/project.binary": b"ECFG\0application/run/main_scene",
    "assets/main.tscn.remap": b'[remap]\npath="res://.godot/main.scn"\n',
    "assets/.godot/main.scn": b"scene",
    "assets/scripts/game.gd.remap": b'[remap]\npath="res://scripts/game.gdc"\n',
    "assets/scripts/game.gdc": b"script",
    "assets/assets/streets/index.json": b"[]",
}


class TestApkVerifier(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)

    def write(self, name="test.apk", omit=None, overrides=None):
        path = self.root / name
        entries = dict(FILES)
        if omit:
            del entries[omit]
        entries.update(overrides or {})
        with zipfile.ZipFile(path, "w") as z:
            for key, value in entries.items():
                z.writestr(key, value)
        return path

    def test_valid(self):
        verify(self.write())

    def test_no_project_data(self):
        with self.assertRaisesRegex(ValueError, "Missing Android bootstrap"):
            verify(self.write(omit="assets/project.binary"))

    def test_bad_project_header(self):
        with self.assertRaisesRegex(ValueError, "Invalid Godot"):
            verify(self.write(overrides={"assets/project.binary": b"broken binary"}))

    def test_no_main_scene(self):
        with self.assertRaisesRegex(ValueError, "No main scene"):
            verify(self.write(overrides={"assets/project.binary": b"ECFGxxxx"}))

    def test_broken_remap(self):
        with self.assertRaisesRegex(ValueError, "Missing exported remap"):
            verify(self.write(omit="assets/.godot/main.scn"))

    def test_size_budget(self):
        with self.assertRaisesRegex(ValueError, "safety budget"):
            verify(self.write(), max_bytes=10)

    def test_post_export_modification(self):
        original = self.write("original.apk")
        changed = self.write("changed.apk", overrides={"assets/extra": b"unexpected"})
        with self.assertRaisesRegex(ValueError, "changed during"):
            verify(changed, original)

    def test_duplicate_entry(self):
        path = self.write()
        with warnings.catch_warnings():
            warnings.simplefilter("ignore")
            with zipfile.ZipFile(path, "a") as z:
                z.writestr("assets/project.binary", b"duplicate")
        with self.assertRaisesRegex(ValueError, "Duplicate"):
            verify(path)

    def test_broken_material_reference(self):
        path = self.write(overrides={"assets/assets/streets/index.json": b'[["road","asphalt_01"]]'})
        with self.assertRaisesRegex(ValueError, "Missing export resource"):
            verify(path)


if __name__ == "__main__":
    unittest.main()

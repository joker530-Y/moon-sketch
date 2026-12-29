"""Offline checks for the public consumer's integrity gate."""
import hashlib
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import zipfile

import check_consumer as consumer


class IntegrityTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)
        self.app = self.home / "app"
        archive = self.home / "registry/cache" / consumer.MODULE / f"{consumer.VERSION}.zip"
        archive.parent.mkdir(parents=True)
        with zipfile.ZipFile(archive, "w") as z:
            z.writestr("moon.mod", "fixture")
        self.digest = hashlib.sha256(archive.read_bytes()).hexdigest()
        self.manifest = self.app / ".mooncakes" / consumer.MODULE / "moon.mod"
        self.manifest.parent.mkdir(parents=True)
        self.manifest.write_text("fixture", encoding="utf-8")

    def test_wrong_archive(self):
        with patch.object(consumer, "SHA256", "0" * 64):
            with self.assertRaisesRegex(ValueError, "checksum mismatch"):
                consumer.verify_install(self.app, self.home)

    def test_modified_install(self):
        with patch.object(consumer, "SHA256", self.digest):
            consumer.verify_install(self.app, self.home)
            self.manifest.write_text("changed", encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "installed file differs"):
                consumer.verify_install(self.app, self.home)


class ReleaseTest(unittest.TestCase):
    def test_stale_install_command(self):
        with tempfile.TemporaryDirectory() as tmp:
            p = Path(tmp) / "README.md"
            text = (consumer.ROOT / p.name).read_text(encoding="utf-8")
            version = consumer.module_version(consumer.ROOT)
            command = "moon add " + consumer.MODULE + "@"
            p.write_text(text.replace(command + version, command + "9.9.9"), encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "install"):
                consumer.example(p, version)

    def test_existing_zip_rejects_modified_readme_before_extraction(self):
        with tempfile.TemporaryDirectory() as tmp:
            archive = Path(tmp) / "candidate.zip"
            destination = Path(tmp) / "library"
            with zipfile.ZipFile(archive, "w") as z:
                for name in ["moon.mod", "LICENSE", "README.md", "README.en.md"]:
                    data = (consumer.ROOT / name).read_bytes()
                    z.writestr(name, data + b"!" if name == "README.md" else data)
            with patch.object(consumer, "run", return_value="") as command:
                with self.assertRaisesRegex(ValueError, "archive content differs"):
                    consumer.unpack(destination, archive)
                command.assert_called_once_with(consumer.ROOT, "git", "ls-files", capture=True)
            self.assertFalse(destination.exists())

    def test_wrong_runtime(self):
        with self.assertRaisesRegex(ValueError, "runtime"):
            consumer.check_runtime(consumer.ROOT, "9.9.9")

    def test_archive_translation_diverges(self):
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp)
            for name in ["README.md", "README.en.md"]:
                s = (consumer.ROOT / name).read_text(encoding="utf-8")
                if name == "README.en.md":
                    s = s.replace("/chat 3", "/chat 4")
                (folder / name).write_text(s, encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "differ"):
                consumer.examples(folder, consumer.module_version(consumer.ROOT))

    def test_api_error_variant_or_derive_changed(self):
        old = "#derive(Eq)\npub suberror E {\n  Bad(String)\n}"
        for changed in [old.replace("String", "Int"), old.split("\n", 1)[1]]:
            with self.assertRaisesRegex(ValueError, "suberror"):
                consumer.compare_api("fixture", old, changed)

    def test_api_change(self):
        old = "pub fn A::read(Self) -> Int32"
        consumer.compare_api("fixture", old, old + "\n\npub fn added() -> Unit")
        with self.assertRaisesRegex(ValueError, "A::read"):
            consumer.compare_api("fixture", old, old.replace("Int32", "Double"))


if __name__ == "__main__":
    unittest.main()

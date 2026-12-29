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


if __name__ == "__main__":
    unittest.main()

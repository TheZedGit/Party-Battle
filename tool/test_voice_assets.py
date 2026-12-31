import hashlib
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
from zipfile import ZipFile

import check_whisper_apk
import prepare_whisper


class VoiceAssetsTest(unittest.TestCase):
    models = {
        "ggml-small-q5_1.bin": b"synthetic speech weights",
        "ggml-silero-v5.1.2.bin": b"synthetic VAD weights",
    }
    notice = "native/WHISPER-LICENSES.txt"

    def test_acquire_rejects_missing_and_corrupt_local_source(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            cache = root / "cache"
            cache.mkdir()
            name, content = tuple(self.models.items())[1]
            expected = hashlib.sha256(content).hexdigest()
            path = root / name
            with self.assertRaises(FileNotFoundError):
                prepare_whisper.acquire(path, "", expected, cache)
            (cache / name).write_bytes(b"corrupt")
            with self.assertRaisesRegex(ValueError, "Incorrect SHA-256"):
                prepare_whisper.acquire(path, "", expected, cache)
            self.assertFalse(path.exists())
            (cache / name).write_bytes(content)
            prepare_whisper.acquire(path, "", expected, cache)
            self.assertEqual(path.read_bytes(), content)

    def test_notice_accepts_line_endings_but_rejects_other_changes(self):
        prepare_whisper.verify_notice(b"license\n", b"license\r\n")
        prepare_whisper.verify_notice(b"license\r\n", b"license\n")
        with self.assertRaisesRegex(ValueError, "license notice"):
            prepare_whisper.verify_notice(b"modified\n", b"license\r\n")

    def test_packaged_assets(self):
        digests = {name: hashlib.sha256(data).hexdigest()
                   for name, data in self.models.items()}
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / self.notice).parent.mkdir()
            (root / self.notice).write_bytes(b"license\r\n")
            apk_path = root / "release.apk"
            app = root / "Runner.app"
            app.mkdir()
            flutter_assets = app / "Frameworks/App.framework/flutter_assets"
            (flutter_assets / self.notice).parent.mkdir(parents=True)
            (flutter_assets / self.notice).write_bytes(b"license\n")
            for name in self.models:
                for defect in ("valid", "missing", "corrupt"):
                    with self.subTest(model=name, defect=defect):
                        with ZipFile(apk_path, "w") as apk:
                            apk.writestr("lib/arm64-v8a/libflutter.so", b"fixture")
                            apk.writestr("lib/arm64-v8a/libparty_whisper.so", b"fixture")
                            apk.writestr("assets/flutter_assets/" + self.notice, b"license\n")
                            for model, original in self.models.items():
                                path = app / model
                                if model == name and defect == "missing":
                                    path.unlink(missing_ok=True)
                                    continue
                                data = b"corrupt" if model == name and defect == "corrupt" else original
                                apk.writestr("assets/" + model, data)
                                path.write_bytes(data)
                        with patch.object(check_whisper_apk, "MODEL_DIGESTS", digests), \
                                patch.object(check_whisper_apk, "ROOT", root), \
                                patch.object(prepare_whisper, "MODEL_DIGESTS", digests), \
                                patch.object(prepare_whisper, "ROOT", root):
                            if defect == "valid":
                                check_whisper_apk.check(apk_path)
                                prepare_whisper.verify_ios_bundle(app)
                            else:
                                with self.assertRaisesRegex(ValueError, name):
                                    check_whisper_apk.check(apk_path)
                                with self.assertRaisesRegex((FileNotFoundError, ValueError), name):
                                    prepare_whisper.verify_ios_bundle(app)


if __name__ == "__main__":
    unittest.main()

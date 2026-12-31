"""Fail release verification if the offline recognizer is missing or changed."""
import hashlib
from pathlib import Path
import sys
import zipfile

from prepare_whisper import LICENSE_NOTICE, MODEL_DIGESTS, ROOT, verify_notice


def check(path):
    with zipfile.ZipFile(path) as apk:
        names = apk.namelist()
        for model, digest in MODEL_DIGESTS.items():
            models = [name for name in names if name.endswith(model)]
            if models != ["assets/" + model]:
                raise ValueError(f"Missing or duplicate APK model: {model}")
            with apk.open(models[0]) as stream:
                if hashlib.file_digest(stream, "sha256").hexdigest() != digest:
                    raise ValueError(f"Incorrect APK model: {model}")
        abis = {name.split("/")[1] for name in names
                if name.startswith("lib/") and name.endswith("/libflutter.so")}
        if "arm64-v8a" not in abis:
            raise ValueError("Missing Flutter ARM64")
        for abi in abis:
            if f"lib/{abi}/libparty_whisper.so" not in names:
                raise ValueError(f"Missing Whisper for {abi}")
        verify_notice(apk.read("assets/flutter_assets/" + LICENSE_NOTICE),
                      (ROOT / LICENSE_NOTICE).read_bytes())
        print("Verified Whisper and VAD", sorted(abis))


if __name__ == "__main__":
    check(Path(sys.argv[1]))

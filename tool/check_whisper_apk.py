"""Fail release verification if the offline recognizer is missing or changed."""
import hashlib
from pathlib import Path
import sys
import zipfile

from prepare_whisper import MODEL, DIGEST, ROOT


def check(path):
    with zipfile.ZipFile(path) as apk:
        names = apk.namelist()
        models = [n for n in names if n.endswith(MODEL)]
        if models != ["assets/" + MODEL]:
            raise ValueError("Missing or duplicate speech model")
        with apk.open(models[0]) as stream:
            if hashlib.file_digest(stream, "sha256").hexdigest() != DIGEST:
                raise ValueError("Incorrect APK model")
        abis = {name.split("/")[1] for name in names
                if name.startswith("lib/") and name.endswith("/libflutter.so")}
        if "arm64-v8a" not in abis:
            raise ValueError("Missing Flutter ARM64")
        for abi in abis:
            if f"lib/{abi}/libparty_whisper.so" not in names:
                raise ValueError(f"Missing Whisper for {abi}")
        notice = "native/WHISPER-LICENSES.txt"
        if apk.read("assets/flutter_assets/" + notice) != (ROOT / notice).read_bytes():
            raise ValueError("Missing or altered license notice")
        print("Verified Whisper", DIGEST, sorted(abis))


if __name__ == "__main__":
    check(Path(sys.argv[1]))

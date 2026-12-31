"""Fetch only pinned whisper.cpp build inputs. Never called by the mobile runtime."""
import argparse
import hashlib
from pathlib import Path
import shutil
import subprocess
import tarfile
import tempfile

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / ".whisper"
REV = "4979e04f5dcaccb36057e059bbaed8a2f5288315"  # whisper.cpp v1.8.2
ARCHIVE = f"https://codeload.github.com/ggml-org/whisper.cpp/tar.gz/{REV}"
ARCHIVE_HASH = "ec8e33f4c838ed459ad0a23da255c0262f150a6f54839a17e504ddf1495305d5"
MODEL = "ggml-small-q5_1.bin"
URL = f"https://huggingface.co/ggerganov/whisper.cpp/resolve/5359861c739e955e79d9a303bcbc70fb988958b1/{MODEL}"
DIGEST = "ae85e4a935d7a567bd102fe55afc16bb595bdb618e11b2fc7591bc08120411bb"
WEIGHTS = OUT / "assets" / MODEL


def verify(file, expected):
    digest = hashlib.sha256()
    with file.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    if digest.hexdigest() != expected:
        raise ValueError(f"Incorrect SHA-256 for {file.name}")


def acquire(path, url, expected, cache):
    if not path.exists():
        temp = path.with_suffix(".part")
        if cache:
            shutil.copyfile(cache / path.name, temp)
        else:
            subprocess.run(["curl", "-q", "--proto", "=https", "-fsSL", "--retry", "3",
                            "--max-time", "900", "-o", str(temp), url], check=True)
        verify(temp, expected)
        temp.replace(path)
    verify(path, expected)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--cache", type=Path, help="Local source.tar.gz and model instead of HTTP")
    args = parser.parse_args()
    WEIGHTS.parent.mkdir(parents=True, exist_ok=True)
    archive = OUT / "source.tar.gz"
    acquire(archive, ARCHIVE, ARCHIVE_HASH, args.cache)
    acquire(WEIGHTS, URL, DIGEST, args.cache)
    source = OUT / f"whisper.cpp-{REV}"
    if not source.exists():
        with tempfile.TemporaryDirectory(dir=OUT) as tmp, tarfile.open(archive) as tar:
            # Only the libraries. In particular do not extract upstream demo media.
            for member in tar:
                parts = Path(member.name).parts
                if (not member.isfile() or not parts or parts[0] != source.name or
                        ".." in parts or len(parts) < 2):
                    continue
                if parts[1] in {"include", "src", "ggml", "cmake", "CMakeLists.txt", "LICENSE"}:
                    tar.extract(member, tmp, filter="data")
            (Path(tmp) / source.name).rename(source)
    print(f"whisper.cpp {REV[:8]} / {MODEL} / {DIGEST}")


if __name__ == "__main__":
    main()

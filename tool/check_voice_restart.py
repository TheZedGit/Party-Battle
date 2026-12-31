"""Opt-in positive restart test using the private FLEURS benchmark cache."""
import argparse
import ctypes as ct
from pathlib import Path
import sys
import time

import numpy as np

from mobile_whisper import MobileWhisper
from voice_bench import ROOT, design, fleurs, load_audio, prepare


def check_restart(engine, first, second):
    before = engine(first)
    expected = engine(second)
    if not before.strip() or not expected.strip() or before == expected:
        raise ValueError("Expected distinct nonempty transcripts")

    engine.generation += 1
    session = engine.generation
    lib = engine.lib
    clip = np.ascontiguousarray(np.pad(first, (0, 9600)), dtype=np.float32)
    lib.pb_begin(session)
    try:
        lib.pb_feed(session, clip.ctypes.data_as(ct.POINTER(ct.c_float)), len(clip))
        time.sleep(0.05)
        if lib.pb_idle(session):
            raise RuntimeError("No outstanding utterance to interrupt")
    finally:
        lib.pb_stop(session)
    if engine(second) != expected or lib.pb_poll(session):
        raise RuntimeError("Stale or changed transcript after restart")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--library", type=Path)
    args = parser.parse_args()
    root = Path.home() / "PartyBattleVoiceBench"
    if root.resolve().is_relative_to(ROOT):
        raise ValueError("Keep recordings outside the repository")
    prepare(root, False, None)
    lengths = {row[1]: int(row[5]) for row in (line.split("\t") for line in
               (root / "test.tsv").read_text("utf8").splitlines())}
    plan = design(fleurs(root), 4, paired=True, samples=lengths.__getitem__)
    audio = load_audio(root, plan, None)
    check_restart(MobileWhisper(args.library), audio[plan[0].clip.name], audio[plan[2].clip.name])
    print("Distinct Greek utterances and interrupted restart verified")


if __name__ == "__main__":
    try:
        main()
    except Exception as error:
        sys.exit(f"Restart check failed ({type(error).__name__})")

"""Local-only recorded speech benchmark. See README for licenses and scope."""
import argparse
import csv
from functools import cache
import hashlib
import io
import json
import random
import shutil
import subprocess
import sys
import tarfile
import urllib.request
from collections import defaultdict
from pathlib import Path
from typing import NamedTuple

from voice_mix import mix

ROOT = Path(__file__).resolve().parents[1]
FLEURS = "https://huggingface.co/datasets/google/fleurs/resolve/70bb2e84b976b7e960aa89f1c648e09c59f894dd/data/el_gr/"
MODEL = "https://huggingface.co/Systran/faster-whisper-small/resolve/536b0662742c02347bc0e980a01041f333bce120/"
TURBO = "https://huggingface.co/dropbox-dash/faster-whisper-large-v3-turbo/resolve/0a363e9161cbc7ed1431c9597a8ceaf0c4f78fcf/"
TURBO_FILES = {
    "config.json": "b0253ea6c0d3bea6b1e19e91a02acfd3b53f4467362efcb5a3e6b16c9b3a9b7e",
    "vocabulary.json": "c69260f2ab26d659b7c398f9a2b2b48ed0df16c3b47d7326782fd9cba71690c1",
    "tokenizer.json": "297b13372ac43916285644fb9687add3cc62ee2a1adb60da3dc25cc94c1871fd",
    "preprocessor_config.json": "7ccc62c6f2765af1f3b46c00c9b5894426835a05021c8b9c01eecb6dfb542711",
    "model.bin": "e76620f83d5f5b69efd3d87e3dc180c1bd21df9fbebacfd4335e5e1efcc018da",
}
FILES = {
    "test.tsv": (FLEURS + "test.tsv", "0b1ab8c363b6ea42325825129753df1f99b231031735ccb7cf3ca03f5041c62f"),
    "test.tar.gz": (FLEURS + "audio/test.tar.gz", "dfb63d8d6da161b25d374ac34dce06e23b839958cf4086d49e25f0048bab2a38"),
    "model/config.json": (MODEL + "config.json", "b55496ac7940a7ae47d2c01eab40edfd8701feec1229d9cce3b40014383fb828"),
    "model/model.bin": (MODEL + "model.bin", "3e305921506d8872816023e4c273e75d2419fb89b24da97b4fe7bce14170d671"),
    "model/tokenizer.json": (MODEL + "tokenizer.json", "fb7b63191e9bb045082c79fd742a3106a12c99513ab30df4a0d47fa6cb6fd0ab"),
    "model/vocabulary.txt": (MODEL + "vocabulary.txt", "34ce3fe1c5041027b3f8d42912270993f986dbc4bb34cf27f951e34a1e453913"),
}


class Clip(NamedTuple):
    name: str
    text: str
    group: str


class Case(NamedTuple):
    clip: Clip
    positive: str
    negative: str
    background: list
    control: str


def verify(path, expected):
    with path.open("rb") as stream:
        if hashlib.file_digest(stream, "sha256").hexdigest() != expected:
            raise ValueError("File digest mismatch")


def prepare(root, download, cv, turbo=False):
    files = FILES
    if turbo:
        files = {k: v for k, v in FILES.items() if not k.startswith("model/")}
        files.update({f"turbo/{k}": (TURBO + k, v) for k, v in TURBO_FILES.items()})
    for name, (url, digest) in files.items():
        if cv and name.startswith("test."):
            continue
        path = root / name
        if not path.exists() and download:
            path.parent.mkdir(parents=True, exist_ok=True)
            partial = path.with_suffix(path.suffix + ".part")
            with urllib.request.urlopen(url, timeout=120) as src, partial.open("wb") as out:
                shutil.copyfileobj(src, out)
            verify(partial, digest)
            partial.replace(path)
        verify(path, digest)


def common_voice(root):
    clips = []
    with (root / "validated.tsv").open(encoding="utf-8-sig", newline="") as stream:
        for row in csv.DictReader(stream, delimiter="\t", quoting=csv.QUOTE_NONE):
            name = row["path"]
            if (not name.endswith(".mp3") or any(c in name for c in "/\\:") or
                    (root / "clips" / name).resolve().parent != (root / "clips").resolve()):
                raise ValueError("Invalid Common Voice path")
            accent = (row.get("accents") or row.get("accent") or "").strip()
            if row["sentence"].strip():
                clips.append(Clip(name, row["sentence"].strip(), accent or "unlabelled"))
    # Accent descriptions are free text. Report only anonymous local group numbers.
    labels = sorted({c.group for c in clips if c.group != "unlabelled"})
    ids = {label: f"accent-{i+1}" for i, label in enumerate(labels)}
    return [c._replace(group=ids.get(c.group, "unlabelled")) for c in clips]


def fleurs(root):
    clips = []
    for line in (root / "test.tsv").read_text("utf8").splitlines():
        fields = line.split("\t")
        if int(fields[5]) <= 160000:
            clips.append(Clip(fields[1], fields[3], "el_gr"))
    return clips


def score(**payload):
    result = subprocess.run([shutil.which("dart") or "dart", "tool/voice_score.dart"],
                            cwd=ROOT, input=json.dumps(payload).encode(),
                            capture_output=True, check=True)
    return json.loads(result.stdout)


def design(clips, count, paired, samples=lambda name: 1, offset=0):
    if count < 1 or offset < 0 or (paired and (count % 2 or offset % 2)):
        raise ValueError("Expected an even number of paired recordings")
    rng = random.Random(36)
    groups = defaultdict(lambda: defaultdict(list))
    for clip in clips:
        groups[clip.group][clip.text].append(clip)
    # Bound scoring work for large optional corpora and sample each label fairly.
    selected = []
    for texts in groups.values():
        keys = sorted(texts)
        rng.shuffle(keys)
        selected.extend(keys if paired else keys[:max(500, count * 10)])
    refs = dict(zip(selected, score(refs=selected), strict=True))
    pool = [c for c in clips if refs.get(c.text)]
    rng.shuffle(pool)
    unique = list({c.text: c for c in pool}.values())[:32]
    if not unique:
        raise ValueError("No matching prompts")
    checks = [{"negative": refs[b.text][0], "reference": a}
              for a in refs if refs[a] for b in unique]
    # Check both directions: the decoy must be absent in foreground speech,
    # and none of the background references may contain a target variant.
    checks += [{"negative": refs[a][0], "reference": b.text}
               for a in refs if refs[a] for b in unique]
    absent = {(v["reference"], v["negative"]): ok for v, ok in
              zip(checks, score(absent=checks), strict=True)}
    plan = []
    for group, texts in groups.items():
        used = 0
        for text in dict.fromkeys(c.text for c in pool if c.group == group):
            rows = list({c.name: c for c in texts[text]}.values())
            size = 2 if paired else 1
            if len(rows) < size:
                continue
            term = refs[text][0]
            options = [b for b in unique if b.text != text and
                       absent[b.text, term] and absent[text, refs[b.text][0]]]
            if len(options) < 3:
                continue
            # Keep the entire distractor, even for the shorter paired take.
            span = min(samples(c.name) for c in rows[:size])
            fit = [b for b in options if samples(b.name) <= span]
            if not fit:
                continue
            first = rng.choice(fit)
            backgrounds = [first, *rng.sample([b for b in options if b != first], 2)]
            control = next((refs[b.text][0] for b in options
                            if all(absent[bg.text, refs[b.text][0]] for bg in backgrounds)), None)
            if control is None:
                continue
            if used < offset:
                used += size
                continue
            for clip in rows[:size]:
                plan.append(Case(clip, term, refs[first.text][0], backgrounds, control))
            used += size
            if used == count + offset:
                break
    if not plan:
        raise ValueError("No compatible recordings")
    return plan


def load_audio(root, plan, cv):
    from faster_whisper.audio import decode_audio
    names = {c.name for case in plan for c in [case.clip, *case.background]}
    if cv:
        return {name: decode_audio(str(root / "clips" / name)) for name in names}
    audio = {}
    with tarfile.open(root / "test.tar.gz", "r|gz") as archive:
        for member in archive:
            if member.isfile() and member.name.startswith("test/") and member.name[5:] in names:
                audio[member.name[5:]] = decode_audio(io.BytesIO(archive.extractfile(member).read()))
    if set(audio) != names:
        raise ValueError("Missing clip")
    return audio


def evaluate(plan, audio, recognize, offset=0):
    requests, labels = [], []
    for i, case in enumerate(plan):
        for db in (None, 10, 5):
            clean, noise = mix(audio[case.clip.name],
                               [audio[c.name] for c in case.background], db, 36 + (offset + i) // 2, full_first=True)
            heard = recognize(clean + noise)
            for negative in (case.negative, case.control):
                requests.append(dict(positive=case.positive, negative=negative,
                                     reference=case.clip.text, heard=heard))
            labels.append((case.clip.group, "clean" if db is None else f"+{db}"))
    return summarize(labels, score(trials=requests))


def summarize(labels, results):
    """Use the exact reference token as a probe, not the matcher as ASR truth."""
    report = {}
    for (group, level), result, control in zip(labels, results[::2], results[1::2], strict=True):
        row = report.setdefault(group, {}).setdefault(level, dict(
            n=0, hits=0, variant_hits=0, silent=0, asr_misses=0, judge_misses=0,
            reference_misses=0, distractor=0, alarms=0, exact_alarms=0, variant_alarms=0))
        row["n"] += 1
        row["reference_misses"] += not result["referenceHit"]
        if result["hit"]:
            row["hits"] += 1
            row["variant_hits"] += not result["exact"]
        elif result["silent"]:
            row["silent"] += 1
        elif result["exact"] or not result["referenceHit"]:
            # An oracle failure precludes assigning the loss to ASR alone.
            row["judge_misses"] += 1
        else:
            row["asr_misses"] += 1
        row["distractor"] += result["alarm"]
        if control["alarm"]:
            row["alarms"] += 1
            row["exact_alarms" if control["exactNegative"] else "variant_alarms"] += 1
    return report


def within_limits(report, count):
    if not report:
        return False
    for levels in report.values():
        if set(levels) != {"clean", "+10", "+5"}:
            return False
        for row in levels.values():
            if (row["n"] != count or row["silent"] or row.get("reference_misses", 0) or
                    row.get("judge_misses", 0) or row["hits"] * 100 < count * 85 or
                    max(row["alarms"], row["distractor"]) * 100 > count * 5):
                return False
    return True


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--model", choices=["small", "turbo"], default="small")
    parser.add_argument("--beam", type=int, choices=[1, 5], default=5)
    parser.add_argument("--check", action="store_true", help="Exit 2 on insufficient coverage or missed targets")
    parser.add_argument("--download", action="store_true")
    parser.add_argument("--common-voice", type=Path)
    parser.add_argument("--offset", type=int, default=0, help="Skip complete pairs in the FLEURS test split")
    parser.add_argument("--count", type=int, default=24)
    args = parser.parse_args()
    if args.offset and args.common_voice:
        parser.error("--offset only supports FLEURS")
    root = Path.home() / "PartyBattleVoiceBench"
    cv = args.common_voice
    if any(p.resolve().is_relative_to(ROOT) for p in (root, cv) if p):
        raise ValueError("Keep recordings outside the repository")
    prepare(root, args.download, cv, args.model == "turbo")
    clips = common_voice(cv) if cv else fleurs(root)
    if cv:
        from faster_whisper.audio import decode_audio

        @cache
        def samples(name):
            return len(decode_audio(str(cv / "clips" / name)))
    else:
        lengths = {f[1]: int(f[5]) for f in (line.split("\t") for line in
                   (root / "test.tsv").read_text("utf8").splitlines())}
        samples = lengths.__getitem__
    plan = design(clips, args.count, paired=not cv, samples=samples, offset=args.offset)
    print(f"{args.model} beam={args.beam}. Selected {len(plan)} clips; {len(set(c.positive for c in plan))} terms.", flush=True)
    audio = load_audio(cv or root, plan, cv)
    from faster_whisper import WhisperModel
    model = WhisperModel(str(root / ("turbo" if args.model == "turbo" else "model")), device="cpu", compute_type="int8",
                         cpu_threads=4, local_files_only=True)

    def recognize(signal):
        segments, _ = model.transcribe(signal, language="el", beam_size=args.beam, temperature=0,
                                       condition_on_previous_text=False)
        return " ".join(segment.text for segment in segments)

    report = evaluate(plan, audio, recognize, args.offset)
    print(json.dumps(report, ensure_ascii=False, indent=2))
    complete = {c.group for c in clips} == set(report)
    if cv and len(set(report) - {"unlabelled"}) < 2:
        print("Insufficient labelled accent groups for comparison.")
        complete = False
    passed = complete and within_limits(report, args.count)
    print("Targets met" if passed else "Targets missed or insufficient coverage")
    if args.check and not passed:
        sys.exit(2)


if __name__ == "__main__":
    try:
        main()
    except Exception as error:
        # Never include paths, raw transcripts or speech in diagnostics.
        sys.exit(f"Voice benchmark stopped ({type(error).__name__}). Check inputs, tools and hashes.")

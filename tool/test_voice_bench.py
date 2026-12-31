import tempfile
import unittest
from unittest.mock import patch
from pathlib import Path

import numpy as np

from voice_bench import summarize, Clip, common_voice, design, evaluate, verify, within_limits


class VoiceBenchTest(unittest.TestCase):
    def test_mobile_decoder_checks_vad_before_loading_library(self):
        import mobile_whisper as mobile
        with patch.object(mobile, 'verify', side_effect=[None, ValueError('bad VAD')]) as verify_file, \
                patch.object(mobile.ct, 'CDLL') as library:
            with self.assertRaisesRegex(ValueError, 'bad VAD'):
                mobile.MobileWhisper('missing')
            verify_file.assert_called_with(mobile.VAD_WEIGHTS, mobile.VAD_DIGEST)
            library.assert_not_called()

    def test_split_utf8_is_repaired_like_the_mobile_clients(self):
        from mobile_whisper import decode_result
        self.assertEqual(decode_result('ήχος'.encode() + bytes([0xce])), 'ήχος�')

    def test_check_requires_complete_coverage_and_no_silent_trials(self):
        row = dict(n=20, hits=17, alarms=1, silent=0, distractor=1)
        report = {"el_gr": {level: row for level in ("clean", "+10", "+5")}}
        self.assertTrue(within_limits(report, 20))
        self.assertFalse(within_limits({}, 20))
        self.assertFalse(within_limits(report, 24))
        for key, value in [("hits", 16), ("alarms", 2), ("distractor", 2), ("silent", 1)]:
            report["el_gr"]["+5"] = dict(row, **{key: value})
            self.assertFalse(within_limits(report, 20))

    def test_separates_transcription_losses_and_judge_errors(self):
        base = dict(hit=False, exact=False, referenceHit=True, silent=False,
                    alarm=False, exactNegative=False)
        results = [dict(base, **change) for change in (
            dict(hit=True, exact=True), dict(hit=True), dict(silent=True), {},
            dict(exact=True), dict(referenceHit=False))]
        controls = [dict(row) for row in results]
        controls[1].update(alarm=True, exactNegative=True)
        controls[3].update(alarm=True)
        row = summarize([("el", "clean")] * 6, [
            v for pair in zip(results, controls) for v in pair])["el"]["clean"]
        self.assertEqual(row["hits"], 2)
        self.assertEqual(row["variant_hits"], 1)
        self.assertEqual(row["silent"], 1)
        self.assertEqual(row["asr_misses"], 1)
        self.assertEqual(row["judge_misses"], 2)
        self.assertEqual(row["reference_misses"], 1)
        self.assertEqual(row["alarms"], 2)
        self.assertEqual(row["exact_alarms"], 1)
        self.assertEqual(row["variant_alarms"], 1)
        self.assertEqual(row["n"], sum(row[k] for k in
            ("hits", "silent", "asr_misses", "judge_misses")))

    def test_offset_preserves_whole_recording_pairs(self):
        clips = [Clip(f"{n}-{i}.wav", word, "el") for i in range(2)
                 for n, word in enumerate(["σπίτι", "δρόμος", "νερό", "βουνό", "ρόδα", "ψάρι", "γάλα"])]
        first = design(clips, 2, paired=True)
        second = design(clips, 2, paired=True, offset=2)
        self.assertNotEqual(first[0].clip.text, second[0].clip.text)
        self.assertEqual(second[0].clip.text, second[1].clip.text)
        with self.assertRaises(ValueError):
            design(clips, 2, paired=True, offset=1)

    def test_large_paired_archive_keeps_the_same_order_for_larger_batches(self):
        clips = [Clip(f"{n}-{i}.wav", str(n), "el") for n in range(600) for i in range(2)]

        def fake_score(**request):
            if "refs" in request:
                return [[text] for text in request["refs"]]
            return [r["negative"] != r["reference"] for r in request["absent"]]

        with patch("voice_bench.score", side_effect=fake_score):
            first = design(clips, 24, paired=True)
            second = design(clips, 60, paired=True, offset=24)
            full = design(clips, 84, paired=True)
        self.assertEqual([x.clip.name for x in first + second], [x.clip.name for x in full])
        self.assertEqual(len({x.clip.name for x in first + second}), 84)

    def test_cv_groups_and_paths(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "clips").mkdir()
            (root / "clips/a.mp3").touch()
            tsv = root / "validated.tsv"
            header = "path\tsentence\taccents\tclient_id\n"
            tsv.write_text(header + "a.mp3\tΕδώ\tΚρήτη\tprivate\n", encoding="utf8")
            self.assertEqual(common_voice(root), [Clip("a.mp3", "Εδώ", "accent-1")])
            tsv.write_text(header + "a.mp3\tΕδώ\t\tprivate\n", encoding="utf8")
            self.assertEqual(common_voice(root)[0].group, "unlabelled")
            tsv.write_text(header + "../a.mp3\tΕδώ\tx\tx\n", encoding="utf8")
            with self.assertRaises(ValueError):
                common_voice(root)
            with self.assertRaises(ValueError):
                verify(tsv, "0" * 64)

    def test_recordings_to_real_judge_with_controlled_recognizer(self):
        clips = [Clip(f"{n}.wav", f"Είπα {w}", "el") for n, w in enumerate(
            ["σπίτι", "σπίτι", "δρόμος", "δρόμος", "νερό", "βουνό", "ρόδα", "ψάρι", "γάλα"])]
        plan = design(clips, 2, paired=True)
        self.assertEqual(len(plan), 2)
        self.assertEqual(plan[0].clip.text, plan[1].clip.text)
        self.assertNotEqual(plan[0].clip.name, plan[1].clip.name)
        for case in plan:
            self.assertEqual(len(set(c.text for c in case.background)), 3)
            self.assertNotIn(case.clip.text, [c.text for c in case.background])
        signals = {c.name: np.arange(1, 200) / 400 for c in clips}
        heard = iter([plan[0].positive, plan[0].negative, ""] * 2)
        report = evaluate(plan, signals, lambda audio: next(heard))
        self.assertEqual(report["el"]["clean"]["hits"], 2)
        self.assertEqual(report["el"]["+10"]["distractor"], 2)
        self.assertEqual(report["el"]["+10"]["alarms"], 0)
        self.assertEqual(report["el"]["+5"]["silent"], 2)
        self.assertNotIn("Είπα", str(report))
        report = evaluate(plan, signals, lambda audio: plan[0].control)
        self.assertEqual(report["el"]["+5"]["alarms"], 2)
        self.assertEqual(report["el"]["+5"]["distractor"], 0)

    def test_cv_accent_groups_are_separate_and_limited(self):
        clips = [Clip(f"{group}{n}.mp3", word, group) for group in ("accent-1", "accent-2")
                 for n, word in enumerate(["σπίτι", "δρόμος", "νερό", "βουνό", "ρόδα", "ψάρι", "γάλα"])]
        plan = design(clips, 2, paired=False)
        self.assertEqual([case.clip.group for case in plan], ["accent-1"]*2 + ["accent-2"]*2)
        for case in plan:
            self.assertNotIn(case.control, [c.text for c in case.background])
            self.assertNotEqual(case.control, case.clip.text)

import unittest

import numpy as np

from voice_mix import mix


class VoiceMixTest(unittest.TestCase):
    def setUp(self):
        samples = np.arange(503)
        self.speech = np.sin(samples / 7.0)
        self.backgrounds = [np.cos(np.arange(83) / 5.0), np.sin(samples / 11.0)]

    def test_seed_controls_reproducibility(self):
        first = mix(self.speech, self.backgrounds, 8, 41)
        second = mix(self.speech, self.backgrounds, 8, 41)
        for expected, actual in zip(first, second):
            np.testing.assert_array_equal(expected, actual)
        _, different_noise = mix(self.speech, self.backgrounds, 8, 42)
        self.assertFalse(np.array_equal(first[1], different_noise))

    def test_unequal_lengths_mix_at_requested_snr_with_headroom(self):
        for snr in (-8, 0, 8):
            with self.subTest(snr=snr):
                clean, noise = mix(self.speech, self.backgrounds, snr, 41)
                for component in (clean, noise):
                    self.assertEqual(component.shape, self.speech.shape)
                    self.assertEqual(component.dtype, np.float32)
                measured = 10 * np.log10(np.mean(clean**2) / np.mean(noise**2))
                self.assertAlmostEqual(measured, snr, places=5)
                self.assertLessEqual(np.max(np.abs(clean)), 0.95)
                self.assertLessEqual(np.max(np.abs(clean + noise)), 0.95)

    def test_single_short_background_repeats(self):
        clean, noise = mix(self.speech, [np.array([1.0, -0.5, 0.25])], 6, 9)
        np.testing.assert_array_equal(noise[3:], noise[:-3])
        np.testing.assert_allclose(clean / np.max(np.abs(clean)),
                                   self.speech / np.max(np.abs(self.speech)), atol=1e-7)

    def test_full_first_background_starts_at_zero_and_repeats(self):
        background = np.array([1.0, -0.5, 0.25])
        for seed in (9, 41):
            with self.subTest(seed=seed):
                _, noise = mix(self.speech, [background], 6, seed, full_first=True)
                expected = np.resize(background, self.speech.size)
                np.testing.assert_allclose(noise / noise[0], expected)

    def test_full_first_rejects_a_background_longer_than_speech(self):
        with self.assertRaisesRegex(ValueError, "first background"):
            mix(self.speech, [np.ones(self.speech.size + 1)], 6, 9, full_first=True)

    def test_clean_condition_ignores_backgrounds(self):
        clean, noise = mix(3.0 * self.speech, [], None, 41)
        self.assertEqual(clean.dtype, np.float32)
        self.assertEqual(noise.dtype, np.float32)
        np.testing.assert_array_equal(noise, np.zeros_like(clean))
        self.assertLessEqual(np.max(np.abs(clean)), 0.95)
        np.testing.assert_allclose(clean / np.max(np.abs(clean)),
                                   self.speech / np.max(np.abs(self.speech)), atol=1e-7)

    def test_invalid_inputs_are_rejected(self):
        invalid_clips = [np.array([]), np.zeros(2), np.array([np.nan]),
                         np.array([np.inf]), np.ones((2, 1))]
        for clip in invalid_clips:
            with self.subTest(clip=clip):
                with self.assertRaises(ValueError):
                    mix(clip, [], None, 1)
                with self.assertRaises(ValueError):
                    mix(self.speech, [clip], 0, 1)
        with self.assertRaises(ValueError):
            mix(self.speech, [], 0, 1)
        with self.assertRaises(ValueError):
            mix(self.speech, self.backgrounds, np.inf, 1)
        with self.assertRaises(ValueError):
            mix(self.speech, [np.ones(3), -np.ones(3)], 0, 1)

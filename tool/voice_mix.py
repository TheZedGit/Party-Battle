"""Reproducibly mix recorded mono speech at a clip-wide SNR."""

import numpy as np


# Leave room for rounding each component and adding them in float32.
_HEADROOM = 0.95 - 2 * np.finfo(np.float32).eps


def _validate_clip(samples, name):
    clip = np.asarray(samples, dtype=np.float64)
    if clip.ndim != 1 or clip.size == 0 or not np.all(np.isfinite(clip)):
        raise ValueError(f"{name} must be a nonempty finite mono clip")
    if not np.any(clip):
        raise ValueError(f"{name} must not be silent")
    return clip


def _rms(samples):
    return np.sqrt(np.mean(np.square(samples)))


def mix(speech, backgrounds, snr_db, seed, *, full_first=False):
    """Return separate float32 clean and interference components at 16 kHz.

    Each background starts at a seeded offset, wraps as needed, and contributes
    equally by RMS over the target length. SNR is measured across the entire
    clip. A common gain keeps the clean and summed signals within headroom.
    With full_first, the first background must fit and plays from sample zero.
    """
    clean = _validate_clip(speech, "speech")
    speech_peak = np.max(np.abs(clean))
    clean = clean / speech_peak
    noise = np.zeros_like(clean)

    if snr_db is not None:
        if not np.isfinite(snr_db):
            raise ValueError("snr_db must be finite")
        if len(backgrounds) == 0:
            raise ValueError("a finite SNR requires at least one background")
        rng = np.random.default_rng(seed)
        positions = np.arange(clean.size)
        for index, background in enumerate(backgrounds):
            clip = _validate_clip(background, "background")
            offset = rng.integers(clip.size)
            if full_first and index == 0:
                if clip.size > clean.size:
                    raise ValueError("the first background must fit within speech")
                offset = 0
            segment = clip[(positions + offset) % clip.size]
            peak = np.max(np.abs(segment))
            if peak == 0:
                raise ValueError("a selected background segment is silent")
            segment = segment / peak
            noise += segment / _rms(segment)

        peak = np.max(np.abs(noise))
        if peak == 0:
            raise ValueError("the combined backgrounds are silent")
        noise /= peak
        noise /= _rms(noise)

        # Scale the quieter component down to avoid overflowing at low SNR.
        with np.errstate(under="ignore"):
            rms_ratio = np.power(10.0, -abs(float(snr_db)) / 20.0)
        if rms_ratio == 0:
            raise ValueError("snr_db is outside the representable range")
        noise *= _rms(clean)
        reference_peak = speech_peak
        if snr_db >= 0:
            noise *= rms_ratio
        else:
            clean *= rms_ratio
            with np.errstate(over="ignore"):
                reference_peak = speech_peak / rms_ratio
    else:
        reference_peak = speech_peak

    peak = max(np.max(np.abs(clean)), np.max(np.abs(clean + noise)))
    gain = min(reference_peak, _HEADROOM / peak)
    clean = (clean * gain).astype(np.float32)
    noise = (noise * gain).astype(np.float32)
    if snr_db is not None and (not np.any(clean) or not np.any(noise)):
        raise ValueError("the requested mix is outside the float32 range")
    return clean, noise

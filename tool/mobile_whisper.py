"""Feed the same 16 kHz PCM and C ABI used by both mobile hosts."""
import ctypes as ct
import os
import sys
import time

import numpy as np
from prepare_whisper import DIGEST, OUT, WEIGHTS, VAD_DIGEST, VAD_WEIGHTS, verify


def decode_result(data):
    # Both mobile bridges replace truncated UTF-8 at segment boundaries.
    return data.decode("utf8", errors="replace")


def decode_audio(source):
    import av
    resampler = av.AudioResampler(format="s16", layout="mono", rate=16000)
    samples = []
    with av.open(source) as container:
        for frame in container.decode(audio=0):
            samples.extend(f.to_ndarray().reshape(-1) for f in resampler.resample(frame))
        samples.extend(f.to_ndarray().reshape(-1) for f in resampler.resample(None))
    return np.concatenate(samples).astype(np.float32) / 32768


class MobileWhisper:
    def __init__(self, library=None):
        verify(WEIGHTS, DIGEST)
        verify(VAD_WEIGHTS, VAD_DIGEST)
        filename = {"win32": "libparty_whisper.dll", "darwin": "libparty_whisper.dylib"}.get(
            sys.platform, "libparty_whisper.so")
        self.lib = ct.CDLL(str(library or OUT / "host" / filename))
        for name, result, *args in [
            ("pb_prepare", ct.c_bool, ct.c_char_p),
            ("pb_begin", None, ct.c_int64),
            ("pb_stop", None, ct.c_int64),
            ("pb_feed", None, ct.c_int64, ct.POINTER(ct.c_float), ct.c_int),
            ("pb_poll", ct.c_char_p, ct.c_int64),
            ("pb_idle", ct.c_bool, ct.c_int64),
        ]:
            function = getattr(self.lib, name)
            function.argtypes, function.restype = args, result
        if not self.lib.pb_prepare(os.fsencode(WEIGHTS)):
            raise RuntimeError("Model initialization failed")
        self.generation = 0

    def __call__(self, signal):
        self.generation += 1
        session = self.generation
        lib = self.lib
        # A short pause closes the final utterance as on the microphone.
        clip = np.ascontiguousarray(np.pad(signal, (0, 9600)), dtype=np.float32)
        lib.pb_begin(session)
        parts = []
        try:
            for start in range(0, len(clip), 1600):
                chunk = clip[start:start + 1600]
                lib.pb_feed(session, chunk.ctypes.data_as(ct.POINTER(ct.c_float)), len(chunk))
            end = time.monotonic() + 120
            while not lib.pb_idle(session):
                result = lib.pb_poll(session)
                if result:
                    parts.append(decode_result(result))
                elif time.monotonic() > end:
                    raise TimeoutError("Inference timeout")
                else:
                    time.sleep(.01)
            return " ".join(parts)
        finally:
            lib.pb_stop(session)

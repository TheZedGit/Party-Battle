#pragma once

#include <algorithm>

namespace pb_voice {

constexpr int frame_samples = 512; // Silero v5.1.2 at 16 kHz.

inline bool has_speech(const float *probs, int n_probs, int n_samples) {
    if (!probs || n_samples <= 0) return false;
    n_probs = std::min(n_probs, 1 + (n_samples - 1) / frame_samples);
    for (int i = 1; i < n_probs; ++i) {
        if (probs[i - 1] >= 0.5f && probs[i] >= 0.5f) return true;
    }
    return false;
}

} // namespace pb_voice

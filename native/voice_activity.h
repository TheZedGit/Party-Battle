#pragma once

#include <algorithm>

namespace pb_voice {

constexpr int frame_samples = 512; // Silero v5.1.2 at 16 kHz.
constexpr int context_samples = 4000; // 250 ms on either side.

struct Window {
    int start;
    int end;
};

inline Window speech_window(const float *probs, int n_probs, int n_samples) {
    if (!probs || n_samples <= 0) return {0, 0};
    // The final probability may describe a partially padded frame.
    n_probs = std::min(n_probs, 1 + (n_samples - 1) / frame_samples);
    int first = n_probs;
    int last = -1;
    bool sustained = false;
    for (int i = 0; i < n_probs; ++i) {
        if (!(probs[i] >= 0.5f)) continue;
        sustained |= last == i - 1 && last >= 0;
        first = std::min(first, i);
        last = i;
    }
    if (!sustained) return {0, 0};
    // Keep quieter edges and every pause within the utterance.
    return {
        std::max(0, first * frame_samples - context_samples),
        std::min(n_samples, (last + 1) * frame_samples + context_samples),
    };
}

} // namespace pb_voice

#pragma once

#include <algorithm>
#include <array>
#include <cmath>
#include <complex>
#include <cstddef>
#include <vector>

namespace pb_noise_detail {

constexpr int frame_size = 512;
constexpr int hop_size = frame_size / 2;
constexpr float pi = 3.14159265358979323846f;
using Spectrum = std::array<std::complex<float>, frame_size>;

inline void transform(Spectrum& bins, bool inverse) {
    for (int i = 1, j = 0; i < frame_size; ++i) {
        int bit = frame_size >> 1;
        for (; (j & bit) != 0; bit >>= 1) j ^= bit;
        j ^= bit;
        if (i < j) std::swap(bins[i], bins[j]);
    }

    for (int width = 2; width <= frame_size; width *= 2) {
        const float angle = (inverse ? 2.0f : -2.0f) * pi / width;
        const std::complex<float> step(std::cos(angle), std::sin(angle));
        for (int base = 0; base < frame_size; base += width) {
            std::complex<float> phase(1.0f, 0.0f);
            for (int i = 0; i < width / 2; ++i) {
                const auto even = bins[base + i];
                const auto odd = phase * bins[base + i + width / 2];
                bins[base + i] = even + odd;
                bins[base + i + width / 2] = even - odd;
                phase *= step;
            }
        }
    }
    if (inverse) {
        for (auto& bin : bins) bin /= frame_size;
    }
}

inline float bounded_sample(float value) {
    return std::isfinite(value) ? std::clamp(value, -1.0f, 1.0f) : 0.0f;
}

} // namespace pb_noise_detail

// Each probability describes a consecutive 512-sample Silero window.
inline void pb_suppress_noise(std::vector<float>& samples, const float* speech_probs, int n_probs) {
    using namespace pb_noise_detail;
    for (float& sample : samples) sample = bounded_sample(sample);
    if (!speech_probs || n_probs < 3 || samples.size() < 3 * frame_size) return;

    const auto length = static_cast<std::ptrdiff_t>(samples.size());
    std::array<float, frame_size> window{};
    for (int i = 0; i < frame_size; ++i) {
        window[i] = 0.5f - 0.5f * std::cos(2.0f * pi * i / frame_size);
    }
    const auto probability = [&](std::ptrdiff_t bin) {
        if (bin >= n_probs || !std::isfinite(speech_probs[bin])) return 1.0f;
        return std::clamp(speech_probs[bin], 0.0f, 1.0f);
    };
    const auto analysis = [&](std::ptrdiff_t start) {
        Spectrum bins;
        for (int i = 0; i < frame_size; ++i) {
            const auto index = start + i;
            bins[i] = index >= 0 && index < length ? samples[index] * window[i] : 0.0f;
        }
        return bins;
    };

    std::array<float, frame_size / 2 + 1> noise_power{};
    decltype(noise_power) previous{};
    double similarity = 0;
    int noise_frames = 0;
    // Estimate noise from non-overlapping frames that match the VAD windows.
    for (std::ptrdiff_t start = 0; start + frame_size <= length; start += frame_size) {
        if (probability(start / frame_size) > 0.15f) continue;
        auto bins = analysis(start);
        float energy = 0.0f;
        for (const auto& bin : bins) energy += std::norm(bin);
        if (energy <= 1e-10f) continue;
        transform(bins, false);
        // Compare both spectral shape and level across non-speech windows.
        // Overlapping voices and brief clicks are unreliable noise estimates.
        double dot = 0, power_sum = 0;
        for (std::size_t k = 0; k < noise_power.size(); ++k) {
            const float power = std::norm(bins[k]);
            noise_power[k] += power;
            dot += std::sqrt(power * previous[k]);
            power_sum += power + previous[k];
            previous[k] = power;
        }
        if (noise_frames && power_sum > 0) similarity += 2 * dot / power_sum;
        ++noise_frames;
    }
    if (noise_frames < 6 || similarity < 0.90 * (noise_frames - 1)) return;
    for (float& power : noise_power) power /= noise_frames;

    std::vector<float> output(samples.size());
    for (std::ptrdiff_t start = -hop_size; start < length; start += hop_size) {
        const auto first_bin = std::max<std::ptrdiff_t>(0, start) / frame_size;
        const auto last_bin = std::min(length - 1, start + frame_size - 1) / frame_size;
        const float speech = std::max(probability(first_bin), probability(last_bin));
        // Keep attenuation modest in frames where speech may be present.
        const float protection = std::clamp((speech - 0.15f) / 0.35f, 0.0f, 1.0f);
        const float floor = 0.20f + 0.65f * protection;
        auto bins = analysis(start);
        transform(bins, false);
        for (std::size_t k = 0; k < noise_power.size(); ++k) {
            const float gain = std::max(floor, 1.0f - noise_power[k] / (std::norm(bins[k]) + 1e-12f));
            bins[k] *= gain;
            if (k > 0 && k < frame_size / 2) bins[frame_size - k] *= gain;
        }
        transform(bins, true);
        for (int i = 0; i < frame_size; ++i) {
            const auto index = start + i;
            if (index >= 0 && index < length) output[index] += bins[i].real() * window[i];
        }
    }
    for (std::size_t i = 0; i < output.size(); ++i) {
        const int phase = static_cast<int>(i % hop_size);
        const float left = window[phase];
        const float right = window[phase + hop_size];
        samples[i] = bounded_sample(output[i] / (left * left + right * right));
    }
}

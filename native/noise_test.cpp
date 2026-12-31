#include "noise_suppression.h"

#include <cmath>
#include <cstdlib>
#include <iostream>
#include <limits>

namespace {

constexpr int block = 512;
constexpr double two_pi = 6.283185307179586;

void check(bool passed, const char* message) {
    if (passed) return;
    std::cerr << message << '\n';
    std::exit(EXIT_FAILURE);
}

float tone(int sample, int bin) {
    return static_cast<float>(std::sin(two_pi * bin * sample / block));
}

double amplitude(const std::vector<float>& audio, int begin, int end, int bin) {
    double cosine = 0.0;
    double sine = 0.0;
    for (int i = begin; i < end; ++i) {
        const double phase = two_pi * bin * i / block;
        cosine += audio[i] * std::cos(phase);
        sine += audio[i] * std::sin(phase);
    }
    return 2.0 * std::hypot(cosine, sine) / (end - begin);
}

void bypass_without_noise_profile() {
    const std::vector<float> probs(8, 0.0f);
    std::vector<float> silence(8 * block);
    pb_suppress_noise(silence, probs.data(), static_cast<int>(probs.size()));
    check(silence == std::vector<float>(8 * block), "Silence must stay silent");

    std::vector<float> audio(137, 0.04f);
    const auto short_clip = audio;
    pb_suppress_noise(audio, probs.data(), static_cast<int>(probs.size()));
    check(audio == short_clip, "A short clip must pass through unchanged");

    audio.resize(8 * block);
    for (int i = 4 * block; i < 8 * block; ++i) audio[i] = 0.004f * tone(i, 8);
    auto speech_probs = probs;
    std::fill(speech_probs.begin() + 4, speech_probs.end(), 0.95f);
    const auto quiet_speech = audio;
    pb_suppress_noise(audio, speech_probs.data(), static_cast<int>(speech_probs.size()));
    check(audio == quiet_speech, "Zero padding must never supply a noise profile");

    std::fill(speech_probs.begin(), speech_probs.end(), 0.95f);
    pb_suppress_noise(audio, speech_probs.data(), static_cast<int>(speech_probs.size()));
    check(audio == quiet_speech, "Speech-only clips must pass through unchanged");
    pb_suppress_noise(audio, nullptr, 0);
    check(audio == quiet_speech, "Missing VAD data must leave valid PCM unchanged");
}

void bypass_changing_background() {
    std::vector<float> audio(16 * block);
    std::vector<float> probs(16, 0.02f);
    for (int i = 0; i < 16 * block; ++i) {
        audio[i] = 0.02f * tone(i, 8 + (i / block) * 3);
    }
    const auto original = audio;
    pb_suppress_noise(audio, probs.data(), static_cast<int>(probs.size()));
    check(audio == original, "Changing spectral content is not a stationary noise profile");
}

void finite_pcm_bounds() {
    std::vector<float> audio(8 * block + 17);
    std::vector<float> probs(9, 0.01f);
    for (int i = 0; i < static_cast<int>(audio.size()); ++i) {
        audio[i] = 1.1f * tone(i, 83);
    }
    audio.front() = std::numeric_limits<float>::quiet_NaN();
    audio.back() = std::numeric_limits<float>::infinity();
    const auto size = audio.size();
    pb_suppress_noise(audio, probs.data(), static_cast<int>(probs.size()));
    check(audio.size() == size, "The suppressor must preserve buffer length");
    for (float sample : audio) {
        check(std::isfinite(sample) && std::abs(sample) <= 1.0f,
              "Suppressed samples must remain finite and bounded");
    }
}

void suppress_stationary_noise_without_losing_quiet_speech() {
    constexpr int speech_start = 8 * block;
    constexpr int speech_end = 24 * block;
    constexpr int sample_count = 32 * block;
    constexpr int voice_bin = 8;
    constexpr int noise_bin = 92;
    std::vector<float> audio(sample_count);
    std::vector<float> probs(sample_count / block, 0.01f);
    std::fill(probs.begin() + 8, probs.begin() + 24, 0.95f);
    for (int i = 0; i < sample_count; ++i) {
        audio[i] = 0.03f * tone(i, noise_bin);
        if (i >= speech_start && i < speech_end) {
            audio[i] += 0.008f * tone(i, voice_bin) + 0.004f * tone(i, 2 * voice_bin);
        }
    }
    const auto original = audio;
    pb_suppress_noise(audio, probs.data(), static_cast<int>(probs.size()));
    const auto ratio = [&](int begin, int end, int bin) {
        return amplitude(audio, begin, end, bin) / amplitude(original, begin, end, bin);
    };
    check(ratio(block, speech_start - block, noise_bin) < 0.83,
          "Noise-only frames must attenuate the stationary tone");
    check(ratio(speech_start + block, speech_end - block, noise_bin) < 0.94,
          "Speech frames must attenuate noise outside the speech band");
    check(ratio(block, speech_start - block, noise_bin) > 0.79,
          "Avoid aggressive suppression that removes speech context");
    for (int bin : {voice_bin, 2 * voice_bin}) {
        const double voice_gain = ratio(speech_start + block, speech_end - block, bin);
        check(voice_gain > 0.95 && voice_gain < 1.05, "Quiet voiced harmonics must survive");
    }
}

} // namespace

int main() {
    bypass_without_noise_profile();
    bypass_changing_background();
    finite_pcm_bounds();
    suppress_stationary_noise_without_losing_quiet_speech();
}

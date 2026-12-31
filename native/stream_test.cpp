#include "pb_whisper.h"
#include "voice_activity.h"
#include <algorithm>
#include <chrono>
#include <cstdio>
#include <limits>
#include <string>
#include <thread>
#include <vector>

#define CHECK(x) if (!(x)) {std::fprintf(stderr, "Failed at %d\n", __LINE__);return 1;}

int test_speech_window() {
    using pb_voice::frame_samples;
    using pb_voice::speech_window;
    std::vector<float> probs(48);
    const int size = 48 * frame_samples - 17;
    CHECK(speech_window(nullptr, 48, size).end == 0);
    CHECK(speech_window(probs.data(), 48, 0).end == 0);
    CHECK(speech_window(probs.data(), 48, size).end == 0);
    probs[10] = 0.9f;
    probs[11] = std::numeric_limits<float>::quiet_NaN();
    CHECK(speech_window(probs.data(), 48, size).end == 0);
    probs[11] = 0.6f;
    probs[28] = probs[29] = 0.8f;
    auto window = speech_window(probs.data(), 48, size);
    CHECK(window.start == 10 * frame_samples - 4000);
    CHECK(window.end == 30 * frame_samples + 4000);
    probs[0] = probs[1] = probs[46] = probs[47] = 0.8f;
    window = speech_window(probs.data(), 48, size);
    CHECK(window.start == 0 && window.end == size);
    return 0;
}

int main(int argc, char **argv) {
    CHECK(test_speech_window() == 0);
    CHECK(argc==2);
    CHECK(!pb_prepare(nullptr));
    CHECK(!pb_prepare("missing-voice-model.bin"));
    const std::string model_path(argv[1]);
    const auto separator = model_path.find_last_of("/\\");
    const auto directory = separator == std::string::npos ? std::string{} : model_path.substr(0, separator + 1);
    CHECK(!pb_prepare((directory + "missing-voice-model.bin").c_str()));
    CHECK(pb_prepare(argv[1]));
    CHECK(pb_prepare(argv[1]));
    std::vector<float> samples(16000);
    pb_begin(1);
    CHECK(pb_signal(1)==0);
    pb_feed(1, samples.data(), samples.size());
    CHECK(pb_signal(1)==1);
    CHECK(pb_idle(1) && !pb_poll(1));
    // Sustained constant microphone input passes the capture energy gate.
    // Exercise several real Silero jobs and verify that none returns text.
    std::fill(samples.begin(),samples.end(),0.05f);
    for (int i = 0; i < 13; ++i) pb_feed(1, samples.data(), samples.size());
    CHECK(pb_signal(1)==2);
    std::fill(samples.begin(),samples.end(),0.0f);
    pb_feed(1, samples.data(), samples.size());
    const auto deadline = std::chrono::steady_clock::now() + std::chrono::seconds(15);
    while (!pb_idle(1) && std::chrono::steady_clock::now() < deadline) {
        CHECK(!pb_poll(1));
        std::this_thread::sleep_for(std::chrono::milliseconds(10));
    }
    CHECK(pb_idle(1) && !pb_poll(1));

    std::fill(samples.begin(),samples.end(),0.05f);
    pb_feed(1, samples.data(), samples.size());
    CHECK(pb_signal(1)==2);
    CHECK(!pb_idle(1));
    std::fill(samples.begin(),samples.end(),0.0f);
    pb_feed(1,samples.data(),samples.size());
    pb_stop(1);
    pb_begin(2);
    pb_stop(1);
    std::fill(samples.begin(),samples.end(),0.05f);
    pb_feed(1,samples.data(),samples.size());
    CHECK(pb_signal(1)==0 && pb_signal(2)==0);
    CHECK(pb_idle(2) && !pb_poll(2) && !pb_poll(1));
    pb_stop(2);
    return 0;
}

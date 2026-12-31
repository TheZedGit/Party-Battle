#include <algorithm>
#include "pb_whisper.h"
#include <vector>
#include <cstdio>
#define CHECK(x) if (!(x)) {std::fprintf(stderr, "Failed at %d\n", __LINE__);return 1;}
int main(int argc, char **argv) {
    CHECK(argc==2);
    CHECK(!pb_prepare(nullptr));
    CHECK(!pb_prepare("missing-voice-model.bin"));
    CHECK(pb_prepare(argv[1]));
    CHECK(pb_prepare(argv[1]));
    std::vector<float> samples(16000);
    pb_begin(1);
    CHECK(pb_signal(1)==0);
    pb_feed(1, samples.data(), samples.size());
    CHECK(pb_signal(1)==1);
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

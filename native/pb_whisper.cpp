#include "pb_whisper.h"
#include "whisper.h"
#include <algorithm>
#include <atomic>
#include <cmath>
#include <condition_variable>
#include <deque>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

namespace {
using Samples = std::vector<float>;
constexpr int frame = 320; // 20 ms, 16 kHz
constexpr int pauseFrames = 24;
constexpr int maxSamples = 16000 * 6;

struct Engine {
    std::mutex loadLock, lock;
    std::condition_variable ready;
    whisper_context *model = nullptr;
    std::string loaded;
    std::atomic<int64_t> active{0};
    int64_t processing = 0;
    bool exiting = false;
    Samples buffer;
    int signal = 0;
    int tail = 0, voiced = 0;
    std::deque<Samples> pending;
    std::deque<std::string> results;
    std::thread worker;

    ~Engine() {
        {
            std::lock_guard<std::mutex> guard(lock);
            active = 0;
            exiting = true;
        }
        ready.notify_one();
        if (worker.joinable()) worker.join();
        if (model) whisper_free(model);
    }

    void reset(int64_t id) {
        active = id;
        signal = 0;
        pending.clear();
        results.clear();
        buffer.clear();
        tail = voiced = 0;
    }

    void onFrame() {
        float energy = 0;
        for (auto it = buffer.end() - frame; it != buffer.end(); ++it) energy += *it * *it;
        if (energy > frame * 0.003f * 0.003f) {
            tail = 0;
            if (++voiced >= 5) signal = 2;
        } else if (!voiced) {
            // Keep a short lead-in for soft consonants.
            if (buffer.size() > 8 * frame) buffer.erase(buffer.begin(), buffer.begin() + frame);
            return;
        } else {
            ++tail;
        }
        if (tail < pauseFrames && buffer.size() < maxSamples) return;
        if (voiced >= 5) {
            // A slow device must not accumulate unbounded audio.
            if (pending.size() >= 2) pending.pop_front();
            pending.push_back(std::move(buffer));
            ready.notify_one();
        }
        buffer.clear();
        tail = voiced = 0;
    }

    std::string decode(Samples &samples, int64_t id) {
        auto params = whisper_full_default_params(WHISPER_SAMPLING_GREEDY);
        params.language = "el";
        params.n_threads = 4;
        params.no_context = true;
        params.single_segment = true;
        params.no_timestamps = true;
        params.print_realtime = params.print_progress = params.print_timestamps = false;
        params.suppress_nst = true;
        params.temperature_inc = 0;
        params.greedy.best_of = 1;
        params.max_tokens = 80;
        // Encode 10.24 seconds for input windows capped at six seconds.
        params.audio_ctx = 512;
        struct Job { Engine *engine; int64_t id; } job{this, id};
        params.abort_callback_user_data = &job;
        params.abort_callback = [](void *p) {
            auto &job = *static_cast<Job *>(p);
            return job.engine->active.load() != job.id;
        };
        if (whisper_full(model, params, samples.data(), static_cast<int>(samples.size())) != 0)
            return {};
        std::string text;
        for (int i = 0; i < whisper_full_n_segments(model); ++i) {
            if (whisper_full_get_segment_no_speech_prob(model, i) < 0.6f)
                text += whisper_full_get_segment_text(model, i);
        }
        return text;
    }

    void run() {
        std::unique_lock<std::mutex> guard(lock);
        for (;;) {
            ready.wait(guard, [&]{ return exiting || !pending.empty(); });
            if (exiting) return;
            processing = active.load();
            Samples samples = std::move(pending.front());
            pending.pop_front();
            guard.unlock();
            auto text = decode(samples, processing);
            guard.lock();
            if (processing == active && !text.empty()) {
                if (results.size() >= 8) results.pop_front();
                results.push_back(std::move(text));
            }
            processing = 0;
        }
    }
};
Engine engine;
}

bool pb_prepare(const char *path) {
    if (!path || !*path) return false;
    std::lock_guard<std::mutex> guard(engine.loadLock);
    if (engine.model) return engine.loaded == path;
    whisper_log_set([](ggml_log_level, const char *, void *) {}, nullptr);
    auto params = whisper_context_default_params();
    params.use_gpu = false;
    engine.model = whisper_init_from_file_with_params(path, params);
    if (!engine.model) return false;
    engine.loaded = path;
    engine.worker = std::thread(&Engine::run, &engine);
    return true;
}

void pb_begin(int64_t id) {
    if (id <= 0) return;
    std::lock_guard<std::mutex> guard(engine.lock);
    engine.reset(id);
}

void pb_feed(int64_t id, const float *pcm, int count) {
    if (!pcm || id <= 0 || count <= 0) return;
    std::lock_guard<std::mutex> guard(engine.lock);
    if (id != engine.active) return;
    if (!engine.signal) engine.signal = 1;
    for (int i = 0; i < count; ++i) {
        engine.buffer.push_back(std::isfinite(pcm[i]) ? std::clamp(pcm[i], -1.f, 1.f) : 0.f);
        if (engine.buffer.size() % frame == 0) engine.onFrame();
    }
}

const char *pb_poll(int64_t id) {
    thread_local std::string value;
    std::lock_guard<std::mutex> guard(engine.lock);
    value.clear();
    if (id <= 0 || id != engine.active || engine.results.empty()) return nullptr;
    value = std::move(engine.results.front());
    engine.results.pop_front();
    return value.c_str();
}

// Per-session high water mark: no samples, quiet PCM, or enough energy to decode.
int pb_signal(int64_t id) {
    std::lock_guard<std::mutex> guard(engine.lock);
    return id > 0 && id == engine.active ? engine.signal : 0;
}

bool pb_idle(int64_t id) {
    std::lock_guard<std::mutex> guard(engine.lock);
    return id > 0 && id == engine.active && engine.processing != id && !engine.voiced &&
           engine.pending.empty() && engine.results.empty();
}

void pb_stop(int64_t id) {
    std::lock_guard<std::mutex> guard(engine.lock);
    if (id == engine.active) engine.reset(0);
}

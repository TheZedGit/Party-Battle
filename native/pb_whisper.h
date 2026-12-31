#pragma once
#include <stdbool.h>
#include <stdint.h>
#ifdef _WIN32
#define PB_API __declspec(dllexport)
#else
#define PB_API __attribute__((visibility("default")))
#endif
#ifdef __cplusplus
extern "C" {
#endif
PB_API bool pb_prepare(const char *model_path);
PB_API void pb_begin(int64_t generation);
PB_API void pb_feed(int64_t generation, const float *pcm, int count);
PB_API const char *pb_poll(int64_t generation);
PB_API void pb_stop(int64_t generation);
PB_API int pb_signal(int64_t generation);
PB_API bool pb_idle(int64_t generation);
#ifdef __cplusplus
}
#endif

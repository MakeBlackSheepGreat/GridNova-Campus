// Needle 的 JNI 桥。
//
// ## 为什么用 JNI 而不是 Dart FFI
//
// Needle 只发**静态库**（libneedle.a），不是 .so。静态库在打包时会被
// 链进最终的可执行文件，运行时不存在一个可以 dlopen 的 .so 路径，
// 所以 Dart 的 DynamicLibrary.open() 找不到它。
//
// 解法是自己写一个 .so：把 libneedle.a 链进来，导出几个 JNI 函数，
// Flutter 侧用 MethodChannel 调用。代价是多一层 Java 转发，收益是
// 不用碰 Dart FFI 的符号解析。

#include <jni.h>
#include <android/log.h>
#include <cstring>
#include <string>
#include <vector>
#include <mutex>

#include "needle.h"

#define LOG_TAG "NeedleJNI"
#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, LOG_TAG, __VA_ARGS__)
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, LOG_TAG, __VA_ARGS__)

namespace {

// Needle 的 C API 是进程全局的单会话，所以这里也要串行化。
std::mutex g_mutex;
bool g_loaded = false;

std::string jstr(JNIEnv* env, jstring s) {
  if (s == nullptr) return {};
  const char* c = env->GetStringUTFChars(s, nullptr);
  std::string out(c == nullptr ? "" : c);
  if (c != nullptr) env->ReleaseStringUTFChars(s, c);
  return out;
}

jstring toJstr(JNIEnv* env, const std::string& s) {
  return env->NewStringUTF(s.c_str());
}

}  // namespace

extern "C" {

JNIEXPORT jint JNICALL
Java_cn_gridnova_campus_NeedleBridge_nativeLoad(
    JNIEnv* env, jclass, jbyteArray cact) {
  std::lock_guard<std::mutex> lock(g_mutex);
  if (cact == nullptr) return -1;

  const jsize n = env->GetArrayLength(cact);
  std::vector<unsigned char> buf(static_cast<size_t>(n));
  env->GetByteArrayRegion(cact, 0, n, reinterpret_cast<jbyte*>(buf.data()));

  const int rc = needle_load(buf.data(), static_cast<unsigned long long>(n));
  if (rc < 0) {
    LOGE("needle_load 失败: %d", rc);
    return rc;
  }
  g_loaded = true;
  LOGI("needle_load 成功，模型 %d 字节", n);
  return rc;
}

JNIEXPORT jint JNICALL
Java_cn_gridnova_campus_NeedleBridge_nativeInit(
    JNIEnv* env, jclass, jstring systemPrompt, jstring toolsJson) {
  std::lock_guard<std::mutex> lock(g_mutex);
  if (!g_loaded) return -1;

  const std::string sys = jstr(env, systemPrompt);
  const std::string tools = jstr(env, toolsJson);

  const int rc = needle_init(
      sys.empty() ? nullptr : sys.c_str(),
      tools.empty() ? nullptr : tools.c_str(),
      nullptr);

  // needle_init 成功时返回的是「缓存的 prefix token 数」，可能是正数，
  // 只有负数才是失败。
  if (rc < 0) {
    LOGE("needle_init 失败: %d", rc);
    return rc;
  }
  LOGI("needle_init 成功，prefix tokens=%d", rc);
  return rc;
}

JNIEXPORT jstring JNICALL
Java_cn_gridnova_campus_NeedleBridge_nativeComplete(
    JNIEnv* env, jclass, jstring input, jint maxTokens) {
  std::lock_guard<std::mutex> lock(g_mutex);
  if (!g_loaded) return toJstr(env, "{\"error\":\"not loaded\"}");

  const std::string q = jstr(env, input);

  // 输出缓冲给足：Needle 的回复是 JSON，一般几百字节，
  // 留 8KB 足够，也避免大 buffer 撑爆栈。
  constexpr int kCap = 8192;
  std::vector<char> out(kCap, 0);

  const int rc = needle_complete(
      q.c_str(),
      maxTokens > 0 ? maxTokens : 256,
      out.data(),
      kCap);

  // needle_complete 返回生成的 token 数，同样只有负数才是失败。
  if (rc < 0) {
    LOGE("needle_complete 失败: %d", rc);
    return toJstr(env, "{\"error\":\"complete failed\"}");
  }
  return toJstr(env, std::string(out.data()));
}

JNIEXPORT void JNICALL
Java_cn_gridnova_campus_NeedleBridge_nativeReset(JNIEnv*, jclass) {
  std::lock_guard<std::mutex> lock(g_mutex);
  needle_reset();
}

}  // extern "C"

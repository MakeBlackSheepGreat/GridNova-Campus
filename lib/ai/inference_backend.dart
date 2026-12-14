/// 正式版使用本地规则。实验构建在独立目录中替换此适配器。
abstract class InferenceBackend {
  static const supported = false;
  static Future<InferenceBackend> load(String path) async =>
      throw UnsupportedError('当前构建未启用 GGUF');

  Future<String> send(String systemPrompt, String message);
  Future<void> dispose();
}

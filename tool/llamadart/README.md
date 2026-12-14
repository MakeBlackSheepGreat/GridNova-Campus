# Android ARM64 本地推理实验构建

运行 `python tool/llamadart/prepare.py`，进入输出的临时目录，执行 `flutter pub get` 和 `flutter build apk --debug --target-platform android-arm64`。脚本复制当前工作区的已跟踪应用源码，在副本中启用 `llamadart 0.26.2` 和 CPU 后端。若本地有 `third_party/llamadart_native/android-arm64`，会优先使用该目录，否则由构建钩子下载原生库。

实验构建可在「AI 工具」中手动下载模型并切换引擎。正式构建保留规则解析，跳过模型下载和原生推理库。

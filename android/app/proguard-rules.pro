# Flutter 引擎与插件用反射，不能被裁剪
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# flutter_secure_storage 用到 Android Keystore
-keep class com.it_nomads.fluttersecurestorage.** { *; }

# 保留注解信息
-keepattributes *Annotation*
-keepattributes Signature
-keepattributes InnerClasses

# Flutter 引擎引用了 Play Core 的延迟组件（deferred components），
# 但本工程没有引入 com.google.android.play:core 依赖。
# R8 找不到这些类会直接失败，所以显式忽略。
#
# 这不会影响功能：deferred components 只在 Google Play 分模块下发时用到，
# 我们不分模块，相关代码永远不会执行。
-dontwarn com.google.android.play.core.**
-dontwarn io.flutter.embedding.engine.deferredcomponents.**
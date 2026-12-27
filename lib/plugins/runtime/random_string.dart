/// 受限通用随机串生成。
///
/// 字符集固定为 62 个 ASCII 字母数字字符，插件不能传入自定义字符集；
/// 随机源固定为 `Random.secure()`，长度由调用方限定在 [kRandomStringMinLength]
/// 到 [kRandomStringMaxLength] 之间。生成结果只通过调用方显式指定的变量名
/// 离开本模块，本模块不写日志、不落盘。
library;

import 'dart:math';

/// 唯一允许的字符集：`0-9`、`A-Z`、`a-z`，共 62 个字符。
const String kRandomStringCharset =
    '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz';

/// 允许的最小长度。
const int kRandomStringMinLength = 1;

/// 允许的最大长度。
const int kRandomStringMaxLength = 256;

/// 未声明 `length` 时的默认长度，对齐 CAS 口令盐的 64 位字母数字前缀。
const int kRandomStringDefaultLength = 64;

bool isRandomStringLengthSupported(int length) =>
    length >= kRandomStringMinLength && length <= kRandomStringMaxLength;

/// 按固定字符集生成 [length] 位随机串。
///
/// [random] 仅用于测试注入可复现的随机源，生产路径不传该参数即使用
/// `Random.secure()`。[length] 越界时抛 [ArgumentError]，调用方应在解析期
/// 就完成范围校验。
String generateRandomString({required int length, Random? random}) {
  if (!isRandomStringLengthSupported(length)) {
    throw ArgumentError.value(
      length,
      'length',
      'random_string 长度须为 $kRandomStringMinLength..$kRandomStringMaxLength',
    );
  }
  final rnd = random ?? Random.secure();
  final buffer = StringBuffer();
  for (var i = 0; i < length; i++) {
    buffer.write(
      kRandomStringCharset[rnd.nextInt(kRandomStringCharset.length)],
    );
  }
  return buffer.toString();
}

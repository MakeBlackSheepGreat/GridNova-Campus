/// 插件 SDK 命令行实现；输出不包含私钥种子或签名材料。
library;

import 'dart:io';

import 'plugin_package.dart';
import 'plugin_signing.dart';

Future<int> runPluginSdkCli(
  List<String> args, {
  StringSink? out,
  StringSink? err,
}) async {
  final stdout = out ?? const _StdoutSink();
  final stderr = err ?? const _StderrSink();
  try {
    if (args.isEmpty) return _usage(stderr);
    switch (args.first) {
      case 'keygen':
        return await _keygen(args.sublist(1), stdout, stderr);
      case 'validate':
        if (args.length != 2) return _usage(stderr);
        final package = await PluginPackage.fromDirectory(Directory(args[1]));
        stdout.writeln(
          'VALID plugin=${package.pluginId} version=${package.version} digest=${package.digest}',
        );
        return 0;
      case 'pack':
        return await _pack(args.sublist(1), stdout, stderr);
      case 'verify':
        return await _verify(args.sublist(1), stdout, stderr);
      case 'help':
      case '--help':
      case '-h':
        stdout.writeln(_helpText);
        return 0;
      default:
        stderr.writeln('未知命令: ${args.first}');
        return _usage(stderr);
    }
  } on PluginSdkException catch (failure) {
    stderr.writeln('ERROR ${failure.code}: ${failure.message}');
    return 2;
  } on FileSystemException catch (failure) {
    stderr.writeln('ERROR IO: ${failure.message}');
    return 2;
  }
}

const String _helpText = '''
gridnova-plugin-sdk
  keygen --out <directory>
  validate <plugin-directory>
  pack <plugin-directory> --key <private-key.json> --out <artifact.gnplugin> [--signature <file>]
  verify <artifact.gnplugin> --signature <sig.json> --publisher <publisher.json>
''';

int _usage(StringSink err) {
  err.writeln(_helpText.trim());
  return 64;
}

Future<int> _keygen(List<String> args, StringSink out, StringSink err) async {
  final set = _parseFlags(args, const {'--out'});
  final dirPath = set['--out'];
  if (dirPath == null || set.length != 1) return _usage(err);
  final directory = Directory(dirPath);
  if (await directory.exists()) {
    throw const PluginSdkException('CLI_OUTPUT_EXISTS', '密钥输出目录已存在；请指定新目录保护私钥');
  }
  await directory.create(recursive: true);
  final pair = await PublisherKeyPair.generate();
  final privateFile = File(
    '${directory.path}${Platform.pathSeparator}signing-key.json',
  );
  final publicFile = File(
    '${directory.path}${Platform.pathSeparator}publisher.json',
  );
  await privateFile.writeAsString(await pair.toPrivateJson(), flush: true);
  await publicFile.writeAsString(pair.publicKey.toJson(), flush: true);
  out.writeln(
    'KEYGEN keyId=${pair.keyId} private=${privateFile.path} publisher=${publicFile.path}',
  );
  return 0;
}

Future<int> _pack(List<String> args, StringSink out, StringSink err) async {
  if (args.isEmpty || args.first.startsWith('--')) return _usage(err);
  final source = Directory(args.first);
  final flags = _parseFlags(args.sublist(1), const {
    '--key',
    '--out',
    '--signature',
  });
  final keyPath = flags['--key'];
  final artifactPath = flags['--out'];
  if (keyPath == null || artifactPath == null) return _usage(err);
  final package = await PluginPackage.fromDirectory(source);
  final keyPair = await PublisherKeyPair.fromPrivateJson(
    await File(keyPath).readAsString(),
  );
  final signature = await keyPair.sign(package);
  final artifactFile = File(artifactPath);
  await artifactFile.parent.create(recursive: true);
  await artifactFile.writeAsBytes(package.bytes, flush: true);
  final signatureFile = File(flags['--signature'] ?? '$artifactPath.sig.json');
  await signatureFile.parent.create(recursive: true);
  await signatureFile.writeAsString(signature.toJson(), flush: true);
  out.writeln(
    'PACKED plugin=${package.pluginId} version=${package.version} digest=${package.digest} artifact=${artifactFile.path} signature=${signatureFile.path}',
  );
  return 0;
}

Future<int> _verify(List<String> args, StringSink out, StringSink err) async {
  if (args.isEmpty || args.first.startsWith('--')) return _usage(err);
  final flags = _parseFlags(args.sublist(1), const {
    '--signature',
    '--publisher',
  });
  final signaturePath = flags['--signature'];
  final publisherPath = flags['--publisher'];
  if (signaturePath == null || publisherPath == null) return _usage(err);
  final package = PluginPackage.fromArtifactJson(
    await File(args.first).readAsString(),
  );
  final signature = PluginSignature.parse(
    await File(signaturePath).readAsString(),
  );
  final publisher = await PublisherPublicKey.fromJson(
    await File(publisherPath).readAsString(),
  );
  await signature.verify(package, publisher);
  out.writeln(
    'VERIFIED plugin=${package.pluginId} version=${package.version} keyId=${publisher.keyId} digest=${package.digest}',
  );
  return 0;
}

Map<String, String> _parseFlags(List<String> args, Set<String> allowed) {
  final result = <String, String>{};
  for (var i = 0; i < args.length; i++) {
    final flag = args[i];
    if (!allowed.contains(flag) ||
        i + 1 >= args.length ||
        result.containsKey(flag)) {
      throw PluginSdkException('CLI_ARGUMENT_INVALID', '参数无效: $flag');
    }
    result[flag] = args[++i];
  }
  return result;
}

class _StdoutSink implements StringSink {
  const _StdoutSink();
  @override
  void write(Object? object) => stdout.write(object);
  @override
  void writeAll(Iterable<dynamic> objects, [String separator = '']) =>
      stdout.writeAll(objects, separator);
  @override
  void writeCharCode(int charCode) => stdout.writeCharCode(charCode);
  @override
  void writeln([Object? object = '']) => stdout.writeln(object);
}

class _StderrSink implements StringSink {
  const _StderrSink();
  @override
  void write(Object? object) => stderr.write(object);
  @override
  void writeAll(Iterable<dynamic> objects, [String separator = '']) =>
      stderr.writeAll(objects, separator);
  @override
  void writeCharCode(int charCode) => stderr.writeCharCode(charCode);
  @override
  void writeln([Object? object = '']) => stderr.writeln(object);
}

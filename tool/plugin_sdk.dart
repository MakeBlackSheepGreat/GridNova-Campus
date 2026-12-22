import 'dart:io';

import 'package:gridnova_campus/plugins/sdk/plugin_cli.dart';

Future<void> main(List<String> args) async {
  exitCode = await runPluginSdkCli(args);
}

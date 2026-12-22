/// 内置浏览器设置：用户可选择普通链接默认用内置或外部浏览器。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../ui/state/app_state.dart';

class BrowserSettingsPage extends StatelessWidget {
  const BrowserSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final mode = state.browserOpenMode;
    Future<void> setMode(String value) async {
      final ok = await state.setBrowserOpenMode(value);
      if (!ok && context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('浏览器设置保存失败，请稍后重试')));
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('浏览器')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            const Text('选择点击仓库、发行版、开源许可等链接时的默认打开方式。内置浏览器页面右上角仍可随时切换到外部浏览器。'),
            const SizedBox(height: 12),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: Icon(
                      mode == 'builtIn'
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                    ),
                    title: const Text('内置浏览器（默认）'),
                    subtitle: const Text('在应用内打开链接；右上角按钮可切换到外部浏览器。'),
                    onTap: () => setMode('builtIn'),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: Icon(
                      mode == 'external'
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                    ),
                    title: const Text('外部浏览器'),
                    subtitle: const Text('普通链接默认交给系统浏览器；标记为优先内置的链接仍可使用内置浏览器。'),
                    onTap: () => setMode('external'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '当前默认：${mode == 'external' ? '外部浏览器' : '内置浏览器'}',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 6),
            const Text(
              'Android / iOS / macOS 使用系统 WebView；其他平台当前显示内置浏览器降级页并提供外部打开。',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }
}

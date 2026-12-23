/// 西南科技大学校本工具（临时内置）：校园入口与实用信息。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'swust_campus_info.dart';

class SwustCampusServicesPage extends StatelessWidget {
  const SwustCampusServicesPage({super.key});

  Future<void> _open(BuildContext context, Uri uri) async {
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('系统未找到可打开该链接的应用')));
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('链接打开失败，请检查网络或稍后重试')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('校园服务与实用信息')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            const Text('以下入口、电话、班车与场馆信息从已核实的公开信息整理；信息可能调整，请以学校最新通知为准。'),
            const SizedBox(height: 12),
            Text('常用入口', style: Theme.of(context).textTheme.titleMedium),
            for (final link in swustCampusLinks)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.open_in_new_rounded),
                  title: Text(
                    link.title +
                        (link.needsCampusNetwork ? ' · 需校园网/aTrust' : ''),
                  ),
                  subtitle: Text(link.subtitle),
                  onTap: () => _open(context, Uri.parse(link.url)),
                ),
              ),
            const SizedBox(height: 12),
            Text('常用联系电话', style: Theme.of(context).textTheme.titleMedium),
            for (final c in swustContacts)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  c.emergency ? Icons.emergency_outlined : Icons.phone_outlined,
                ),
                title: Text(c.name),
                subtitle: Text(
                  '${c.phone}${c.note.isEmpty ? '' : ' · ${c.note}'}',
                ),
                trailing: IconButton(
                  tooltip: '复制号码',
                  icon: const Icon(Icons.copy_rounded),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: c.phone));
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('已复制 ${c.name} 电话')),
                      );
                    }
                  },
                ),
                onTap: () => _open(context, Uri(scheme: 'tel', path: c.phone)),
              ),
            const SizedBox(height: 12),
            Text('校车时刻', style: Theme.of(context).textTheme.titleMedium),
            for (final s in swustShuttles)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${s.from} → ${s.to}',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 4),
                      Text(s.times.join('  ')),
                      if (s.note.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            s.note,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 12),
            Text('校园设施', style: Theme.of(context).textTheme.titleMedium),
            for (final f in swustFacilities)
              Card(
                child: ListTile(
                  title: Text(f.name),
                  subtitle: Text('${f.detail}\n${f.note}'),
                  isThreeLine: true,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

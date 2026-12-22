import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/agent/agent_skills.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('内置 Agent skills 与全部 JSON schema/模板均可加载并校验', () async {
    final skills = await BuiltinAgentAssets.validateCatalog();
    expect(skills.map((s) => s.id), [
      'plugin_author',
      'plugin_install',
      'campus_actions',
    ]);
    final author = skills.firstWhere((s) => s.id == 'plugin_author');
    expect(
      author.allowedTools,
      containsAll(['plugin.validate_proposal', 'plugin.install_proposal']),
    );
    expect(author.templates, [
      'assets/agent/templates/school_plugin.template.json',
    ]);
    final actions = skills.firstWhere((s) => s.id == 'campus_actions');
    expect(actions.allowedTools, contains('timetable.adjust_session'));
    expect(actions.allowedTools, contains('calendar.add_event'));
    expect(actions.instructions.join(), contains('不可信'));
  });

  test('未注册资产与技能 id 不匹配被拒绝', () async {
    await expectLater(
      BuiltinAgentAssets.loadJsonAsset('assets/agent/../pubspec.yaml'),
      throwsA(isA<AgentSkillException>()),
    );
    await expectLater(
      BuiltinAgentAssets.loadSkill('unknown'),
      throwsA(isA<AgentSkillException>()),
    );
  });
}

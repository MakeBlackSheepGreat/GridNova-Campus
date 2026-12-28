import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/school/school_profile.dart';

Map<String, Object?> _profileJson({String id = 'example'}) => {
  'id': id,
  'name': 'Example University',
  'shortName': 'Example',
  'tagline': 'Example campus profile',
  'casBaseUrl': 'https://cas.example.edu',
  'vpnHint': 'Connect to the campus network first.',
  'sourceKinds': [
    {'id': 'primary', 'label': 'Primary', 'order': 1},
    {'id': 'legacy', 'label': 'Legacy', 'order': 99},
  ],
  'defaultSchedule': {
    'slots': [
      {
        'index': 1,
        'period': 'Morning',
        'session': 1,
        'start': '08:00',
        'end': '08:45',
      },
    ],
    'examSlots': [
      {'index': 1, 'label': 'Exam 1', 'range': '09:00-11:00'},
    ],
    'nightStudy': '19:00-21:00',
  },
  'calendar': {
    '2026-2027-1': {'year': 2026, 'month': 9, 'day': 1, 'weeks': 18},
  },
  'holidays': [
    {'name': 'National Day', 'start': '2026-10-01', 'end': '2026-10-07'},
  ],
  'bands': [
    {'label': 'Morning', 'startSlot': 1, 'endSlot': 4},
  ],
  'generalRequirements': [
    {
      'name': 'General education',
      'credit': 5,
      'note': 'Five credits',
      'matchers': ['general', 'arts'],
    },
  ],
  'campusLinks': [
    {
      'title': 'Library',
      'subtitle': 'Catalogue',
      'url': 'https://library.example.edu/',
      'needsCampusNetwork': true,
    },
  ],
  'contacts': [
    {
      'name': 'Help desk',
      'phone': '000-0000',
      'note': '24 hours',
      'emergency': true,
    },
  ],
  'shuttles': [
    {
      'from': 'North campus',
      'to': 'South campus',
      'times': ['07:20', '17:50'],
      'note': 'Weekdays only',
    },
  ],
  'facilities': [
    {'name': 'Gym', 'detail': '06:00-22:00', 'note': 'Student card required'},
  ],
};

void main() {
  Map<String, Object?> schoolManifest({
    int schemaVersion = 2,
    Map<String, Object?>? extra,
  }) => {
    'schemaVersion': schemaVersion,
    'id': 'org.example.school',
    'name': 'School profile',
    'version': '0.1.0',
    'hostRange': '>=1.20.0 <2.0.0',
    'license': 'MIT',
    'permissions': <Object?>[],
    'dependencies': <Object?>[],
    'entry': {'flows': 'flows.json', 'views': 'views.json'},
    'contributes': [
      {'slot': 'school.profile', 'profile': _profileJson(), ...?extra},
    ],
  };

  test('school.profile 只在 schemaVersion 2 中接受且不需要 flow/view', () {
    final parsed = ExternalPluginManifest.parse(schoolManifest());
    final contribution = parsed.contributes.single;
    expect(contribution.slot, 'school.profile');
    expect(contribution.flow, isNull);
    expect(contribution.view, isNull);
    expect(contribution.schoolProfile!.id, 'example');
    final encoded = contribution.toJson();
    expect(encoded.containsKey('flow'), isFalse);
    expect(encoded.containsKey('view'), isFalse);
    expect(encoded['profile'], isA<Map>());

    expect(
      () => ExternalPluginManifest.parse(schoolManifest(schemaVersion: 1)),
      throwsA(
        isA<PluginFailure>().having(
          (error) => error.code,
          'code',
          'MANIFEST_SCHEMA_UNSUPPORTED',
        ),
      ),
    );
    expect(
      () => ExternalPluginManifest.parse(
        schoolManifest(extra: {'flow': 'main', 'view': 'home'}),
      ),
      throwsA(
        isA<PluginFailure>().having(
          (error) => error.code,
          'code',
          'MANIFEST_INVALID',
        ),
      ),
    );
    final duplicate = schoolManifest();
    (duplicate['contributes'] as List).add({
      'slot': 'school.profile',
      'profile': _profileJson(id: 'other'),
    });
    expect(
      () => ExternalPluginManifest.parse(duplicate),
      throwsA(isA<PluginFailure>()),
    );
  });

  test('学校档案覆盖 A-43 全部字段并可无损序列化', () {
    final profile = SchoolProfile.fromJson(_profileJson());
    expect(profile.id, 'example');
    expect(profile.name, 'Example University');
    expect(profile.shortName, 'Example');
    expect(profile.tagline, 'Example campus profile');
    expect(profile.casBaseUrl, 'https://cas.example.edu');
    expect(profile.vpnHint, isNotNull);
    expect(profile.sourceKinds.map((item) => item.id), ['primary', 'legacy']);
    expect(profile.defaultSchedule!.slots.single.start, '08:00');
    expect(profile.defaultSchedule!.nightStudy, '19:00-21:00');
    expect(profile.calendar['2026-2027-1']!.weeks, 18);
    expect(profile.holidays.single.name, 'National Day');
    expect(profile.bands.single.endSlot, 4);
    expect(profile.generalRequirements.single.credit, 5);
    expect(profile.campusLinks.single.needsCampusNetwork, isTrue);
    expect(profile.contacts.single.emergency, isTrue);
    expect(profile.shuttles.single.times, ['07:20', '17:50']);
    expect(profile.facilities.single.name, 'Gym');

    final roundTrip = SchoolProfile.fromJson(
      jsonDecode(jsonEncode(profile.toJson())),
    );
    expect(roundTrip.toJson(), profile.toJson());
  });

  test('学校档案拒绝未知字段、非法来源和越界日期', () {
    expect(
      () => SchoolProfile.fromJson({..._profileJson(), 'unknown': true}),
      throwsA(isA<SchoolProfileException>()),
    );
    expect(
      () => SchoolProfile.fromJson({
        ..._profileJson(),
        'casBaseUrl': 'http://cas.example.edu/path',
      }),
      throwsA(isA<SchoolProfileException>()),
    );
    expect(
      () => SchoolProfile.fromJson({
        ..._profileJson(),
        'holidays': [
          {'name': 'Broken', 'start': '2026-02-30', 'end': '2026-03-01'},
        ],
      }),
      throwsA(isA<SchoolProfileException>()),
    );
    expect(
      () => SchoolProfile.fromJson({
        ..._profileJson(),
        'campusLinks': [
          {'title': 'Unsafe', 'subtitle': '', 'url': 'javascript:alert(1)'},
        ],
      }),
      throwsA(isA<SchoolProfileException>()),
    );
  });

  test('注册表按插件来源原子替换并在停用/卸载时清理，不提供内置回落', () {
    final registry = SchoolProfileRegistry();
    expect(
      () => registry.fallback,
      throwsA(
        isA<SchoolProfileException>().having(
          (error) => error.code,
          'code',
          'SCHOOL_PROFILE_REGISTRY_EMPTY',
        ),
      ),
    );
    final first = SchoolProfile.fromJson(_profileJson());
    final second = SchoolProfile.fromJson(_profileJson(id: 'second'));
    registry.replaceAll({'org.example.first': first});
    expect(registry.byId('example'), same(first));
    expect(registry.forPlugin('org.example.first'), same(first));

    registry.replacePlugin('org.example.first', second);
    expect(registry.byId('example'), isNull);
    expect(registry.byId('second'), same(second));

    expect(
      () => registry.replaceAll({
        'org.example.first': first,
        'org.example.second': SchoolProfile.fromJson(_profileJson()),
      }),
      throwsA(
        isA<SchoolProfileException>().having(
          (error) => error.code,
          'code',
          'SCHOOL_PROFILE_CONFLICT',
        ),
      ),
    );
    expect(registry.byId('second'), same(second));

    registry.removePlugin('org.example.first');
    expect(registry.all, isEmpty);
    expect(() => registry.fallback, throwsA(isA<SchoolProfileException>()));
  });
}

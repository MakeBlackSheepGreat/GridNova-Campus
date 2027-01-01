/// 通用学校档案模型与注册表。
///
/// 档案数据全部来自外部插件贡献；本文件不包含任何具体学校、域名、
/// 校区或校本规则。宿主只负责校验、保存与按启停生命周期注册/撤销。
library;

class SchoolProfileException implements Exception {
  const SchoolProfileException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'SchoolProfileException($code): $message';
}

class SchoolSourceKind {
  const SchoolSourceKind({
    required this.id,
    required this.label,
    this.order = 0,
  });

  final String id;
  final String label;
  final int order;

  factory SchoolSourceKind.fromJson(Object? input, String path) {
    final json = _object(input, path);
    _onlyKeys(json, const {'id', 'label', 'order'}, path);
    return SchoolSourceKind(
      id: _slug(json, 'id', path),
      label: _text(json, 'label', path, maxLength: 80),
      order: _optionalInt(json, 'order', path, min: -10000, max: 10000) ?? 0,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'label': label,
    if (order != 0) 'order': order,
  };
}

class SchoolScheduleSlot {
  const SchoolScheduleSlot({
    required this.index,
    required this.period,
    required this.session,
    required this.start,
    required this.end,
  });

  final int index;
  final String period;
  final int session;
  final String start;
  final String end;

  factory SchoolScheduleSlot.fromJson(Object? input, String path) {
    final json = _object(input, path);
    _onlyKeys(json, const {'index', 'period', 'session', 'start', 'end'}, path);
    final index = _int(json, 'index', path, min: 1, max: 64);
    final session = _int(json, 'session', path, min: 1, max: 8);
    return SchoolScheduleSlot(
      index: index,
      period: _text(json, 'period', path, maxLength: 40),
      session: session,
      start: _clock(json, 'start', path),
      end: _clock(json, 'end', path),
    );
  }

  Map<String, Object?> toJson() => {
    'index': index,
    'period': period,
    'session': session,
    'start': start,
    'end': end,
  };
}

class SchoolExamSlot {
  const SchoolExamSlot({
    required this.index,
    required this.label,
    required this.range,
  });

  final int index;
  final String label;
  final String range;

  factory SchoolExamSlot.fromJson(Object? input, String path) {
    final json = _object(input, path);
    _onlyKeys(json, const {'index', 'label', 'range'}, path);
    return SchoolExamSlot(
      index: _int(json, 'index', path, min: 1, max: 64),
      label: _text(json, 'label', path, maxLength: 40),
      range: _text(json, 'range', path, maxLength: 40),
    );
  }

  Map<String, Object?> toJson() => {
    'index': index,
    'label': label,
    'range': range,
  };
}

class SchoolSchedule {
  const SchoolSchedule({
    required this.slots,
    this.examSlots = const [],
    this.nightStudy,
  });

  final List<SchoolScheduleSlot> slots;
  final List<SchoolExamSlot> examSlots;
  final String? nightStudy;

  factory SchoolSchedule.fromJson(Object? input, String path) {
    final json = _object(input, path);
    _onlyKeys(json, const {'slots', 'examSlots', 'nightStudy'}, path);
    final rawSlots = _list(json, 'slots', path, maxLength: 64);
    if (rawSlots.isEmpty) {
      throw SchoolProfileException(
        'SCHOOL_PROFILE_INVALID',
        '$path.slots 至少需要一项',
      );
    }
    final slots = <SchoolScheduleSlot>[];
    for (var i = 0; i < rawSlots.length; i++) {
      slots.add(SchoolScheduleSlot.fromJson(rawSlots[i], '$path.slots[$i]'));
    }
    final rawExamSlots = json['examSlots'] == null
        ? const <Object?>[]
        : _list(json, 'examSlots', path, maxLength: 32);
    final examSlots = <SchoolExamSlot>[];
    for (var i = 0; i < rawExamSlots.length; i++) {
      examSlots.add(
        SchoolExamSlot.fromJson(rawExamSlots[i], '$path.examSlots[$i]'),
      );
    }
    final nightStudy = _optionalText(json, 'nightStudy', path, maxLength: 40);
    return SchoolSchedule(
      slots: List.unmodifiable(slots),
      examSlots: List.unmodifiable(examSlots),
      nightStudy: nightStudy,
    );
  }

  Map<String, Object?> toJson() => {
    'slots': [for (final slot in slots) slot.toJson()],
    if (examSlots.isNotEmpty)
      'examSlots': [for (final slot in examSlots) slot.toJson()],
    if (nightStudy != null) 'nightStudy': nightStudy,
  };
}

class SchoolTermDate {
  const SchoolTermDate({
    required this.year,
    required this.month,
    required this.day,
    required this.weeks,
  });

  final int year;
  final int month;
  final int day;
  final int weeks;

  factory SchoolTermDate.fromJson(Object? input, String path) {
    final json = _object(input, path);
    _onlyKeys(json, const {'year', 'month', 'day', 'weeks'}, path);
    final year = _int(json, 'year', path, min: 1900, max: 2200);
    final month = _int(json, 'month', path, min: 1, max: 12);
    final day = _int(json, 'day', path, min: 1, max: 31);
    final date = DateTime(year, month, day);
    if (date.year != year || date.month != month || date.day != day) {
      throw SchoolProfileException('SCHOOL_PROFILE_INVALID', '$path 不是有效日期');
    }
    return SchoolTermDate(
      year: year,
      month: month,
      day: day,
      weeks: _int(json, 'weeks', path, min: 1, max: 60),
    );
  }

  Map<String, Object?> toJson() => {
    'year': year,
    'month': month,
    'day': day,
    'weeks': weeks,
  };
}

class SchoolHoliday {
  const SchoolHoliday({
    required this.name,
    required this.start,
    required this.end,
  });

  final String name;
  final DateTime start;
  final DateTime end;

  factory SchoolHoliday.fromJson(Object? input, String path) {
    final json = _object(input, path);
    _onlyKeys(json, const {'name', 'start', 'end'}, path);
    final start = _date(json, 'start', path);
    final end = _date(json, 'end', path);
    if (end.isBefore(start)) {
      throw SchoolProfileException(
        'SCHOOL_PROFILE_INVALID',
        '$path.end 不能早于 start',
      );
    }
    return SchoolHoliday(
      name: _text(json, 'name', path, maxLength: 80),
      start: start,
      end: end,
    );
  }

  Map<String, Object?> toJson() => {
    'name': name,
    'start': _isoDate(start),
    'end': _isoDate(end),
  };
}

class SchoolPeriodBand {
  const SchoolPeriodBand({
    required this.label,
    required this.startSlot,
    required this.endSlot,
  });

  final String label;
  final int startSlot;
  final int endSlot;

  factory SchoolPeriodBand.fromJson(Object? input, String path) {
    final json = _object(input, path);
    _onlyKeys(json, const {'label', 'startSlot', 'endSlot'}, path);
    final start = _int(json, 'startSlot', path, min: 1, max: 64);
    final end = _int(json, 'endSlot', path, min: 1, max: 64);
    if (end < start) {
      throw SchoolProfileException(
        'SCHOOL_PROFILE_INVALID',
        '$path.endSlot 不能小于 startSlot',
      );
    }
    return SchoolPeriodBand(
      label: _text(json, 'label', path, maxLength: 40),
      startSlot: start,
      endSlot: end,
    );
  }

  Map<String, Object?> toJson() => {
    'label': label,
    'startSlot': startSlot,
    'endSlot': endSlot,
  };
}

class SchoolGeneralRequirement {
  const SchoolGeneralRequirement({
    required this.name,
    required this.credit,
    this.note = '',
    this.matchers = const [],
  });

  final String name;
  final double credit;
  final String note;
  final List<String> matchers;

  factory SchoolGeneralRequirement.fromJson(Object? input, String path) {
    final json = _object(input, path);
    _onlyKeys(json, const {'name', 'credit', 'note', 'matchers'}, path);
    final rawMatchers = json['matchers'] == null
        ? const <Object?>[]
        : _list(json, 'matchers', path, maxLength: 32);
    return SchoolGeneralRequirement(
      name: _text(json, 'name', path, maxLength: 80),
      credit: _number(json, 'credit', path, min: 0, max: 1000),
      note: _optionalText(json, 'note', path, maxLength: 200) ?? '',
      matchers: List.unmodifiable([
        for (var i = 0; i < rawMatchers.length; i++)
          _textValue(rawMatchers[i], '$path.matchers[$i]', maxLength: 80),
      ]),
    );
  }

  Map<String, Object?> toJson() => {
    'name': name,
    'credit': credit,
    if (note.isNotEmpty) 'note': note,
    if (matchers.isNotEmpty) 'matchers': matchers,
  };
}

class SchoolCampusLink {
  const SchoolCampusLink({
    required this.title,
    required this.subtitle,
    required this.url,
    this.needsCampusNetwork = false,
  });

  final String title;
  final String subtitle;
  final String url;
  final bool needsCampusNetwork;

  factory SchoolCampusLink.fromJson(Object? input, String path) {
    final json = _object(input, path);
    _onlyKeys(json, const {
      'title',
      'subtitle',
      'url',
      'needsCampusNetwork',
    }, path);
    final url = _text(json, 'url', path, maxLength: 2048);
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !const {'http', 'https'}.contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      throw SchoolProfileException(
        'SCHOOL_PROFILE_INVALID',
        '$path.url 须为无凭据的 HTTP(S) 地址',
      );
    }
    return SchoolCampusLink(
      title: _text(json, 'title', path, maxLength: 80),
      subtitle: _text(json, 'subtitle', path, maxLength: 200),
      url: url,
      needsCampusNetwork:
          _optionalBool(json, 'needsCampusNetwork', path) ?? false,
    );
  }

  Map<String, Object?> toJson() => {
    'title': title,
    'subtitle': subtitle,
    'url': url,
    if (needsCampusNetwork) 'needsCampusNetwork': true,
  };
}

class SchoolContact {
  const SchoolContact({
    required this.name,
    required this.phone,
    this.note = '',
    this.emergency = false,
  });

  final String name;
  final String phone;
  final String note;
  final bool emergency;

  factory SchoolContact.fromJson(Object? input, String path) {
    final json = _object(input, path);
    _onlyKeys(json, const {'name', 'phone', 'note', 'emergency'}, path);
    return SchoolContact(
      name: _text(json, 'name', path, maxLength: 80),
      phone: _text(json, 'phone', path, maxLength: 40),
      note: _optionalText(json, 'note', path, maxLength: 200) ?? '',
      emergency: _optionalBool(json, 'emergency', path) ?? false,
    );
  }

  Map<String, Object?> toJson() => {
    'name': name,
    'phone': phone,
    if (note.isNotEmpty) 'note': note,
    if (emergency) 'emergency': true,
  };
}

class SchoolShuttleLine {
  const SchoolShuttleLine({
    required this.from,
    required this.to,
    required this.times,
    this.note = '',
  });

  final String from;
  final String to;
  final List<String> times;
  final String note;

  factory SchoolShuttleLine.fromJson(Object? input, String path) {
    final json = _object(input, path);
    _onlyKeys(json, const {'from', 'to', 'times', 'note'}, path);
    final rawTimes = _list(json, 'times', path, maxLength: 64);
    if (rawTimes.isEmpty) {
      throw SchoolProfileException(
        'SCHOOL_PROFILE_INVALID',
        '$path.times 至少需要一项',
      );
    }
    return SchoolShuttleLine(
      from: _text(json, 'from', path, maxLength: 120),
      to: _text(json, 'to', path, maxLength: 120),
      times: List.unmodifiable([
        for (var i = 0; i < rawTimes.length; i++)
          _textValue(rawTimes[i], '$path.times[$i]', maxLength: 20),
      ]),
      note: _optionalText(json, 'note', path, maxLength: 200) ?? '',
    );
  }

  Map<String, Object?> toJson() => {
    'from': from,
    'to': to,
    'times': times,
    if (note.isNotEmpty) 'note': note,
  };
}

class SchoolFacility {
  const SchoolFacility({
    required this.name,
    required this.detail,
    this.note = '',
  });

  final String name;
  final String detail;
  final String note;

  factory SchoolFacility.fromJson(Object? input, String path) {
    final json = _object(input, path);
    _onlyKeys(json, const {'name', 'detail', 'note'}, path);
    return SchoolFacility(
      name: _text(json, 'name', path, maxLength: 80),
      detail: _text(json, 'detail', path, maxLength: 200),
      note: _optionalText(json, 'note', path, maxLength: 300) ?? '',
    );
  }

  Map<String, Object?> toJson() => {
    'name': name,
    'detail': detail,
    if (note.isNotEmpty) 'note': note,
  };
}

/// 外部插件贡献的一份学校档案。所有字段都只描述数据，不携带可执行内容。
class SchoolProfile {
  const SchoolProfile({
    required this.id,
    required this.name,
    required this.shortName,
    required this.tagline,
    this.casBaseUrl,
    this.vpnHint,
    this.sourceKinds = const [],
    this.defaultSchedule,
    this.calendar = const {},
    this.holidays = const [],
    this.bands = const [],
    this.generalRequirements = const [],
    this.campusLinks = const [],
    this.contacts = const [],
    this.shuttles = const [],
    this.facilities = const [],
  });

  final String id;
  final String name;
  final String shortName;
  final String tagline;
  final String? casBaseUrl;
  final String? vpnHint;
  final List<SchoolSourceKind> sourceKinds;
  final SchoolSchedule? defaultSchedule;
  final Map<String, SchoolTermDate> calendar;
  final List<SchoolHoliday> holidays;
  final List<SchoolPeriodBand> bands;
  final List<SchoolGeneralRequirement> generalRequirements;
  final List<SchoolCampusLink> campusLinks;
  final List<SchoolContact> contacts;
  final List<SchoolShuttleLine> shuttles;
  final List<SchoolFacility> facilities;

  factory SchoolProfile.fromJson(Object? input, [String path = 'profile']) {
    final json = _object(input, path);
    _onlyKeys(json, const {
      'id',
      'name',
      'shortName',
      'tagline',
      'casBaseUrl',
      'vpnHint',
      'sourceKinds',
      'defaultSchedule',
      'calendar',
      'holidays',
      'bands',
      'generalRequirements',
      'campusLinks',
      'contacts',
      'shuttles',
      'facilities',
    }, path);
    final casBaseUrl = _optionalText(json, 'casBaseUrl', path, maxLength: 2048);
    if (casBaseUrl != null) {
      final uri = Uri.tryParse(casBaseUrl);
      if (uri == null ||
          uri.scheme != 'https' ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty ||
          uri.hasQuery ||
          uri.hasFragment ||
          (uri.path.isNotEmpty && uri.path != '/')) {
        throw SchoolProfileException(
          'SCHOOL_PROFILE_INVALID',
          '$path.casBaseUrl 须为不带路径的 HTTPS 源',
        );
      }
    }

    final rawSourceKinds = json['sourceKinds'] == null
        ? const <Object?>[]
        : _list(json, 'sourceKinds', path, maxLength: 16);
    final rawHolidays = json['holidays'] == null
        ? const <Object?>[]
        : _list(json, 'holidays', path, maxLength: 128);
    final rawBands = json['bands'] == null
        ? const <Object?>[]
        : _list(json, 'bands', path, maxLength: 16);
    final rawRequirements = json['generalRequirements'] == null
        ? const <Object?>[]
        : _list(json, 'generalRequirements', path, maxLength: 64);
    final rawLinks = json['campusLinks'] == null
        ? const <Object?>[]
        : _list(json, 'campusLinks', path, maxLength: 64);
    final rawContacts = json['contacts'] == null
        ? const <Object?>[]
        : _list(json, 'contacts', path, maxLength: 64);
    final rawShuttles = json['shuttles'] == null
        ? const <Object?>[]
        : _list(json, 'shuttles', path, maxLength: 64);
    final rawFacilities = json['facilities'] == null
        ? const <Object?>[]
        : _list(json, 'facilities', path, maxLength: 64);

    final calendar = <String, SchoolTermDate>{};
    final rawCalendar = json['calendar'];
    if (rawCalendar != null) {
      final map = _object(rawCalendar, '$path.calendar');
      if (map.length > 32) {
        throw SchoolProfileException(
          'SCHOOL_PROFILE_INVALID',
          '$path.calendar 超过 32 项',
        );
      }
      for (final entry in map.entries) {
        if (entry.key.length > 40 || entry.key.trim().isEmpty) {
          throw SchoolProfileException(
            'SCHOOL_PROFILE_INVALID',
            '$path.calendar 学期键无效',
          );
        }
        calendar[entry.key] = SchoolTermDate.fromJson(
          entry.value,
          '$path.calendar.${entry.key}',
        );
      }
    }

    final schedule = json['defaultSchedule'] == null
        ? null
        : SchoolSchedule.fromJson(
            json['defaultSchedule'],
            '$path.defaultSchedule',
          );
    return SchoolProfile(
      id: _slug(json, 'id', path),
      name: _text(json, 'name', path, maxLength: 120),
      shortName: _text(json, 'shortName', path, maxLength: 40),
      tagline: _text(json, 'tagline', path, maxLength: 200),
      casBaseUrl: casBaseUrl,
      vpnHint: _optionalText(json, 'vpnHint', path, maxLength: 300),
      sourceKinds: List.unmodifiable([
        for (var i = 0; i < rawSourceKinds.length; i++)
          SchoolSourceKind.fromJson(rawSourceKinds[i], '$path.sourceKinds[$i]'),
      ]),
      defaultSchedule: schedule,
      calendar: Map.unmodifiable(calendar),
      holidays: List.unmodifiable([
        for (var i = 0; i < rawHolidays.length; i++)
          SchoolHoliday.fromJson(rawHolidays[i], '$path.holidays[$i]'),
      ]),
      bands: List.unmodifiable([
        for (var i = 0; i < rawBands.length; i++)
          SchoolPeriodBand.fromJson(rawBands[i], '$path.bands[$i]'),
      ]),
      generalRequirements: List.unmodifiable([
        for (var i = 0; i < rawRequirements.length; i++)
          SchoolGeneralRequirement.fromJson(
            rawRequirements[i],
            '$path.generalRequirements[$i]',
          ),
      ]),
      campusLinks: List.unmodifiable([
        for (var i = 0; i < rawLinks.length; i++)
          SchoolCampusLink.fromJson(rawLinks[i], '$path.campusLinks[$i]'),
      ]),
      contacts: List.unmodifiable([
        for (var i = 0; i < rawContacts.length; i++)
          SchoolContact.fromJson(rawContacts[i], '$path.contacts[$i]'),
      ]),
      shuttles: List.unmodifiable([
        for (var i = 0; i < rawShuttles.length; i++)
          SchoolShuttleLine.fromJson(rawShuttles[i], '$path.shuttles[$i]'),
      ]),
      facilities: List.unmodifiable([
        for (var i = 0; i < rawFacilities.length; i++)
          SchoolFacility.fromJson(rawFacilities[i], '$path.facilities[$i]'),
      ]),
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'shortName': shortName,
    'tagline': tagline,
    if (casBaseUrl != null) 'casBaseUrl': casBaseUrl,
    if (vpnHint != null) 'vpnHint': vpnHint,
    if (sourceKinds.isNotEmpty)
      'sourceKinds': [for (final kind in sourceKinds) kind.toJson()],
    if (defaultSchedule != null) 'defaultSchedule': defaultSchedule!.toJson(),
    if (calendar.isNotEmpty)
      'calendar': {
        for (final entry in calendar.entries) entry.key: entry.value.toJson(),
      },
    if (holidays.isNotEmpty)
      'holidays': [for (final item in holidays) item.toJson()],
    if (bands.isNotEmpty) 'bands': [for (final item in bands) item.toJson()],
    if (generalRequirements.isNotEmpty)
      'generalRequirements': [
        for (final item in generalRequirements) item.toJson(),
      ],
    if (campusLinks.isNotEmpty)
      'campusLinks': [for (final item in campusLinks) item.toJson()],
    if (contacts.isNotEmpty)
      'contacts': [for (final item in contacts) item.toJson()],
    if (shuttles.isNotEmpty)
      'shuttles': [for (final item in shuttles) item.toJson()],
    if (facilities.isNotEmpty)
      'facilities': [for (final item in facilities) item.toJson()],
  };
}

/// 按插件来源维护档案。一个插件最多贡献一份；同一档案 id 不允许被两个插件占用。
class SchoolProfileRegistry {
  SchoolProfileRegistry();

  static final SchoolProfileRegistry instance = SchoolProfileRegistry();

  final Map<String, SchoolProfile> _byId = <String, SchoolProfile>{};
  final Map<String, String> _owner = <String, String>{};

  List<SchoolProfile> get all {
    final list = _byId.values.toList()..sort((a, b) => a.id.compareTo(b.id));
    return List.unmodifiable(list);
  }

  SchoolProfile? byId(String? id) => id == null ? null : _byId[id];

  SchoolProfile? forPlugin(String pluginId) {
    final profileId = _owner[pluginId];
    return profileId == null ? null : _byId[profileId];
  }

  /// 无注册档案时明确失败；宿主不会回落到任何内置学校。
  SchoolProfile get fallback {
    if (_byId.isEmpty) {
      throw const SchoolProfileException(
        'SCHOOL_PROFILE_REGISTRY_EMPTY',
        '没有注册任何学校档案',
      );
    }
    return all.first;
  }

  SchoolProfile resolve(String? id) => byId(id) ?? fallback;

  void replacePlugin(String pluginId, SchoolProfile? profile) {
    final next = <String, SchoolProfile>{
      for (final owner in _owner.keys) owner: forPlugin(owner)!,
    };
    if (profile == null) {
      next.remove(pluginId);
    } else {
      next[pluginId] = profile;
    }
    replaceAll(next);
  }

  void removePlugin(String pluginId) {
    final profileId = _owner[pluginId];
    if (profileId == null) return;
    _owner.remove(pluginId);
    _byId.removeWhere((_, profile) => profile.id == profileId);
  }

  /// 原子替换所有插件贡献，失败时不留下部分结果。
  void replaceAll(Map<String, SchoolProfile> profilesByPlugin) {
    final nextById = <String, SchoolProfile>{};
    final nextOwner = <String, String>{};
    for (final entry in profilesByPlugin.entries) {
      final pluginId = entry.key.trim();
      if (!_isPluginId(pluginId)) {
        throw SchoolProfileException(
          'SCHOOL_PROFILE_OWNER_INVALID',
          '插件 id 无效：$pluginId',
        );
      }
      final profile = entry.value;
      final existing = nextById[profile.id];
      if (existing != null) {
        throw SchoolProfileException(
          'SCHOOL_PROFILE_CONFLICT',
          '学校档案 ${profile.id} 被多个插件重复声明',
        );
      }
      nextById[profile.id] = profile;
      nextOwner[pluginId] = profile.id;
    }
    _byId
      ..clear()
      ..addAll(nextById);
    _owner
      ..clear()
      ..addAll(nextOwner);
  }

  void clear() {
    _byId.clear();
    _owner.clear();
  }
}

// 插件 id 判定：与 lib/plugins/contracts/plugin_primitives.dart 的
// kPluginIdPattern 逐字一致，本层只有这一处委托点。lib/school 属通用核心层，
// 按 docs/ARCHITECTURE.md 的依赖方向（通用插件能力层 → 通用核心层）不得反向
// import 插件契约层；而 plugin_manifest 本就依赖本文件，反向引用会形成层间
// 双向边。改动契约层的 id 规则时同步本行。
final RegExp _pluginId = RegExp(r'^[a-z][a-z0-9-]*(\.[a-z0-9][a-z0-9-]*){2,}$');
final RegExp _slugPattern = RegExp(r'^[a-z][a-z0-9-]{0,63}$');
final RegExp _clockPattern = RegExp(r'^(?:[01][0-9]|2[0-3]):[0-5][0-9]$');

bool _isPluginId(String id) => _pluginId.hasMatch(id);

Map<String, Object?> _object(Object? value, String path) {
  if (value is! Map) {
    throw SchoolProfileException('SCHOOL_PROFILE_INVALID', '$path 须为对象');
  }
  final result = <String, Object?>{};
  for (final entry in value.entries) {
    final key = entry.key;
    if (key is! String) {
      throw SchoolProfileException('SCHOOL_PROFILE_INVALID', '$path 的键须为文本');
    }
    result[key] = entry.value;
  }
  return result;
}

void _onlyKeys(Map<String, Object?> json, Set<String> allowed, String path) {
  for (final key in json.keys) {
    if (!allowed.contains(key)) {
      throw SchoolProfileException(
        'SCHOOL_PROFILE_INVALID',
        '$path 含未知字段 $key',
      );
    }
  }
}

String _text(
  Map<String, Object?> json,
  String key,
  String path, {
  required int maxLength,
}) {
  final value = json[key];
  if (value is! String || value.trim().isEmpty || value.length > maxLength) {
    throw SchoolProfileException(
      'SCHOOL_PROFILE_INVALID',
      '$path.$key 须为 1..$maxLength 字文本',
    );
  }
  return value;
}

String? _optionalText(
  Map<String, Object?> json,
  String key,
  String path, {
  required int maxLength,
}) {
  final value = json[key];
  if (value == null) return null;
  if (value is! String || value.length > maxLength) {
    throw SchoolProfileException(
      'SCHOOL_PROFILE_INVALID',
      '$path.$key 须为不超过 $maxLength 字的文本',
    );
  }
  return value;
}

String _textValue(Object? value, String path, {required int maxLength}) {
  if (value is! String || value.trim().isEmpty || value.length > maxLength) {
    throw SchoolProfileException(
      'SCHOOL_PROFILE_INVALID',
      '$path 须为 1..$maxLength 字文本',
    );
  }
  return value;
}

String _slug(Map<String, Object?> json, String key, String path) {
  final value = _text(json, key, path, maxLength: 64);
  if (!_slugPattern.hasMatch(value)) {
    throw SchoolProfileException(
      'SCHOOL_PROFILE_INVALID',
      '$path.$key 须为稳定小写标识',
    );
  }
  return value;
}

List<Object?> _list(
  Map<String, Object?> json,
  String key,
  String path, {
  required int maxLength,
}) {
  final value = json[key];
  if (value is! List || value.length > maxLength) {
    throw SchoolProfileException(
      'SCHOOL_PROFILE_INVALID',
      '$path.$key 须为不超过 $maxLength 项的数组',
    );
  }
  return value;
}

int _int(
  Map<String, Object?> json,
  String key,
  String path, {
  required int min,
  required int max,
}) {
  final value = json[key];
  if (value is! int || value < min || value > max) {
    throw SchoolProfileException(
      'SCHOOL_PROFILE_INVALID',
      '$path.$key 须为 $min..$max 的整数',
    );
  }
  return value;
}

int? _optionalInt(
  Map<String, Object?> json,
  String key,
  String path, {
  required int min,
  required int max,
}) {
  if (json[key] == null) return null;
  return _int(json, key, path, min: min, max: max);
}

double _number(
  Map<String, Object?> json,
  String key,
  String path, {
  required double min,
  required double max,
}) {
  final value = json[key];
  if (value is! num || value < min || value > max || !value.isFinite) {
    throw SchoolProfileException(
      'SCHOOL_PROFILE_INVALID',
      '$path.$key 须为 $min..$max 的数字',
    );
  }
  return value.toDouble();
}

bool? _optionalBool(Map<String, Object?> json, String key, String path) {
  final value = json[key];
  if (value == null) return null;
  if (value is! bool) {
    throw SchoolProfileException('SCHOOL_PROFILE_INVALID', '$path.$key 须为布尔值');
  }
  return value;
}

String _clock(Map<String, Object?> json, String key, String path) {
  final value = _text(json, key, path, maxLength: 5);
  if (!_clockPattern.hasMatch(value)) {
    throw SchoolProfileException(
      'SCHOOL_PROFILE_INVALID',
      '$path.$key 须为 HH:mm',
    );
  }
  return value;
}

DateTime _date(Map<String, Object?> json, String key, String path) {
  final value = _text(json, key, path, maxLength: 10);
  final date = DateTime.tryParse(value);
  if (date == null ||
      date.toIso8601String().substring(0, 10) != value ||
      RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value) == false) {
    throw SchoolProfileException(
      'SCHOOL_PROFILE_INVALID',
      '$path.$key 须为 YYYY-MM-DD',
    );
  }
  return date;
}

String _isoDate(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

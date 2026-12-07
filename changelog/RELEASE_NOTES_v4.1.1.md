# v4.1.1

把作息兜底从硬编码的 `Schedule.swust` 改成走学校档案。

## 问题

`AppState.schedule` 和 `VaultDocument.fromJson` 里各有一处兜底：

```dart
_repository?.schedule ?? Schedule.swust
json['schedule'] == null ? Schedule.swust : ...
```

v3.9.0 加了学校抽象层，本意是「换学校只改学校档案」，但这两处兜底直接把作息钉死在西科的时间表上。换学校时会静默拿到错误的上课时间——课表里所有节次的起止时间都跟着错位。

## 改法

```dart
_repository?.schedule ?? school.defaultSchedule

// vault.dart
Schedule _defaultSchedule() {
  registerBuiltinSchools();
  return SchoolRegistry.instance.fallback.defaultSchedule;
}
```

数据层拿不到 `AppState`，所以直接问注册表。`registerBuiltinSchools()` 是幂等的，在反序列化前调一次，避免「注册表还没初始化就开始读数据」。

`docs/ARCHITECTURE.md` 里的技术债表也同步更新了行数。

## 说明

这一版功能上和 v4.1.0 没有可见差异——改的是换学校时的正确性，当前只注册了西科一所学校，用户感知不到。单独发一版是因为它动了数据反序列化路径，值得留一个独立的可回滚点。

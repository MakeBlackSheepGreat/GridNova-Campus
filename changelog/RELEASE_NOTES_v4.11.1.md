# v4.11.1

两件事：iOS 产物改成 `.ipa`，以及一处签名凭据泄露的处置。

## 一、iOS 出 ipa

之前出的是 `Runner.app` 打的普通 zip。`.ipa` 虽然也是 zip，但结构有硬性
要求：根目录下必须有 `Payload/`，里面放 `.app`。少了这层，所有侧载工具
（AltStore、Sideloadly、企业签名平台）都认不出来。

```
gridnova-campus-v4.11.1-ios-unsigned.ipa
└── Payload/
    └── Runner.app/
```

**仍然是未签名包。** CI 上没有开发者证书，装到设备上得自己用证书重签——
这是 iOS 的硬性要求，不是配置问题。

## 二、签名凭据泄露

有人在仓库里看到了发布签名 keystore 的口令。确认属实，位置有三处：

| 位置 | 内容 |
|---|---|
| `android/app/build.gradle.kts` | 硬编码的口令与别名 |
| `changelog/RELEASE_NOTES_v4.0.1.md` | 说明文字里又写了一遍 |
| `android/app/gridnova-release.keystore` | keystore 文件本身 |

前两处已在本次修掉：口令与别名改为从 `GRIDNOVA_STORE_PASSWORD` /
`GRIDNOVA_KEY_ALIAS` 环境变量（或 `android/key.properties`）读取，拿不到
就退回 debug 签名。**宁可出不了正式包，也不把签名能力公开在源码里。**

### 还剩什么没解决

第三项还在：keystore 文件从 v1 起就在仓库里，一直公开。

这意味着——只要口令能被还原，任何人都能签出**同证书**的 APK。用户分不清
真假，装上一个假冒包会直接覆盖正版，而且不会报签名冲突。

口令在 git 历史里也还在（3 个 commit）。光改当前文件清不掉。

**彻底修需要换证书**，代价是老用户必须卸载重装（本地保险库的密钥存在系统
密钥库里，卸载即失，数据就没了）。这个决定我不替用户做。

## 三、验证

- `flutter analyze` 无问题
- 298 个 Dart 单测全过
- 工作区已无明文口令（全量扫描确认）
- 无口令时构建自动退回 debug 签名（不报错、不阻塞）

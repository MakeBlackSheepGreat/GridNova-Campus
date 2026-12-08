# 签名

仓库里**不放任何证书**。签名材料只从两处来：`android/key.properties`
（本地）或 GitHub Secrets（CI）。两样都没有就退回 debug 签名。

## 为什么

v1 到 v4.11 一直把 `gridnova-release.keystore` 和它的口令一起放在公开
仓库里。这等于把**签名能力**公开——任何人都能签出同证书的 APK，用户
分不清真假，装上一个假冒包会直接覆盖正版，而且不报签名冲突（因为签名
本来就一样）。

v4.12.0 轮换了证书，旧证书作废。

## 本地构建

把证书放到 `android/app/custom-release.keystore`，然后写
`android/key.properties`：

```properties
storeFile=custom-release.keystore
storePassword=（见密码管理器）
keyAlias=gridnova
keyPassword=（同上）
```

两个文件都在 `.gitignore` 里，提交不上去。没有它们时 `flutter build apk`
会自动用 debug 签名，功能正常，但装不上正式版。

## CI 发版

需要在仓库 Settings → Secrets and variables → Actions 配四个：

| Secret | 内容 |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | 证书文件的 base64 |
| `ANDROID_KEY_ALIAS` | `gridnova` |
| `ANDROID_KEY_PASSWORD` | 证书口令 |
| `ANDROID_STORE_PASSWORD` | 同上 |

**推 tag 发版时如果没配，workflow 会在「准备签名」这一步直接失败**，
不会悄悄产出 debug 签名的包——那种包发出去比不发更糟。

手动触发（`gh workflow run release.yml`）不强制，可以出 debug 包做测试。

## 换证书之后

签名指纹变了，老版本用户没法直接覆盖安装。他们需要：

1. 先在旧版里「设置 → 导出备份」
2. 卸载旧版
3. 装新版
4. 「设置 → 从备份恢复」

本地保险库的密钥存在系统密钥库里，卸载即失——不导出备份就换，数据就没了。


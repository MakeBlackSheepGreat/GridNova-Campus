# 格新校园 v5.2.0-pre.4（测试预发布）

> 测试预发布版，不进入稳定版自动更新通道。

## 本版更新

- Release 工作流新增 HarmonyOS 平台自动打包：`harmonyos.yml` 改为可复用工作流，在全部测试质量门通过后构建未签名 arm64 HAP，并随 GitHub Release 与 AtomGit 发行版一起发布。
- GitHub Release 与 AtomGit 发行版资产现在包含 `*-harmonyos-arm64-unsigned.hap`，下载表同步展示 HarmonyOS 安装包说明。
- 完整预发布链路：测试门 → Android/iOS/Windows/Linux/macOS/HarmonyOS 构建 → GitHub 预发布 → AtomGit 镜像同步；带 `-pre` 标签的版本仍不会被自动更新读取。
- 同步更新 CI 文档与预发布隔离说明。

## 验证

- 本地静态分析、格式检查与全量测试通过后，由 Actions 重新构建全部平台并校验发行附件。

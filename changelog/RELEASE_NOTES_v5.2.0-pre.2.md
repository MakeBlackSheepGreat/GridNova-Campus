# 格新校园 v5.2.0-pre.2（测试预发布）

> 测试预发布版，不进入稳定版自动更新通道。

## 本版修复

- 插件商店用户端只保留一个官方 **AtomGit** 发现源，不再把 GitHub 镜像源显示为第二个仓库；发布维护仍以 GitHub 为主仓库、自动同步到 AtomGit。
- 旧版保险库保存的「官方 GitHub + AtomGit」双源配置在读取时自动迁移为 AtomGit 单源并保留启停状态；用户自定义的其他发现仓库保持原样。
- 新安装与缺少配置的旧版默认只显示「官方社区源（AtomGit）」。

## 验证

- 新增双源配置迁移回归；`flutter analyze --no-pub` 无问题，`flutter test --no-pub` 517/517 通过。
- GitHub Release 与 AtomGit 发行版仍标记为预发布；自动更新继续只读取正式版。

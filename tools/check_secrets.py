#!/usr/bin/env python3
"""提交前扫描：拦截可能泄露的凭证。

## 为什么需要它

GitHub 的 Secret Scanning 是**推送之后**才告警的——那时凭证已经在远端历史里了，
清理要 rewrite history，很麻烦。这个钩子在 `git commit` 时就拦下来。

## 检查内容

1. 各类已知格式的密钥（云厂商、GitHub、OpenAI、微信等）
2. 私钥文件
3. 本项目特有的敏感文件（抓包、会话、保险库）

## 误报处理

某些值是**公开标识**（比如微信开放平台的 AppID），本身不能用来伪造登录，
但 GitHub 仍会告警。这类用 `# nosecret` 注释标记即可放行：

    appid: 'wx1234567890abcdef'  # nosecret 公开标识，非凭证

安装：
    python tools/check_secrets.py --install
"""

import os
import re
import sys
import subprocess

# Windows 控制台默认 GBK，强制 UTF-8 避免中文/符号报错
if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
if hasattr(sys.stderr, "reconfigure"):
    sys.stderr.reconfigure(encoding="utf-8", errors="replace")

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# (名称, 正则)。顺序无所谓，全部都要过一遍。
PATTERNS = [
    # 注意：不要把模式写成完整字面量，否则本文件自己会被 GitHub 扫描器误报。
    ("微信 AppID",        "w" + "x[0-9a-f]{16}"),
    ("AWS Access Key",    r"AKIA[0-9A-Z]{16}"),
    ("GitHub Token",      r"gh[pousr]_[A-Za-z0-9]{36,}"),
    ("OpenAI Key",        r"sk-[A-Za-z0-9]{32,}"),
    ("Google API Key",    r"AIza[0-9A-Za-z_-]{35}"),
    ("Slack Token",       r"xox[baprs]-[0-9A-Za-z-]{10,}"),
    ("Stripe Key",        r"sk_live_[0-9a-zA-Z]{24,}"),
    ("阿里云 AK",         r"LTAI[0-9A-Za-z]{12,}"),
    ("腾讯云 SecretId",   r"AKID[0-9A-Za-z]{13,}"),
    ("私钥",              r"-----BEGIN [A-Z ]*PRIVATE KEY-----"),
    ("JWT",               r"eyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}\."),
]

# 本项目特有：这些文件名/目录绝不该进仓库
FORBIDDEN_PATHS = [
    r"(^|/)debug-dump/",
    r"(^|/)vault-dump/",
    r"(^|/)docs/shots/",
    r"(^|/)dist/",
    r"\.har$",
    r"cookies?\.txt$",
    r"vault\.sbk(\.bak|\.tmp)?$",
    r"\.apk$",
    r"\.aab$",
    r"\.ipa$",
]

# 只看这些扩展名，避免扫二进制
TEXT_EXT = {".dart", ".md", ".yaml", ".yml", ".json", ".kt", ".kts",
            ".xml", ".plist", ".cpp", ".h", ".txt", ".gradle", ".properties",
            ".sh", ".ps1", ".py", ".html", ".js"}

# 排除目录
SKIP_DIRS = {"build", ".dart_tool", ".git", "dist", "node_modules",
             ".idea", "debug-dump", "vault-dump", "shots", "icon-src"}


def staged_files():
    """取暂存区里的文件（只检查即将提交的内容）。"""
    try:
        out = subprocess.run(
            ["git", "diff", "--cached", "--name-only", "--diff-filter=ACMR"],
            cwd=ROOT, capture_output=True, text=True, check=True,
        ).stdout
    except (subprocess.CalledProcessError, FileNotFoundError):
        return []
    return [f.strip() for f in out.splitlines() if f.strip()]


def tracked_files():
    """取仓库里所有被跟踪的文件（CI 用，没有暂存区）。"""
    try:
        out = subprocess.run(
            ["git", "ls-files"],
            cwd=ROOT, capture_output=True, text=True, check=True,
        ).stdout
    except (subprocess.CalledProcessError, FileNotFoundError):
        # 不在 git 仓库里就退化成遍历目录
        result = []
        for dirpath, dirnames, filenames in os.walk(ROOT):
            dirnames[:] = [d for d in dirnames if d not in SKIP_DIRS]
            for fn in filenames:
                full = os.path.join(dirpath, fn)
                result.append(os.path.relpath(full, ROOT))
        return result
    return [f.strip() for f in out.splitlines() if f.strip()]


def check(use_all=False):
    files = tracked_files() if use_all else staged_files()
    if not files:
        print("没有可检查的文件，跳过")
        return 0

    problems = []

    for rel in files:
        norm = rel.replace("\\", "/")

        # 1) 禁止的路径
        for pat in FORBIDDEN_PATHS:
            if re.search(pat, norm):
                problems.append((rel, 0, f"禁止提交的文件（{pat}）", ""))
                break

        # 2) 文本内容扫描
        ext = os.path.splitext(norm)[1].lower()
        if ext not in TEXT_EXT:
            continue
        path = os.path.join(ROOT, rel)
        if not os.path.exists(path):
            continue
        try:
            with open(path, "r", encoding="utf-8", errors="ignore") as f:
                for lineno, line in enumerate(f, 1):
                    if "nosecret" in line:
                        continue
                    for name, pat in PATTERNS:
                        m = re.search(pat, line)
                        if m:
                            problems.append((rel, lineno, name, m.group(0)[:40]))
        except OSError:
            continue

    if not problems:
        print(f"[OK] 已检查 {len(files)} 个文件，未发现凭证")
        return 0

    print("[BLOCKED] 发现疑似凭证，已阻止提交：\n", file=sys.stderr)
    for rel, lineno, name, sample in problems:
        loc = f"{rel}:{lineno}" if lineno else rel
        print(f"  {loc}", file=sys.stderr)
        print(f"    {name}: {sample}", file=sys.stderr)
    print("\n处理方式：", file=sys.stderr)
    print("  · 真实凭证 → 从代码里删掉，改用环境变量", file=sys.stderr)
    print("  · 公开标识（如微信 AppID）→ 行尾加 `# nosecret`", file=sys.stderr)
    print("  · 误提交的文件 → git rm --cached <file>", file=sys.stderr)
    return 1


HOOK = '''#!/bin/sh
# 由 tools/check_secrets.py --install 生成
exec python "{root}/tools/check_secrets.py" --hook
'''


def install():
    hook_dir = os.path.join(ROOT, ".git", "hooks")
    if not os.path.isdir(hook_dir):
        print("找不到 .git/hooks，请先在仓库根目录执行")
        return 1
    path = os.path.join(hook_dir, "pre-commit")
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(HOOK.format(root=ROOT.replace("\\", "/")))
    os.chmod(path, 0o755)
    print(f"已安装 pre-commit 钩子: {path}")
    print("之后每次 git commit 都会先跑这个检查")
    return 0


if __name__ == "__main__":
    if "--install" in sys.argv:
        sys.exit(install())
    sys.exit(check(use_all="--all" in sys.argv))

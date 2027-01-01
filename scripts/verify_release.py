#!/usr/bin/env python3
"""校验观澜发布 zip：版本/校验和/条目/文件名/签名/仓库卫生。"""
from __future__ import annotations

import glob
import hashlib
import os
import platform
import plistlib
import re
import subprocess
import sys
import tempfile
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BUNDLE = "观澜.app"
EMAIL_RE = re.compile(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}")
FORBIDDEN_EXTENSIONS = {".p12", ".cer", ".crt", ".mobileprovision", ".key", ".pem", ".log"}
REQUIRED_ENTRIES = (
    "Contents/Info.plist",
    "Contents/MacOS/Guanlan",
    "Contents/Resources/AppIcon.icns",
    "Contents/_CodeSignature/CodeResources",
)
REQUIRED_REPO_FILES = (
    "LICENSE",
    "NOTICE",
    "SECURITY.md",
    "PRIVACY.md",
    "CONTRIBUTING.md",
    "CODE_OF_CONDUCT.md",
    "CHANGELOG.md",
    ".github/workflows/ci.yml",
    "Support/Info.plist",
)


def fail(message: str) -> None:
    print(f"FAIL: {message}", file=sys.stderr)
    raise SystemExit(1)


def forbidden_part(part: str) -> bool:
    if part.startswith("._") or part in {".DS_Store", "library.json", "__MACOSX"}:
        return True
    if part.startswith(".env"):
        return True
    return os.path.splitext(part)[1].lower() in FORBIDDEN_EXTENSIONS


def main() -> int:
    for relative in REQUIRED_REPO_FILES:
        if not os.path.isfile(os.path.join(ROOT, relative)):
            fail(f"缺少仓库文件：{relative}")

    with open(os.path.join(ROOT, "Support/Info.plist"), "rb") as fh:
        repo_info = plistlib.load(fh)
    version = repo_info.get("CFBundleShortVersionString", "")
    bundle_id = repo_info.get("CFBundleIdentifier", "")
    if not version or not bundle_id:
        fail("Support/Info.plist 缺少版本号或 Bundle ID")
    for key in ("CFBundleGetInfoString", "NSHumanReadableCopyright"):
        value = str(repo_info.get(key, ""))
        if EMAIL_RE.search(value):
            fail(f"Info.plist {key} 含个人邮箱；公开产物请使用 GitHub 身份/PVR")
    changelog = open(os.path.join(ROOT, "CHANGELOG.md"), encoding="utf-8").read()
    if version not in changelog:
        fail(f"CHANGELOG.md 未包含版本 {version}")

    arch = platform.machine()
    if len(sys.argv) > 2:
        print(f"用法：{sys.argv[0]} [release.zip]", file=sys.stderr)
        return 2
    if len(sys.argv) == 2:
        zip_path = os.path.abspath(sys.argv[1])
    else:
        zip_path = os.path.join(ROOT, "dist", f"Guanlan-{version}-macOS-{arch}.zip")
    if not os.path.isfile(zip_path):
        fail(f"未找到发布 zip：{zip_path}（请先运行 ./scripts/package_app.sh release）")
    basename = os.path.basename(zip_path)
    if not basename.startswith(f"Guanlan-{version}-macOS-"):
        fail(f"zip 名称 {basename} 与当前版本 {version} 不一致")

    # SHA-256
    sha_path = zip_path + ".sha256"
    if not os.path.isfile(sha_path):
        fail(f"缺少校验和文件：{sha_path}")
    sha_line = open(sha_path, encoding="utf-8").read().strip()
    expected_sha = sha_line.split()[0] if sha_line else ""
    actual_sha = hashlib.sha256(open(zip_path, "rb").read()).hexdigest()
    if not expected_sha or actual_sha != expected_sha:
        fail(f"SHA-256 不匹配：expected={expected_sha} actual={actual_sha}")
    print(f"SHA-256 OK: {actual_sha}")

    with zipfile.ZipFile(zip_path) as zf:
        infos = zf.infolist()
        names = [info.filename for info in infos]
        for info in infos:
            name = info.filename
            if not name.startswith(BUNDLE + "/"):
                fail(f"zip 条目不在 {BUNDLE}/ 下：{name}")
            if not (info.flag_bits & 0x800):
                fail(f"zip 条目缺少 UTF-8 文件名标记：{name}")
            for part in name.rstrip("/").split("/"):
                if forbidden_part(part):
                    fail(f"zip 含禁止条目：{name}")
            if name.endswith(".swift") or "/Sources/" in name or "/Tests/" in name:
                fail(f"zip 不应包含源码/测试：{name}")
        for suffix in REQUIRED_ENTRIES:
            if not any(name.endswith(suffix) for name in names):
                fail(f"zip 缺少必要条目：{suffix}")

        exe = next(info for info in infos if info.filename.endswith("/Contents/MacOS/Guanlan"))
        if not (((exe.external_attr >> 16) & 0o111)):
            fail("zip 内主程序缺少可执行权限")

        zinfo = plistlib.loads(zf.read(next(name for name in names if name.endswith("/Contents/Info.plist"))))
        if zinfo.get("CFBundleShortVersionString") != version:
            fail(f"zip 内版本 {zinfo.get('CFBundleShortVersionString')} 与仓库版本 {version} 不一致")
        if zinfo.get("CFBundleIdentifier") != bundle_id:
            fail("zip 内 Bundle ID 与仓库不一致")
        for key in ("CFBundleGetInfoString", "NSHumanReadableCopyright"):
            if EMAIL_RE.search(str(zinfo.get(key, ""))):
                fail(f"zip Info.plist {key} 含个人邮箱")

        with tempfile.TemporaryDirectory(prefix="guanlan-verify-") as tmp:
            result = subprocess.run(["unzip", "-q", zip_path, "-d", tmp], capture_output=True, text=True)
            if result.returncode != 0:
                fail(f"解压失败：{result.stderr.strip()}")
            app = os.path.join(tmp, BUNDLE)
            if not os.path.isdir(app):
                fail("解压后未找到 .app")
            result = subprocess.run(
                ["codesign", "--verify", "--deep", "--strict", "--verbose=2", app],
                capture_output=True,
                text=True,
            )
            if result.returncode != 0:
                fail(f"codesign 验证失败：{result.stderr.strip() or result.stdout.strip()}")
            print((result.stderr or result.stdout).strip())
            detail = subprocess.run(
                ["codesign", "-dv", "--verbose=4", app],
                capture_output=True,
                text=True,
            )
            detail_text = detail.stderr + detail.stdout
            signature = next((line.strip() for line in detail_text.splitlines() if line.strip().startswith("Signature=")), "Signature=?")
            team = next((line.strip() for line in detail_text.splitlines() if line.strip().startswith("TeamIdentifier=")), "TeamIdentifier=?")
            print(f"codesign: {signature}; {team}")
            if "adhoc" in signature.lower():
                print("提示：ad-hoc 签名、未经 Developer ID 公证（与 README/D-10 一致，不作为失败条件）。")

    # Git 跟踪文件卫生检查（仅当脚本运行在 Git 仓库内）。
    if os.path.isdir(os.path.join(ROOT, ".git")):
        result = subprocess.run(["git", "-C", ROOT, "ls-files"], capture_output=True, text=True)
        if result.returncode == 0:
            bad = []
            for tracked in result.stdout.splitlines():
                parts = tracked.split("/")
                if any(forbidden_part(part) for part in parts) or any(part in {".build", "dist"} for part in parts):
                    bad.append(tracked)
            if bad:
                fail("Git 跟踪了禁止文件：" + ", ".join(bad[:10]))
            print("Git tracked-files hygiene OK")

    print(f"Release verification OK: v{version} ({arch}), {len(names)} entries, {os.path.getsize(zip_path)} bytes")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

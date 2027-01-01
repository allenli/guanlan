#!/usr/bin/env python3
"""将 .app 打成跨平台友好的 zip（UTF-8 文件名、Unix 权限、无 AppleDouble/.DS_Store）。"""
import os
import stat
import sys
import time
import zipfile

FORBIDDEN_PREFIXES = ("._",)
FORBIDDEN_NAMES = {".DS_Store", "library.json", ".env"}


def add_dir(zf: zipfile.ZipFile, path: str, arc: str) -> None:
    st = os.stat(path)
    zi = zipfile.ZipInfo(arc.rstrip("/") + "/", date_time=time.localtime(st.st_mtime)[:6])
    zi.create_system = 3  # Unix
    zi.external_attr = (stat.S_IFDIR | (st.st_mode & 0o7777)) << 16
    zi.flag_bits |= 0x800  # UTF-8 filename
    zf.writestr(zi, b"")


def should_skip_name(name: str) -> bool:
    return name.startswith(FORBIDDEN_PREFIXES) or name in FORBIDDEN_NAMES


def main() -> int:
    if len(sys.argv) != 3:
        print(f"用法：{sys.argv[0]} <app-bundle> <output.zip>", file=sys.stderr)
        return 2
    app = os.path.abspath(sys.argv[1])
    out = os.path.abspath(sys.argv[2])
    if not os.path.isdir(app) or not app.endswith(".app"):
        print(f"无效的 .app 路径：{app}", file=sys.stderr)
        return 2
    os.makedirs(os.path.dirname(out), exist_ok=True)
    if os.path.exists(out):
        os.remove(out)

    base = os.path.basename(app)
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as zf:
        add_dir(zf, app, base)
        for root, dirs, files in os.walk(app):
            dirs[:] = sorted(d for d in dirs if not should_skip_name(d))
            rel = os.path.relpath(root, app)
            arc_root = base if rel == "." else os.path.join(base, rel)
            for d in dirs:
                add_dir(zf, os.path.join(root, d), os.path.join(arc_root, d))
            for f in sorted(files):
                if should_skip_name(f):
                    continue
                full = os.path.join(root, f)
                if os.path.islink(full):
                    print(f"警告：跳过符号链接 {full}", file=sys.stderr)
                    continue
                st = os.stat(full)
                arc = os.path.join(arc_root, f).replace(os.sep, "/")
                zi = zipfile.ZipInfo(arc, date_time=time.localtime(st.st_mtime)[:6])
                zi.create_system = 3
                zi.external_attr = (stat.S_IFREG | (st.st_mode & 0o7777)) << 16
                zi.flag_bits |= 0x800
                zi.compress_type = zipfile.ZIP_DEFLATED
                with open(full, "rb") as fh:
                    zf.writestr(zi, fh.read())

    # 自检：禁止出现 AppleDouble/敏感文件名。
    with zipfile.ZipFile(out) as zf:
        names = zf.namelist()
        bad = [n for n in names if any(part.startswith("._") or part in FORBIDDEN_NAMES for part in n.split("/"))]
        if bad:
            print("打包失败：发现禁止条目：" + ", ".join(bad), file=sys.stderr)
            os.remove(out)
            return 1
        if not any(n.endswith("Contents/MacOS/Guanlan") for n in names):
            print("打包失败：缺少主可执行文件", file=sys.stderr)
            os.remove(out)
            return 1
    print(f"==> Packaged: {out} ({os.path.getsize(out)} bytes, {len(names)} entries)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

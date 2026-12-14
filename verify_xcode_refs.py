#!/usr/bin/env python3
"""校验 LibreTV/ 下每个 .swift 都同步到了 Xcode 工程的四个位置。

用法: python verify_xcode_refs.py
退出码 0 = 全部一致；1 = 存在遗漏或失效引用。

四个必须同步的位置：
  1. PBXBuildFile        —— 编译文件条目
  2. PBXFileReference    —— 文件引用
  3. PBXGroup children   —— LibreTV 分组
  4. PBXSourcesBuildPhase—— Sources 编译阶段
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent
PBXPROJ = ROOT / "LibreTV.xcodeproj" / "project.pbxproj"
SRCDIR = ROOT / "LibreTV"


def section(text: str, name: str) -> str:
    m = re.search(
        r"/\* Begin " + name + r" section \*/(.*?)/\* End " + name + r" section \*/",
        text,
        re.S,
    )
    return m.group(1) if m else ""


def main() -> int:
    text = PBXPROJ.read_text(encoding="utf-8")
    disk = sorted(f.name for f in SRCDIR.glob("*.swift"))

    build_files = sorted(set(re.findall(r"/\* ([\w]+\.swift) in Sources \*/", section(text, "PBXBuildFile"))))
    file_refs = sorted(set(re.findall(r"path = ([\w]+\.swift);", section(text, "PBXFileReference"))))
    group_children = sorted(set(re.findall(r"/\* ([\w]+\.swift) \*/", section(text, "PBXGroup"))))
    sources = sorted(set(re.findall(r"/\* ([\w]+\.swift) in Sources \*/", section(text, "PBXSourcesBuildPhase"))))

    errors = []
    for label, refs in (
        ("PBXBuildFile", build_files),
        ("PBXFileReference", file_refs),
        ("PBXGroup children", group_children),
        ("PBXSourcesBuildPhase", sources),
    ):
        missing = sorted(set(disk) - set(refs))
        extra = sorted(set(refs) - set(disk))
        if missing or extra:
            errors.append(f"{label}: 缺失={missing} 多余={extra}")
        print(f"{label:20s} {len(refs):2d} 项  缺失={missing or '无'}  多余={extra or '无'}")

    # 定义 ID 不能重复（引用 ID 出现两次是正常的：定义 + 引用）
    defs = re.findall(r"^\s*([0-9A-F]{24}) /\*.*?\*/ = \{", text, re.M)
    dup = sorted({i for i in defs if defs.count(i) > 1})
    if dup:
        errors.append(f"重复的对象定义 ID: {dup}")

    # 每个 PBXBuildFile 的 fileRef 必须指向一个真实存在的 PBXFileReference
    fr_ids = set(re.findall(r"^\s*([0-9A-F]{24}) /\*.*?\*/ = \{isa = PBXFileReference", text, re.M))
    bad = [r for r in re.findall(r"isa = PBXBuildFile; fileRef = ([0-9A-F]{24})", text) if r not in fr_ids]
    if bad:
        errors.append(f"失效的 fileRef: {bad}")

    print(f"磁盘 .swift           {len(disk):2d} 项")
    if errors:
        print("\n校验失败：")
        for e in errors:
            print("  -", e)
        return 1
    print("\nPASS: 磁盘文件与工程四处引用完全一致")
    return 0


if __name__ == "__main__":
    sys.exit(main())

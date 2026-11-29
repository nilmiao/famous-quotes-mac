#!/usr/bin/env python3
"""校验名言数据和肖像资源是否齐全，有问题退出码非 0。

用法：
    python3 scripts/check_data.py

检查项：quotes.json 每条必填字段非空、id 唯一；每条有对应的肖像
Resources/Portraits/<id>.jpg（带 portrait 字段的条目改查它指向的那张）且确实是 JPEG；
CREDITS.json 里有该肖像的授权记录；Portraits 目录里没有多余文件。
"""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RES = ROOT / "Resources"
REQUIRED = ["id", "nameZh", "nameEn", "years", "roleZh", "roleEn",
            "zh", "en", "sourceZh", "sourceEn"]


def main():
    errors = []
    quotes = json.loads((RES / "quotes.json").read_text(encoding="utf-8"))
    credits_path = RES / "CREDITS.json"
    credits = {}
    if credits_path.exists():
        credits = {c["id"]: c for c in json.loads(credits_path.read_text(encoding="utf-8"))}

    seen = set()
    portraits_used = set()
    all_ids = {q.get("id") for q in quotes}
    for i, q in enumerate(quotes):
        qid = q.get("id") or f"第 {i + 1} 条"
        for key in REQUIRED:
            if not str(q.get(key, "")).strip():
                errors.append(f"{qid}: 字段 {key} 为空")
        if qid in seen:
            errors.append(f"{qid}: id 重复")
        seen.add(qid)

        pid = q.get("portrait") or qid
        portraits_used.add(pid)
        if q.get("portrait"):
            if q["portrait"] not in all_ids:
                errors.append(f"{qid}: portrait 指向不存在的 id {q['portrait']}")
        elif not str(q.get("wiki", "")).strip():
            errors.append(f"{qid}: 既没有 wiki 也没有 portrait")
        img = RES / "Portraits" / f"{pid}.jpg"
        if not img.exists():
            errors.append(f"{qid}: 缺肖像 {img.relative_to(ROOT)}")
        else:
            head = img.read_bytes()[:3]
            if head != b"\xff\xd8\xff":
                errors.append(f"{qid}: {img.name} 不是 JPEG")
            elif img.stat().st_size < 8_000:
                errors.append(f"{qid}: {img.name} 只有 {img.stat().st_size} 字节，疑似损坏")
        if pid not in credits:
            errors.append(f"{qid}: CREDITS.json 里没有 {pid} 的授权记录")

    portraits = RES / "Portraits"
    if portraits.exists():
        for f in sorted(portraits.iterdir()):
            if f.name.startswith("."):
                continue
            if f.suffix != ".jpg" or f.stem not in portraits_used:
                errors.append(f"多余文件: {f.relative_to(ROOT)}")

    if errors:
        print(f"未通过，{len(errors)} 个问题：")
        for e in errors:
            print("  - " + e)
        return 1
    total = sum(f.stat().st_size for f in portraits.glob("*.jpg"))
    print(f"通过：{len(quotes)} 条名言，{len(portraits_used)} 张肖像，合计 {total / 1e6:.1f} MB")
    return 0


if __name__ == "__main__":
    sys.exit(main())

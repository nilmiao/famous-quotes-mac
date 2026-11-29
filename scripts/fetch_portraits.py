#!/usr/bin/env python3
"""从维基共享资源下载名人肖像，只收可自由使用的图片。

用法：
    python3 scripts/fetch_portraits.py            # 只补缺失的肖像
    python3 scripts/fetch_portraits.py --force    # 全部重新下载
    python3 scripts/fetch_portraits.py einstein   # 只处理指定 id

读取 Resources/quotes.json 里每条的 wiki（英文维基词条名），取词条主图；
若条目带 image 字段（Commons 文件名，不含 File: 前缀），则改用它指定的文件。
若条目带 trim 字段（[上, 右, 下, 左]，各为 0 到 1 的比例），下载后按比例裁掉四边，
用来把人物偏下偏小、带画框或白边的图裁成以脸为主的构图。
若条目带 portrait 字段（另一条的 id），表示同一个人的又一句话，共用那条的肖像，这里跳过不取图。
授权分两档：公有领域和 CC0 直接用；CC BY、CC BY-SA 可以用但必须署名，
CREDITS.json 里会标 attribution=true，应用据此在卡片上显示作者和授权。
其余授权（禁止改编 ND、禁止商用 NC、仅限合理使用等）一律跳过并在结尾列出，不会落盘。
输出：Resources/Portraits/<id>.jpg 与 Resources/CREDITS.json（来源和授权清单）。
自检：跑完后执行 python3 scripts/check_data.py。
"""
import html
import json
import re
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
QUOTES = ROOT / "Resources" / "quotes.json"
PORTRAITS = ROOT / "Resources" / "Portraits"
CREDITS = ROOT / "Resources" / "CREDITS.json"
API = "https://en.wikipedia.org/w/api.php"
UA = "QuoteCardsAssetFetcher/1.0 (desktop app portrait fetch script)"
WIDTH = 960


def http_get(url, retries=4):
    for attempt in range(retries):
        req = urllib.request.Request(url, headers={"User-Agent": UA})
        try:
            with urllib.request.urlopen(req, timeout=40) as resp:
                return resp.read()
        except urllib.error.HTTPError as e:
            if e.code in (429, 503) and attempt < retries - 1:
                # 维基对匿名脚本限流较紧，被拒后退避要给足
                time.sleep(20 * (attempt + 1))
                continue
            raise
        except urllib.error.URLError:
            if attempt < retries - 1:
                time.sleep(2 * (attempt + 1))
                continue
            raise


def api(**params):
    params.update(format="json", formatversion="2")
    return json.loads(http_get(API + "?" + urllib.parse.urlencode(params)))


def strip_html(text):
    # 去标签后还要还原 &amp; 这类实体，否则署名里会直接显示出来
    text = html.unescape(re.sub(r"<[^>]+>", "", text or ""))
    # Commons 对缺作者信息的老图会写成固定句式「No machine-readable author provided. X assumed ...」，取出 X
    assumed = re.search(r"No machine-readable author provided\.\s*(.+?)\s+assumed", text)
    if assumed:
        text = assumed.group(1)
    return re.sub(r"\s+", " ", text).strip()


def license_kind(meta):
    """返回 'free'（公有领域、CC0）、'attribution'（CC BY、CC BY-SA）或 None（不能用）。"""
    code = (meta.get("License", {}).get("value") or "").lower()
    short = (meta.get("LicenseShortName", {}).get("value") or "").lower()
    if code.startswith("pd") or code == "cc0":
        return "free"
    if any(k in short for k in ("public domain", "cc0", "no restrictions", "pd-")):
        return "free"
    # 应用会把照片去色、裁切，属于改编，所以 ND 不行；NC 也不收，免得以后分发时踩线
    name = code or short.replace(" ", "-")
    if name.startswith("cc-by") and "nc" not in name and "nd" not in name:
        return "attribution"
    # Commons 的「Attribution」模板：署名即可自由使用，常见于政府机构发布的照片
    if not code and short == "attribution":
        return "attribution"
    return None


def lead_image(title):
    data = api(action="query", titles=title, prop="pageimages", piprop="name", redirects="1")
    pages = data.get("query", {}).get("pages", [])
    return pages[0].get("pageimage") if pages else None


def image_info(filename, width):
    data = api(action="query", titles="File:" + filename, prop="imageinfo",
               iiprop="url|extmetadata|size", iiurlwidth=str(width))
    pages = data.get("query", {}).get("pages", [])
    infos = pages[0].get("imageinfo") if pages else None
    return infos[0] if infos else None


def pixel_size(path):
    text = subprocess.run(["sips", "-g", "pixelWidth", "-g", "pixelHeight", str(path)],
                          check=True, capture_output=True, text=True).stdout
    return (int(re.search(r"pixelWidth: (\d+)", text).group(1)),
            int(re.search(r"pixelHeight: (\d+)", text).group(1)))


def process(raw, out, trim):
    """统一转成 JPEG；有 trim 就先裁四边；宽度超过 WIDTH 再缩到 WIDTH，控制包体。"""
    def sips(*args):
        subprocess.run(["sips", *args], check=True, capture_output=True)

    sips("-s", "format", "jpeg", "-s", "formatOptions", "85", str(raw), "--out", str(out))
    if trim:
        top, right, bottom, left = trim
        w, h = pixel_size(out)
        # sips 的坑：--cropOffset 两个值里只要有一个是 0，整条裁切会被静默忽略且退出码仍为 0。
        # 所以偏移最小取 1 像素，并在裁完后核对实际尺寸。
        off_x = max(round(w * left), 1)
        off_y = max(round(h * top), 1)
        new_w = min(round(w * (1 - left - right)), w - off_x)
        new_h = min(round(h * (1 - top - bottom)), h - off_y)
        sips("-c", str(new_h), str(new_w), "--cropOffset", str(off_y), str(off_x), str(out))
        if pixel_size(out) != (new_w, new_h):
            raise RuntimeError(f"裁切没有生效：期望 {new_w}x{new_h}，实际 {pixel_size(out)}")
    if pixel_size(out)[0] > WIDTH:
        sips("--resampleWidth", str(WIDTH), str(out))


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    force = "--force" in sys.argv
    quotes = json.loads(QUOTES.read_text(encoding="utf-8"))
    PORTRAITS.mkdir(parents=True, exist_ok=True)
    credits = {}
    if CREDITS.exists():
        credits = {c["id"]: c for c in json.loads(CREDITS.read_text(encoding="utf-8"))}

    skipped, failed, done = [], [], []
    for q in quotes:
        qid = q["id"]
        if q.get("portrait") or (args and qid not in args):
            continue
        out = PORTRAITS / f"{qid}.jpg"
        if out.exists() and qid in credits and not force:
            continue
        try:
            filename = q.get("image") or lead_image(q["wiki"])
            if not filename:
                failed.append((qid, "词条没有主图"))
                continue
            trim = q.get("trim")
            # 要裁切的图先取大一档，裁完再缩，保住清晰度
            info = image_info(filename, 1920 if trim else WIDTH)
            if not info:
                failed.append((qid, f"取不到文件信息: {filename}"))
                continue
            meta = info.get("extmetadata", {})
            license_name = strip_html(meta.get("LicenseShortName", {}).get("value", "未知"))
            kind = license_kind(meta)
            if kind is None:
                skipped.append((qid, filename, license_name))
                continue
            url = info.get("thumburl") or info["url"]
            raw = PORTRAITS / f"{qid}.download"
            raw.write_bytes(http_get(url))
            process(raw, out, trim)
            raw.unlink()
            credits[qid] = {
                "id": qid,
                "file": filename,
                "author": strip_html(meta.get("Artist", {}).get("value", "")) or "未知",
                "license": license_name,
                "attribution": kind == "attribution",
                "source": info.get("descriptionurl", ""),
            }
            done.append(qid)
            print(f"ok    {qid:14s} {license_name:16s} {filename}")
            time.sleep(3)
        except Exception as e:  # 单条失败不影响其余
            failed.append((qid, repr(e)))
            for leftover in PORTRAITS.glob(f"{qid}.download"):
                leftover.unlink()

    ordered = [credits[q["id"]] for q in quotes if q["id"] in credits and not q.get("portrait")]
    CREDITS.write_text(json.dumps(ordered, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    print(f"\n下载 {len(done)} 张，授权不符跳过 {len(skipped)} 张，失败 {len(failed)} 张")
    for qid, filename, lic in skipped:
        print(f"skip  {qid:14s} {lic:16s} {filename}")
    for qid, why in failed:
        print(f"fail  {qid:14s} {why}")
    return 1 if (skipped or failed) else 0


if __name__ == "__main__":
    sys.exit(main())

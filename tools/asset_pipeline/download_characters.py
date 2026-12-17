#!/usr/bin/env python3
"""
Download curated Blue Archive SD character .glb models directly from
https://github.com/lihaohong6/BlueArchiveModels without modifying binaries.
"""

import os
import sys
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor, as_completed

PROJECT_ROOT = "/Users/mac/Documents/all project/模拟"
OUT_DIR = os.path.join(PROJECT_ROOT, "assets", "library", "characters")
BASE_URL = "https://raw.githubusercontent.com/lihaohong6/BlueArchiveModels/main/"

# 12 curated life-sim characters (avoiding existing ako.glb, ako_dress.glb, hina_dress.glb, chibi.glb/Hoshino)
CHARACTERS = [
    ("yuuka_pajama", "Yuuka (Pajama).glb", "早濑优香（睡衣）"),
    ("noa_pajama", "Noa (Pajama).glb", "生盐诺亚（睡衣）"),
    ("arisu_maid", "Arisu (Maid).glb", "天童爱丽丝（女仆）"),
    ("momoi_maid", "Momoi (Maid).glb", "才羽桃井（女仆）"),
    ("midori_maid", "Midori (Maid).glb", "才羽绿（女仆）"),
    ("mika", "Mika.glb", "圣园未花"),
    ("mari_idol", "Mari (Idol).glb", "伊落玛丽（偶像）"),
    ("kazusa_band", "Kazusa (Band).glb", "杏山千纱（乐队）"),
    ("shiroko_riding", "Shiroko (Riding).glb", "砂狼白子（骑行）"),
    ("aru_dress", "Aru (Dress).glb", "陆八魔阿露（礼服）"),
    ("hina", "Hina.glb", "空崎日奈（制服）"),
    ("kisaki", "Kisaki.glb", "龙华妃咲"),
]


def download_one(item):
    cid, remote_name, cn_name = item
    os.makedirs(OUT_DIR, exist_ok=True)
    dst = os.path.join(OUT_DIR, f"{cid}.glb")
    if os.path.exists(dst) and os.path.getsize(dst) > 100_000:
        return cid, remote_name, os.path.getsize(dst), "cached"

    url = BASE_URL + urllib.parse.quote(remote_name)
    tmp = dst + ".part"
    req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
    with urllib.request.urlopen(req, timeout=90) as resp:
        data = resp.read()
    # Quick GLB magic check: b'glTF'
    if len(data) < 100_000 or data[:4] != b"glTF":
        raise RuntimeError(f"Invalid GLB payload for {remote_name}: size={len(data)}, magic={data[:4]!r}")
    with open(tmp, "wb") as f:
        f.write(data)
    os.replace(tmp, dst)
    return cid, remote_name, len(data), "downloaded"


def main():
    results = []
    errors = []
    with ThreadPoolExecutor(max_workers=4) as ex:
        futs = {ex.submit(download_one, item): item for item in CHARACTERS}
        for fut in as_completed(futs):
            item = futs[fut]
            try:
                res = fut.result()
                results.append(res)
                print(f"[OK] {res[0]:16s} <- {res[1]:24s} ({res[2]/1048576:.2f} MB) [{res[3]}]", flush=True)
            except Exception as e:
                errors.append((item, str(e)))
                print(f"[ERR] {item[0]} <- {item[1]}: {e}", file=sys.stderr, flush=True)
    print(f"Done: {len(results)} succeeded, {len(errors)} failed.")
    if errors:
        sys.exit(1)


if __name__ == "__main__":
    main()

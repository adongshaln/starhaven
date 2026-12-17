#!/usr/bin/env python3
"""
Upgrade all 16 active game character GLBs in assets/characters/ (4) and
assets/library/characters/ (12) to their kotonbu/BlueArchiveModels fixed
versions (278 backwards-triangle fixes, 64-tile mouth sets, extra animations)
AND apply GPU-accelerated Real-ESRGAN anime super-resolution (realesrgan-x4plus-anime)
to embedded PNG textures while keeping ALL geometry, bones, weights, materials,
and animations 100% byte-for-byte intact.
"""

import glob
import io
import json
import os
import shutil
import struct
import subprocess
import sys
import time
from PIL import Image

PROJ = "/Users/mac/Documents/all project/模拟"
ALL_DIR = os.path.join(PROJ, "assets", "library", "characters_all")
ESRGAN_BIN = "/tmp/realesrgan/realesrgan-ncnn-vulkan"
ESRGAN_MODELS = "/tmp/realesrgan/models"
WORK_ROOT = "/tmp/realesrgan_upgrade_work"

MAPPING = [
    ("assets/characters/ako.glb", "Ako.glb"),
    ("assets/characters/ako_dress.glb", "Ako (Dress).glb"),
    ("assets/characters/chibi.glb", "Hoshino.glb"),
    ("assets/characters/hina_dress.glb", "Hina (Dress).glb"),
    ("assets/library/characters/arisu_maid.glb", "Arisu (Maid).glb"),
    ("assets/library/characters/aru_dress.glb", "Aru (Dress).glb"),
    ("assets/library/characters/hina.glb", "Hina.glb"),
    ("assets/library/characters/kazusa_band.glb", "Kazusa (Band).glb"),
    ("assets/library/characters/kisaki.glb", "Kisaki.glb"),
    ("assets/library/characters/mari_idol.glb", "Mari (Idol).glb"),
    ("assets/library/characters/midori_maid.glb", "Midori (Maid).glb"),
    ("assets/library/characters/mika.glb", "Mika.glb"),
    ("assets/library/characters/momoi_maid.glb", "Momoi (Maid).glb"),
    ("assets/library/characters/noa_pajama.glb", "Noa (Pajama).glb"),
    ("assets/library/characters/shiroko_riding.glb", "Shiroko (Riding).glb"),
    ("assets/library/characters/yuuka_pajama.glb", "Yuuka (Pajama).glb"),
]


def pad4(b: bytes, fill: bytes = b"\x00") -> bytes:
    rem = len(b) % 4
    return b if rem == 0 else b + fill * (4 - rem)


def target_size_for_image(name: str, w: int, h: int):
    mx = max(w, h)
    if mx <= 32 or mx >= 1024:
        return None
    low = name.lower()
    is_mouth_tile = ("mouth" in low) and ("eye" not in low)
    if is_mouth_tile:
        tw = min(256, w * 2)
        th = min(256, h * 2)
        return (tw, th) if (tw > w or th > h) else None
    if mx <= 256:
        tw = min(1024, w * 4)
        th = min(1024, h * 4)
        return (tw, th) if (tw > w or th > h) else None
    # 257..999 (mostly 512x512 Body/Hair/Halo): 4x SR -> crisp 2x supersampled 1024
    tw = min(1024, w * 2)
    th = min(1024, h * 2)
    return (tw, th) if (tw > w or th > h) else None


def upgrade_one_glb(src_glb: str, dst_glb: str, work_tag: str) -> dict:
    raw = open(src_glb, "rb").read()
    magic, version, total_len = struct.unpack_from("<4sII", raw, 0)
    assert magic == b"glTF" and version == 2, f"Bad GLB header: {src_glb}"
    jlen, jtype = struct.unpack_from("<II", raw, 12)
    assert jtype == 0x4E4F534A
    j = json.loads(raw[20 : 20 + jlen].decode("utf-8"))

    bin_off = 20 + jlen
    blen, btype = struct.unpack_from("<II", raw, bin_off)
    assert btype == 0x004E4942
    bin_data = raw[bin_off + 8 : bin_off + 8 + blen]

    bvs = j.get("bufferViews", [])
    images = j.get("images", [])

    # Verify no accessor shares an image bufferView
    acc_bvs = set()
    for a in j.get("accessors", []):
        if "bufferView" in a:
            acc_bvs.add(a["bufferView"])
        if "sparse" in a:
            sp = a["sparse"]
            if "indices" in sp and "bufferView" in sp["indices"]:
                acc_bvs.add(sp["indices"]["bufferView"])
            if "values" in sp and "bufferView" in sp["values"]:
                acc_bvs.add(sp["values"]["bufferView"])

    img_bv_info = {}
    for idx, im in enumerate(images):
        if "bufferView" not in im:
            continue
        bv_idx = im["bufferView"]
        assert bv_idx not in acc_bvs, f"Shared bufferView {bv_idx} between image and accessor!"
        if bv_idx not in img_bv_info:
            img_bv_info[bv_idx] = im.get("name", f"img_{idx}")

    # Verify non-overlapping bufferViews so sequential 4-byte aligned repacking is 100% safe
    ranges = sorted((bv.get("byteOffset", 0), bv.get("byteOffset", 0) + bv["byteLength"], i) for i, bv in enumerate(bvs))
    for k in range(len(ranges) - 1):
        assert ranges[k][1] <= ranges[k + 1][0], f"Overlapping bufferViews in {src_glb}: {ranges[k]} vs {ranges[k+1]}"

    # Prepare batch directory for Real-ESRGAN
    c_work = os.path.join(WORK_ROOT, work_tag)
    in_dir = os.path.join(c_work, "in")
    out_dir = os.path.join(c_work, "out")
    shutil.rmtree(c_work, ignore_errors=True)
    os.makedirs(in_dir, exist_ok=True)
    os.makedirs(out_dir, exist_ok=True)

    targets = {}  # bv_idx -> (name, (w,h), (tw,th))
    for bv_idx, im_name in img_bv_info.items():
        bv = bvs[bv_idx]
        off = bv.get("byteOffset", 0)
        chunk = bin_data[off : off + bv["byteLength"]]
        if chunk[:8] != b"\x89PNG\r\n\x1a\n":
            continue
        im_pil = Image.open(io.BytesIO(chunk))
        w, h = im_pil.size
        tgt = target_size_for_image(im_name, w, h)
        if tgt is None:
            continue
        in_path = os.path.join(in_dir, f"bv_{bv_idx}.png")
        with open(in_path, "wb") as f:
            f.write(chunk)
        targets[bv_idx] = (im_name, (w, h), tgt)

    if targets:
        cmd = [
            ESRGAN_BIN,
            "-i", in_dir,
            "-o", out_dir,
            "-m", ESRGAN_MODELS,
            "-n", "realesrgan-x4plus-anime",
            "-s", "4",
            "-f", "png",
        ]
        proc = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        if proc.returncode != 0:
            raise RuntimeError(f"Real-ESRGAN failed on {work_tag}: {proc.stderr}")

    replaced_bytes = {}
    upscaled_summary = []
    for bv_idx, (im_name, (w, h), (tw, th)) in targets.items():
        out_path = os.path.join(out_dir, f"bv_{bv_idx}.png")
        if not os.path.exists(out_path):
            raise RuntimeError(f"Missing upscaled file {out_path}")
        im_sr = Image.open(out_path)
        if im_sr.size != (tw, th):
            im_sr = im_sr.resize((tw, th), Image.Resampling.LANCZOS)
        buf = io.BytesIO()
        im_sr.save(buf, format="PNG", compress_level=6, optimize=True)
        replaced_bytes[bv_idx] = buf.getvalue()
        upscaled_summary.append((im_name, f"{w}x{h}->{tw}x{th}"))

    # Rebuild BIN buffer cleanly with 4-byte alignment
    new_bin = bytearray()
    for i, bv in enumerate(bvs):
        while len(new_bin) % 4 != 0:
            new_bin.append(0)
        new_off = len(new_bin)
        if i in replaced_bytes:
            payload = replaced_bytes[i]
        else:
            old_off = bv.get("byteOffset", 0)
            payload = bin_data[old_off : old_off + bv["byteLength"]]
        new_bin.extend(payload)
        bv["byteOffset"] = new_off
        bv["byteLength"] = len(payload)

    while len(new_bin) % 4 != 0:
        new_bin.append(0)

    j["buffers"][0]["byteLength"] = len(new_bin)
    new_json = pad4(json.dumps(j, separators=(",", ":"), ensure_ascii=False).encode("utf-8"), b" ")
    new_total = 12 + 8 + len(new_json) + 8 + len(new_bin)

    out_glb_bytes = bytearray()
    out_glb_bytes.extend(struct.pack("<4sII", b"glTF", 2, new_total))
    out_glb_bytes.extend(struct.pack("<II", len(new_json), 0x4E4F534A))
    out_glb_bytes.extend(new_json)
    out_glb_bytes.extend(struct.pack("<II", len(new_bin), 0x004E4942))
    out_glb_bytes.extend(new_bin)

    tmp_dst = dst_glb + ".tmp"
    with open(tmp_dst, "wb") as f:
        f.write(out_glb_bytes)
    os.replace(tmp_dst, dst_glb)

    shutil.rmtree(c_work, ignore_errors=True)
    return {
        "dst": dst_glb,
        "src_mb": round(len(raw) / 1048576, 2),
        "dst_mb": round(len(out_glb_bytes) / 1048576, 2),
        "upscaled_count": len(replaced_bytes),
        "total_images": len(images),
        "sample_upscales": [x for x in upscaled_summary if not ("mouth" in x[0].lower() and "eye" not in x[0].lower())][:5],
    }


def clean_stale_extracted_pngs(glb_path: str) -> int:
    folder = os.path.dirname(glb_path)
    stem = os.path.splitext(os.path.basename(glb_path))[0]
    removed = 0
    for pattern in (f"{stem}_*.png", f"{stem}_*.png.import"):
        for p in glob.glob(os.path.join(folder, pattern)):
            os.remove(p)
            removed += 1
    return removed


def main():
    assert os.path.isfile(ESRGAN_BIN), f"Missing {ESRGAN_BIN}"
    t0 = time.time()
    os.makedirs(WORK_ROOT, exist_ok=True)
    report = []
    for idx, (rel_dst, src_name) in enumerate(MAPPING, 1):
        src_glb = os.path.join(ALL_DIR, src_name)
        dst_glb = os.path.join(PROJ, rel_dst)
        stem = os.path.splitext(os.path.basename(rel_dst))[0]
        t1 = time.time()
        removed = clean_stale_extracted_pngs(dst_glb)
        info = upgrade_one_glb(src_glb, dst_glb, f"{idx:02d}_{stem}")
        dt = time.time() - t1
        report.append(info)
        print(
            f"[{idx:2d}/16] {stem:16s} <- {src_name:20s} | "
            f"{info['src_mb']:5.2f}MB -> {info['dst_mb']:5.2f}MB | "
            f"SR={info['upscaled_count']:2d}/{info['total_images']:2d} | "
            f"cleaned={removed:2d} | {dt:.1f}s | {info['sample_upscales'][:3]}",
            flush=True,
        )
    shutil.rmtree(WORK_ROOT, ignore_errors=True)
    print(f"\nAll 16 characters upgraded & super-resolved in {time.time() - t0:.1f}s!")


if __name__ == "__main__":
    main()

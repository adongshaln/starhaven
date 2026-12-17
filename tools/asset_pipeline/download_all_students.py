#!/usr/bin/env python3
"""
Download all named Blue Archive student .glb models from kotonbu/BlueArchiveModels
(the actively maintained superset fork of lihaohong6/BlueArchiveModels with
278 backwards-triangle fixes, 141 restored mouth-tile sets, 127+ extra animations,
and 30+ newer student outfits) into assets/library/characters_all/ (isolated via
.gdignore so Godot does not auto-import 300+ GLBs at once).

Also inspects every downloaded GLB (mesh/vertex/triangle/joint/animation counts
and max texture resolution) and writes manifest_all_students.json.
"""

import hashlib
import json
import os
import struct
import sys
import time
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor, as_completed

PROJECT_ROOT = "/Users/mac/Documents/all project/模拟"
OUT_DIR = os.path.join(PROJECT_ROOT, "assets", "library", "characters_all")
MANIFEST_OUT = os.path.join(OUT_DIR, "manifest_all_students.json")

MODELS_JSON_URL = "https://raw.githubusercontent.com/kotonbu/ba-motion-swap/main/models.json"
DEFAULT_REPO = "kotonbu/BlueArchiveModels"
DEFAULT_COMMIT = "eb41e623b35a5cd3a6adae9a3087ca32372af771"

NON_STUDENT_KEYWORDS = (
    "Mob",
    "Food Truck",
    "Rio's Bot",
    "(Raid)",
    "(Boss)",
    "(Hovercraft)",
    "Masked Kyogeki",
    "Material Development Club Member",
)

MAX_WORKERS = 10
MAX_RETRIES = 4


def is_student_entry(entry: dict) -> bool:
    name = entry.get("name", "")
    return not any(kw in name for kw in NON_STUDENT_KEYWORDS)


def git_blob_sha1(data: bytes) -> str:
    header = f"blob {len(data)}\0".encode("ascii")
    return hashlib.sha1(header + data).hexdigest()


def inspect_glb_metrics(path: str) -> dict:
    with open(path, "rb") as f:
        data = f.read()
    if len(data) < 28 or data[:4] != b"glTF":
        raise ValueError("Invalid GLB magic header")
    jlen, jtype = struct.unpack_from("<II", data, 12)
    j = json.loads(data[20 : 20 + jlen].decode("utf-8"))
    bin_off = 20 + jlen
    bin_data = b""
    if bin_off + 8 <= len(data):
        blen, _ = struct.unpack_from("<II", data, bin_off)
        bin_data = data[bin_off + 8 : bin_off + 8 + blen]

    acc = j.get("accessors", [])
    meshes = j.get("meshes", [])
    verts = 0
    tris = 0
    for m in meshes:
        for p in m.get("primitives", []):
            attrs = p.get("attributes", {})
            if "POSITION" in attrs:
                verts += acc[attrs["POSITION"]]["count"]
            if "indices" in p:
                tris += acc[p["indices"]]["count"] // 3
            elif "POSITION" in attrs:
                tris += acc[attrs["POSITION"]]["count"] // 3

    bvs = j.get("bufferViews", [])
    max_w = max_h = 0
    images = j.get("images", [])
    for im in images:
        if "bufferView" in im:
            bv = bvs[im["bufferView"]]
            off = bv.get("byteOffset", 0)
            sz = bv["byteLength"]
            chunk = bin_data[off : off + sz]
            if chunk[:8] == b"\x89PNG\r\n\x1a\n" and len(chunk) >= 24:
                w, h = struct.unpack_from(">II", chunk, 16)
                if w * h > max_w * max_h:
                    max_w, max_h = w, h

    skins = j.get("skins", [])
    joints = sum(len(s.get("joints", [])) for s in skins)
    anims = [a.get("name", "") for a in j.get("animations", [])]
    return {
        "file_size_bytes": len(data),
        "mesh_count": len(meshes),
        "vertex_count": verts,
        "triangle_count": tris,
        "joint_count": joints,
        "texture_count": len(images),
        "max_texture_wh": [max_w, max_h],
        "animation_count": len(anims),
        "has_cafe_idle": "Cafe_Idle" in anims,
        "has_cafe_walk": "Cafe_Walk" in anims,
    }


def download_one(entry: dict, repo: str, commit: str) -> dict:
    remote_file = entry["file"]
    expected_size = int(entry.get("size", 0))
    expected_sha = str(entry.get("sha", ""))
    dst = os.path.join(OUT_DIR, remote_file)

    status = "cached"
    need_download = True
    if os.path.exists(dst) and os.path.getsize(dst) == expected_size and expected_size > 10000:
        with open(dst, "rb") as f:
            head = f.read(4)
        if head == b"glTF":
            need_download = False

    if need_download:
        url = f"https://raw.githubusercontent.com/{repo}/{commit}/" + urllib.parse.quote(remote_file)
        last_err = None
        for attempt in range(1, MAX_RETRIES + 1):
            try:
                req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
                with urllib.request.urlopen(req, timeout=120) as resp:
                    data = resp.read()
                if len(data) < 10000 or data[:4] != b"glTF":
                    raise RuntimeError(f"Bad GLB payload (len={len(data)}, magic={data[:4]!r})")
                if expected_size > 0 and len(data) != expected_size:
                    raise RuntimeError(f"Size mismatch: got {len(data)}, expected {expected_size}")
                if expected_sha and git_blob_sha1(data) != expected_sha:
                    raise RuntimeError(f"SHA mismatch for {remote_file}")
                tmp = dst + ".part"
                with open(tmp, "wb") as f:
                    f.write(data)
                os.replace(tmp, dst)
                status = "downloaded"
                last_err = None
                break
            except Exception as e:
                last_err = e
                time.sleep(1.5 * attempt)
        if last_err is not None:
            raise last_err

    metrics = inspect_glb_metrics(dst)
    return {
        "name": entry["name"],
        "base": entry.get("base", ""),
        "variant": entry.get("variant", ""),
        "file": remote_file,
        "icon": entry.get("icon"),
        "sha": expected_sha,
        "status": status,
        **metrics,
    }


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    gdignore = os.path.join(OUT_DIR, ".gdignore")
    if not os.path.exists(gdignore):
        with open(gdignore, "w", encoding="utf-8") as f:
            f.write("")

    req = urllib.request.Request(MODELS_JSON_URL, headers={"User-Agent": "Mozilla/5.0"})
    meta = json.loads(urllib.request.urlopen(req, timeout=30).read().decode("utf-8"))
    repo = meta.get("repo", DEFAULT_REPO)
    commit = meta.get("commit", DEFAULT_COMMIT)
    all_models = meta.get("models", [])
    students = [m for m in all_models if is_student_entry(m)]
    skipped = [m["name"] for m in all_models if not is_student_entry(m)]

    total_gb = sum(int(m.get("size", 0)) for m in students) / (1024**3)
    print(f"Source: https://github.com/{repo} @ {commit[:10]}")
    print(f"Target: {OUT_DIR}")
    print(f"Downloading {len(students)} student GLBs ({total_gb:.2f} GB), skipping {len(skipped)} non-student mobs/bosses/vehicles...", flush=True)

    results = []
    errors = []
    done_bytes = 0
    t0 = time.time()
    with ThreadPoolExecutor(max_workers=MAX_WORKERS) as ex:
        futs = {ex.submit(download_one, m, repo, commit): m for m in students}
        for idx, fut in enumerate(as_completed(futs), 1):
            m = futs[fut]
            try:
                res = fut.result()
                results.append(res)
                done_bytes += res["file_size_bytes"]
                if idx % 20 == 0 or idx == len(students):
                    elapsed = max(0.1, time.time() - t0)
                    mb_s = (done_bytes / 1048576) / elapsed
                    print(f"[{idx:3d}/{len(students)}] {done_bytes/1024**3:.2f}/{total_gb:.2f} GB ({mb_s:.2f} MB/s) last={res['name']} [{res['status']}]", flush=True)
            except Exception as e:
                errors.append({"name": m["name"], "file": m["file"], "error": str(e)})
                print(f"[ERR] {m['name']}: {e}", file=sys.stderr, flush=True)

    results.sort(key=lambda r: r["name"].lower())
    unique_bases = sorted({r["base"] for r in results if r.get("base")})
    max_tris = max((r["triangle_count"] for r in results), default=0)
    min_tris = min((r["triangle_count"] for r in results), default=0)
    avg_tris = int(sum(r["triangle_count"] for r in results) / max(1, len(results)))
    tex_dist = {}
    for r in results:
        k = f"{r['max_texture_wh'][0]}x{r['max_texture_wh'][1]}"
        tex_dist[k] = tex_dist.get(k, 0) + 1

    manifest = {
        "schema_version": "1.0",
        "source_repo": f"https://github.com/{repo}",
        "upstream_origin_repo": "https://github.com/lihaohong6/BlueArchiveModels",
        "commit": commit,
        "downloaded_at_utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "summary": {
            "total_students_models": len(results),
            "unique_student_names": len(unique_bases),
            "failed_count": len(errors),
            "skipped_non_students": skipped,
            "total_size_gb": round(sum(r["file_size_bytes"] for r in results) / (1024**3), 3),
            "triangle_count_min_avg_max": [min_tris, avg_tris, max_tris],
            "max_texture_resolution_distribution": tex_dist,
            "with_cafe_idle": sum(1 for r in results if r["has_cafe_idle"]),
            "with_cafe_walk": sum(1 for r in results if r["has_cafe_walk"]),
        },
        "errors": errors,
        "students": results,
    }
    with open(MANIFEST_OUT, "w", encoding="utf-8") as f:
        json.dump(manifest, f, ensure_ascii=False, indent=2)

    print("\n=== SUMMARY ===")
    print(json.dumps(manifest["summary"], ensure_ascii=False, indent=2))
    if errors:
        print(f"FAILED ({len(errors)}):", errors, file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Local universal build. With --verify, exercise an isolated copy before exporting.

Run from macOS with Godot 4.7.2 and its matching export template installed.
Optional --template can point to a standalone macos.zip instead.
"""
import argparse
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import uuid

ROOT = Path(__file__).resolve().parents[2]
APP = "星穗镇.app"
PROBE = Path(__file__).with_name("release_check.gd")


def checked(args, log, cwd, extra=None, timeout=300):
    env = {k: v for k, v in os.environ.items() if not k.startswith(("LLM_", "STARHAVEN_"))}
    env.update(extra or {})
    with log.open("w") as f:
        p = subprocess.run(args, env=env, cwd=cwd, timeout=timeout, stdout=f, stderr=subprocess.STDOUT)
    text = log.read_text(errors="replace")
    bad = ("SCRIPT ERROR:", "ERROR:", "FAIL ", "leaked at exit", "still in use at exit")
    if p.returncode or any(s in text for s in bad):
        details = [line for line in text.splitlines() if any(s in line for s in bad)]
        tail = "\n".join(details[:10] or text.splitlines()[-12:])
        raise RuntimeError(f"{log.name} (exit {p.returncode})\n{tail}")


def prepare(src, template):
    # Explicit list keeps .godot, user settings, production credentials,
    # draft stories and the authors' working files outside all exports.
    src.mkdir()
    for directory in ["scripts", "assets", "scenes", "addons"]:
        shutil.copytree(ROOT / directory, src / directory, ignore=shutil.ignore_patterns(".DS_Store", "*.tmp", ".*.swp"))
    presets = (ROOT / "export_presets.cfg").read_text()
    if template:
        if not template.is_file() or template.name.lower().endswith(".tpz"):
            raise ValueError("--template needs an extracted macos.zip")
        for kind in ["release", "debug"]:
            flag = f"custom_template/{kind}"
            presets = presets.replace(f'{flag}=""', f'{flag}="{template.resolve()}"')
    (src / "export_presets.cfg").write_text(presets)
    return (ROOT / "project.godot").read_text()


def build(godot, src, out, logs):
    out.mkdir()
    app = out / APP
    print(f"Exporting {out.name}", flush=True)
    checked([godot, "--headless", "--path", ".", "--import", "--log-file", logs / "import.engine"],
            logs / "import.log", src)
    checked([godot, "--headless", "--path", ".", "--log-file", logs / "export.engine",
             "--export-release", "macOS", app], logs / "export.log", src)
    checked(["codesign", "--verify", "--deep", "--strict", app], logs / "sign.log", src)
    exe = app / "Contents" / "MacOS" / "星穗镇"
    arch = logs / "arch.log"
    checked(["lipo", "-archs", str(exe)], arch, src)
    if not {"x86_64", "arm64"} <= set(arch.read_text().split()):
        raise RuntimeError(f"Missing CPU architecture: {arch.read_text()}")
    return app


def verify(godot, src, config, root, logs):
    profile = "starhaven-check-" + uuid.uuid4().hex
    test_folder = Path.home() / "Library" / "Application Support" / profile
    if test_folder.exists():
        raise RuntimeError("Test profile already exists")
    clause = 'config/custom_user_dir_name="' + profile + '"'
    qa, n = re.subn(r"^config/custom_user_dir_name=.*$", clause, config, flags=re.M)
    if n != 1:
        raise ValueError("Cannot isolate the test profile")
    if "[autoload]" not in qa:
        raise ValueError("Missing [autoload] in project settings")
    (src / "project.godot").write_text(qa.replace("[autoload]", '[autoload]\nReleaseProbe="*res://release_check.gd"'))
    shutil.copy2(PROBE, src / PROBE.name)
    try:
        app = build(godot, src, root / "check", logs)
        exe = app / "Contents" / "MacOS" / "星穗镇"
        for phase in ["new", "resume", "chapters"]:
            stamp = logs / (phase + ".ok")
            if stamp.exists():
                raise FileExistsError(stamp)
            checked([exe, "--windowed", "--audio-driver", "Dummy", "--resolution", "1280x800",
                     "--quit-after", "15000", "--log-file", logs / (phase + ".engine")],
                    logs / (phase + ".log"), root, {"STARHAVEN_CHECK_OUT": str(logs), "STARHAVEN_PHASE": phase},
                    timeout=210)
            print(stamp.read_text(), flush=True)
    finally:
        (src / PROBE.name).unlink(missing_ok=True)
        (src / (PROBE.name + ".uid")).unlink(missing_ok=True)
        if test_folder.is_dir() and not test_folder.is_symlink():
            shutil.rmtree(test_folder)


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("directory", type=Path, help="A new, empty directory for the build")
    ap.add_argument("--template", type=Path)
    ap.add_argument("--godot", default=shutil.which("godot") or "/Applications/Godot.app/Contents/MacOS/Godot")
    ap.add_argument("--verify", action="store_true", help="Play through the opening, then restart and load progress")
    ap.add_argument("--zip", action="store_true", help="Also create a Finder archive")
    args = ap.parse_args()
    if sys.platform != "darwin":
        ap.error("Requires macOS")
    out = args.directory.resolve()
    if out.exists() and any(out.iterdir()):
        ap.error(f"Output folder must be empty: {out}")
    logs = out / "checks"
    logs.mkdir(parents=True)
    if ROOT in out.parents:
        (out / ".gdignore").touch()
    with tempfile.TemporaryDirectory(prefix="starhaven-build-") as tmp:
        root = Path(tmp)
        src = root / "source"
        config = prepare(src, args.template)
        if args.verify:
            verify(args.godot, src, config, root, logs)
        (src / "project.godot").write_text(config)
        app = build(args.godot, src, root / "local", logs)
        data = next((app / "Contents" / "Resources").glob("*.pck"))
        if b"release_check.gd" in data.read_bytes():
            raise RuntimeError("Release contains temporary test resources")
        shutil.move(str(app), out / APP)
    if args.zip:
        checked(["ditto", "-c", "-k", "--keepParent", "--sequesterRsrc", out / APP,
                 out / "星穗镇-macOS.zip"], logs / "package.log", out)
    print(out / APP)


if __name__ == "__main__":
    main()

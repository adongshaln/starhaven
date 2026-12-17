#!/usr/bin/env python3
"""Run smoke/specialist suites on a fresh import with a disposable local profile."""
from concurrent.futures import ThreadPoolExecutor
import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import time
import uuid

ROOT = Path(__file__).resolve().parents[2]
TESTS = ["smoke"] + sorted(p.stem for p in (ROOT / "tests").glob("test_*.gd"))


def userdir(profile):
    if sys.platform == "darwin":
        base = Path.home() / "Library" / "Application Support"
    elif os.name == "nt":
        base = Path(os.environ["APPDATA"])
    else:
        base = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local" / "share")
    return base / profile


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("suites", nargs="*", help="For example test_campaign test_first_year. Default: all.")
    parser.add_argument("--jobs", type=int, default=2)
    parser.add_argument("--report", type=Path, help="A new directory for test logs and a JSON summary")
    parser.add_argument("--capture-terms", type=Path, help="Only replay the four-year campaign and write playable samples to a new directory")
    parser.add_argument("--worlds", type=int, help="Override island site test world count")
    parser.add_argument("--timeout", type=int, default=240, help="Time limit per process in seconds")
    parser.add_argument("--godot", default=shutil.which("godot") or "/Applications/Godot.app/Contents/MacOS/Godot")
    args = parser.parse_args()
    selected = list(dict.fromkeys(args.suites or TESTS))
    if set(selected) - set(TESTS) or args.jobs < 1:
        parser.error(f"Use positive --jobs and one of {', '.join(TESTS)}")
    if args.capture_terms:
        if args.suites or args.capture_terms.exists():
            parser.error("Use --capture-terms alone with a new output directory")
        selected = ["capture_terms"]
    profile = "starhaven-tests-" + uuid.uuid4().hex
    folder = userdir(profile)
    if folder.exists():
        raise RuntimeError("Expected unused test directory")
    with tempfile.TemporaryDirectory(prefix="starhaven-suite-") as tmp:
        root = Path(tmp) / "source"
        logs = (args.report or Path(tmp) / "logs").resolve()
        logs.mkdir(parents=True, exist_ok=False)
        if ROOT in logs.parents:
            (logs / ".gdignore").touch()
        env = {k: v for k, v in os.environ.items() if not k.startswith(("LLM_", "OPENAI_", "STARHAVEN_"))}
        if args.worlds is not None:
            env["STARHAVEN_WORLDS"] = str(args.worlds)
        for directory in ("assets", "scripts", "scenes", "tests", "addons"):
            shutil.copytree(ROOT / directory, root / directory, ignore=shutil.ignore_patterns(".DS_Store", "*.tmp"))
        if args.capture_terms:
            shutil.copy2(ROOT / "tools/settlement/capture_terms.gd", root / "tests/capture_terms.gd")
            # Sample content can only come from the campaign we are about to run.
            shutil.rmtree(root / "assets/campaign", ignore_errors=True)
        settings = (ROOT / "project.godot").read_text()
        pattern = r"^config/custom_user_dir_name(\.[^=]+)?=.*$"
        text, count = re.subn(pattern, lambda m: f'config/custom_user_dir_name{m.group(1) or ""}="{profile}"', settings, flags=re.M)
        if not count or "config/use_custom_user_dir=true" not in text:
            raise ValueError("Cannot isolate user files")
        (root / "project.godot").write_text(text)

        def run(name):
            cmd = [args.godot, "--headless", "--path", str(root), "--log-file", str(logs / (name + ".engine"))]
            if name == "import":
                cmd += ["--import"]
            elif name == "smoke":
                cmd += ["--", "--smoke-test"]
            else:
                cmd += ["-s", f"res://tests/{name}.gd"]
            start = time.monotonic()
            path = logs / (name + ".log")
            with path.open("w") as f:
                try:
                    code = subprocess.run(cmd, stdout=f, stderr=subprocess.STDOUT, env=env, timeout=args.timeout, cwd=root).returncode
                except subprocess.TimeoutExpired:
                    code = -1
            lines = path.read_text(errors="replace").splitlines()
            bad = [l for l in lines if any(w in l for w in ("ERROR:", "FAIL", "WARNING:", "leaked at exit"))]
            notes = [l for l in lines if "PASS" in l]
            passed = code == 0 and not bad and (name == "import" or bool(notes))
            msg = (bad or notes[-1:] or lines[-3:] or ["no output"])[0].strip()
            elapsed = round(time.monotonic() - start, 2)
            print("OK" if passed else "FAIL", f"{name}  {elapsed}s", "" if passed and name == "import" else msg[:145], flush=True)
            return dict(suite=name, passed=passed, seconds=elapsed, status=code, diagnostics=bad[:12], evidence=notes[-3:])

        try:
            if not run("import")["passed"]:
                return 1
            with ThreadPoolExecutor(max_workers=args.jobs) as pool:
                report = list(pool.map(run, selected))
            (logs / "summary.json").write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n")
            passed = sum(x["passed"] for x in report)
            if args.capture_terms and passed == len(report):
                files = sorted((root / "assets/campaign").glob("*.town"))
                if len(files) != 6:
                    raise RuntimeError("Expected six separate towns")
                args.capture_terms.mkdir(parents=True)
                for f in files:
                    shutil.copyfile(f, args.capture_terms / f.name)
                    print(f.name, f.stat().st_size)
            print(f"{passed}/{len(report)} passed")
            return int(passed != len(report))
        finally:
            if folder.is_dir() and not folder.is_symlink():
                shutil.rmtree(folder)


if __name__ == "__main__":
    raise SystemExit(main())

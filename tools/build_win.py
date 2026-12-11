"""Builds the Windows game for people without Godot: one Slampipe.exe (the game packed inside) and the locale-fix dll,
zipped with a how-to-play note.

    python tools/build_win.py [--godot=PATH] [--out=DIR]      (or set GODOT to the Godot console exe)

Uses export_presets.cfg's "Windows" preset (tools, tests, docs and the raw sound takes stay out) and the Godot 4.7.1
Windows export templates (Godot's Editor > Manage Export Templates installs them). Writes
<out>/slampipe/ (the unzipped game) and <out>/Slampipe-windows-<YYYY-MM-DD>.zip, <out> defaulting to ../builds next
to the repo. The note comes from tools/build_readme.txt. It re-imports first, so scripts added since the last editor
run (a new class_name) are known to the build.
"""
import datetime
import os
import shutil
import subprocess
import sys
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GODOT = os.environ.get("GODOT", os.path.expanduser(r"~\OneDrive\Documents\Godot\Godot_v4.7.1-stable_win64_console.exe"))


def arg(name, default):
    for a in sys.argv[1:]:
        if a.startswith("--" + name + "="):
            return a.split("=", 1)[1]
    return default


def export(godot, preset, target):
    """Imports, then exports export_presets.cfg's `preset` to `target` with the commit stamped in. Stops the build
    when the export fails; returns the error lines Godot printed otherwise. (tools/build_deck.py uses it too.)"""
    subprocess.run([godot, "--headless", "--path", ROOT, "--import", "--", "--build"], check=True)
    # The commit goes in with it, so a play log from this build says which version it was (PlayLog.git_head).
    commit = subprocess.run(["git", "-C", ROOT, "rev-parse", "HEAD"], capture_output=True, text=True).stdout.strip()
    dirty = subprocess.run(["git", "-C", ROOT, "status", "--porcelain", "--untracked-files=no"],
                           capture_output=True, text=True).stdout.strip()
    stamp = os.path.join(ROOT, "build_stamp.txt")
    with open(stamp, "w") as f:
        f.write("%s%s %s\n" % (commit or "unknown", "+changes" if dirty else "", datetime.date.today().isoformat()))
    try:
        r = subprocess.run([godot, "--headless", "--path", ROOT, "--export-release", preset, target, "--", "--build"],
                           capture_output=True, text=True)
    finally:
        os.remove(stamp)
    errors = [l for l in (r.stdout + r.stderr).splitlines() if "ERROR" in l]
    if r.returncode != 0 or not os.path.exists(target):
        print("\n".join(errors) or r.stdout[-2000:] + r.stderr[-2000:])
        sys.exit("export failed")
    return errors


def main():
    godot = arg("godot", GODOT)
    out = os.path.abspath(arg("out", os.path.join(ROOT, "..", "builds")))
    game_dir = os.path.join(out, "slampipe")
    shutil.rmtree(game_dir, ignore_errors=True)
    os.makedirs(game_dir)
    exe = os.path.join(game_dir, "Slampipe.exe")
    errors = export(godot, "Windows", exe)
    shutil.copy(os.path.join(ROOT, "tools", "build_readme.txt"), os.path.join(game_dir, "README.txt"))
    day = datetime.date.today().isoformat()
    zpath = os.path.join(out, "Slampipe-windows-%s.zip" % day)
    with zipfile.ZipFile(zpath, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for name in sorted(os.listdir(game_dir)):
            z.write(os.path.join(game_dir, name), os.path.join("Slampipe", name))
    for name in sorted(os.listdir(game_dir)):
        print("  %-28s %6.1f MB" % (name, os.path.getsize(os.path.join(game_dir, name)) / 1e6))
    print("build: %s (%.1f MB)%s" % (zpath, os.path.getsize(zpath) / 1e6,
                                      ("; %d export errors" % len(errors)) if errors else ""))
    for l in errors[:10]:
        print("   ", l)


if __name__ == "__main__":
    main()

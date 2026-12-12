"""Builds the Windows game for people without Godot: one Slampipe.exe (the game packed inside) and the locale-fix dll,
zipped with a how-to-play note.

    python tools/build_win.py [--godot=PATH] [--out=DIR]      (or set GODOT to the Godot console exe)

Uses export_presets.cfg's "Windows" preset (tools, tests, docs and the raw sound takes stay out) and the Godot 4.7.1
Windows export templates (Godot's Editor > Manage Export Templates installs them). Writes
<out>/slampipe/ (the unzipped game) and <out>/Slampipe-windows-<YYYY-MM-DD>.zip, <out> defaulting to ../builds next
to the repo. The note comes from tools/build_readme.txt. It re-imports first, so scripts added since the last editor
run (a new class_name) are known to the build.

It also writes <out>/slampipe-build.json: the commit the build carries and the zip's size and SHA-256 (build_deck.py
adds the Steam Deck archive to the same file). Upload it to the release with the archives: the in-game updater
(scripts/updater.gd) reads it to tell whether the release is a different build from the one running.

The repo is public and the builds go out on GitHub Releases, so tools/privacy_check.py looks for the builder's own
details (their home folder, its name, the git email) in the tracked files before exporting, then in the exported
Slampipe.exe, the zip and slampipe-build.json. Anything found stops the build (and the archive is deleted, so it
can't be uploaded by mistake).
"""
import datetime
import hashlib
import json
import os
import shutil
import subprocess
import sys
import zipfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import privacy_check  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GODOT = os.environ.get("GODOT", os.path.expanduser(r"~\OneDrive\Documents\Godot\Godot_v4.7.1-stable_win64_console.exe"))
INFO = "slampipe-build.json"


def arg(name, default):
    for a in sys.argv[1:]:
        if a.startswith("--" + name + "="):
            return a.split("=", 1)[1]
    return default


def make_stamp():
    """"<commit>[+changes] <YYYY-MM-DD>": what res://build_stamp.txt says in a build of the checkout as it is."""
    commit = subprocess.run(["git", "-C", ROOT, "rev-parse", "HEAD"], capture_output=True, text=True).stdout.strip()
    dirty = subprocess.run(["git", "-C", ROOT, "status", "--porcelain", "--untracked-files=no"],
                           capture_output=True, text=True).stdout.strip()
    return "%s%s %s" % (commit or "unknown", "+changes" if dirty else "", datetime.date.today().isoformat())


def export(godot, preset, target, stamp=None):
    """Imports, then exports export_presets.cfg's `preset` to `target` with `stamp` (make_stamp() when not given)
    packed in as res://build_stamp.txt. Stops the build when the export fails; returns the error lines Godot printed
    otherwise. (tools/build_deck.py and tools/update_check.py use it too.)"""
    subprocess.run([godot, "--headless", "--path", ROOT, "--import", "--", "--build"], check=True)
    # The commit goes in with it, so a play log from this build says which version it was (PlayLog.git_head), online
    # play can tell builds apart, and the updater can tell this build from a release's.
    path = os.path.join(ROOT, "build_stamp.txt")
    with open(path, "w") as f:
        f.write((stamp or make_stamp()) + "\n")
    try:
        r = subprocess.run([godot, "--headless", "--path", ROOT, "--export-release", preset, target, "--", "--build"],
                           capture_output=True, text=True)
    finally:
        os.remove(path)
    errors = [l for l in (r.stdout + r.stderr).splitlines() if "ERROR" in l]
    if r.returncode != 0 or not os.path.exists(target):
        print("\n".join(errors) or r.stdout[-2000:] + r.stderr[-2000:])
        sys.exit("export failed")
    return errors


def privacy_stop(paths, what, remove=()):
    """Stops the build when any of `paths` (or a member of one, for an archive) holds the builder's own details
    (tools/privacy_check.py), deleting the files in `remove` first so they can't be uploaded by mistake."""
    bad = privacy_check.check_files(list(paths))
    if not bad:
        print("privacy: %s clean (%d files)" % (what, len(paths)))
        return
    for where, found in bad:
        print("  personal detail in %s: %s" % (os.path.relpath(where, ROOT) if where.startswith(ROOT) else where,
                                                ", ".join(found)))
    for p in remove:
        if os.path.exists(p):
            os.remove(p)
    sys.exit("build stopped: %s %s the builder's own details (above: a home folder, user name or email). Take them "
             "out and build again.%s" % (what, "holds" if len(paths) == 1 else "hold",
                                         " Deleted: %s." % ", ".join(os.path.basename(p) for p in remove)
                                         if remove else ""))


def pack(game_dir, zpath):
    """The release zip: game_dir's files in a Slampipe folder."""
    with zipfile.ZipFile(zpath, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for name in sorted(os.listdir(game_dir)):
            z.write(os.path.join(game_dir, name), os.path.join("Slampipe", name))


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


def write_info(out, stamp, system, archive):
    """Adds `archive` (system "windows" or "linux") to <out>/slampipe-build.json, which says which build the release's
    archives are: {commit, date, files: {system: {name, size, sha256}}}. A file from another commit starts over."""
    commit, date = stamp.split(" ", 1)
    path = os.path.join(out, INFO)
    info = {}
    if os.path.exists(path):
        with open(path) as f:
            try:
                info = json.load(f)
            except ValueError:
                info = {}
        if info.get("commit") != commit:
            info = {}
    info.update({"commit": commit, "date": date})
    info.setdefault("files", {})[system] = {"name": os.path.basename(archive), "size": os.path.getsize(archive),
                                           "sha256": sha256(archive)}
    with open(path, "w", newline="\n") as f:
        json.dump(info, f, indent=2, sort_keys=True)
        f.write("\n")
    return path


def main():
    godot = arg("godot", GODOT)
    out = os.path.abspath(arg("out", os.path.join(ROOT, "..", "builds")))
    game_dir = os.path.join(out, "slampipe")
    shutil.rmtree(game_dir, ignore_errors=True)
    os.makedirs(game_dir)
    exe = os.path.join(game_dir, "Slampipe.exe")
    stamp = make_stamp()
    privacy_stop(privacy_check.tracked_files(), "the repo's tracked files")
    errors = export(godot, "Windows", exe, stamp)
    privacy_stop([exe], "the exported Slampipe.exe")
    shutil.copy(os.path.join(ROOT, "tools", "build_readme.txt"), os.path.join(game_dir, "README.txt"))
    day = datetime.date.today().isoformat()
    zpath = os.path.join(out, "Slampipe-windows-%s.zip" % day)
    pack(game_dir, zpath)
    info = write_info(out, stamp, "windows", zpath)
    privacy_stop([zpath, info], "the zip and %s" % INFO, remove=[zpath])
    for name in sorted(os.listdir(game_dir)):
        print("  %-28s %6.1f MB" % (name, os.path.getsize(os.path.join(game_dir, name)) / 1e6))
    print("build: %s (%.1f MB)%s" % (zpath, os.path.getsize(zpath) / 1e6,
                                      ("; %d export errors" % len(errors)) if errors else ""))
    print("       %s (upload it to the release with the archives: the in-game updater reads it)" % info)
    for l in errors[:10]:
        print("   ", l)


if __name__ == "__main__":
    main()

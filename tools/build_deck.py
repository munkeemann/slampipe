"""Builds the game for the Steam Deck (64-bit Linux, no Proton): one Slampipe.x86_64 (the game packed inside) and a
how-to-install note, packed as a .tar.gz, which keeps the file's "may run as a program" bit that a zip loses.

    python tools/build_deck.py [--godot=PATH] [--out=DIR]      (or set GODOT to the Godot console exe)

Uses export_presets.cfg's "Linux (Steam Deck)" preset (the same files go in as for Windows) and the Godot 4.7.1
Linux export templates (Godot's Editor > Manage Export Templates installs them with the Windows ones). Writes
<out>/slampipe-deck/ (the unpacked game) and <out>/Slampipe-steamdeck-<YYYY-MM-DD>.tar.gz, <out> defaulting to
../builds next to the repo. The note comes from tools/build_readme_deck.txt. Importing, the commit stamp and the
export itself are build_win.py's (export()), and so is <out>/slampipe-build.json, which this adds the archive to
(upload it to the release with the archives: the in-game updater reads it). So is the privacy check
(privacy_stop(), tools/privacy_check.py): the tracked files before exporting, then Slampipe.x86_64, the .tar.gz's
members and slampipe-build.json; anything of the builder's own (home folder, user name, email) stops the build.
"""
import datetime
import os
import shutil
import sys
import tarfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import privacy_check  # noqa: E402
from build_win import GODOT, INFO, ROOT, arg, export, make_stamp, privacy_stop, write_info  # noqa: E402

PRESET = "Linux (Steam Deck)"
BINARY = "Slampipe.x86_64"


def for_linux(info):
    """Owned by nobody in particular, the game runnable, everything else plain files."""
    info.uid = info.gid = 0
    info.uname = info.gname = ""
    info.mode = 0o755 if info.isdir() or info.name.endswith(".x86_64") else 0o644
    return info


def pack(game_dir, tpath):
    """The release archive: game_dir's files in a Slampipe folder, the game runnable."""
    with tarfile.open(tpath, "w:gz", compresslevel=9) as t:
        t.add(game_dir, "Slampipe", recursive=False, filter=for_linux)
        for name in sorted(os.listdir(game_dir)):
            t.add(os.path.join(game_dir, name), "Slampipe/" + name, filter=for_linux)


def main():
    godot = arg("godot", GODOT)
    out = os.path.abspath(arg("out", os.path.join(ROOT, "..", "builds")))
    game_dir = os.path.join(out, "slampipe-deck")
    shutil.rmtree(game_dir, ignore_errors=True)
    os.makedirs(game_dir)
    binary = os.path.join(game_dir, BINARY)
    stamp = make_stamp()
    privacy_stop(privacy_check.tracked_files(), "the repo's tracked files")
    errors = export(godot, PRESET, binary, stamp)
    privacy_stop([binary], "the exported %s" % BINARY)
    with open(os.path.join(ROOT, "tools", "build_readme_deck.txt"), "rb") as f:
        note = f.read().replace(b"\r\n", b"\n")   # Linux line ends
    with open(os.path.join(game_dir, "README.txt"), "wb") as f:
        f.write(note)
    day = datetime.date.today().isoformat()
    tpath = os.path.join(out, "Slampipe-steamdeck-%s.tar.gz" % day)
    pack(game_dir, tpath)
    info = write_info(out, stamp, "linux", tpath)
    privacy_stop([tpath, info], "the .tar.gz and %s" % INFO, remove=[tpath])
    with tarfile.open(tpath, "r:gz") as t:
        for i in t.getmembers():
            if i.isfile():
                print("  %-28s %6.1f MB  %s" % (i.name, i.size / 1e6, oct(i.mode)))
    print("build: %s (%.1f MB)%s" % (tpath, os.path.getsize(tpath) / 1e6,
                                      ("; %d export errors" % len(errors)) if errors else ""))
    print("       %s (upload it to the release with the archives: the in-game updater reads it)" % info)
    for l in errors[:10]:
        print("   ", l)


if __name__ == "__main__":
    main()

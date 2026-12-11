"""Builds the game for the Steam Deck (64-bit Linux, no Proton): one Slampipe.x86_64 (the game packed inside) and a
how-to-install note, packed as a .tar.gz, which keeps the file's "may run as a program" bit that a zip loses.

    python tools/build_deck.py [--godot=PATH] [--out=DIR]      (or set GODOT to the Godot console exe)

Uses export_presets.cfg's "Linux (Steam Deck)" preset (the same files go in as for Windows) and the Godot 4.7.1
Linux export templates (Godot's Editor > Manage Export Templates installs them with the Windows ones). Writes
<out>/slampipe-deck/ (the unpacked game) and <out>/Slampipe-steamdeck-<YYYY-MM-DD>.tar.gz, <out> defaulting to
../builds next to the repo. The note comes from tools/build_readme_deck.txt. Importing, the commit stamp and the
export itself are build_win.py's (export()).
"""
import datetime
import os
import shutil
import sys
import tarfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build_win import GODOT, ROOT, arg, export  # noqa: E402

PRESET = "Linux (Steam Deck)"
BINARY = "Slampipe.x86_64"


def for_linux(info):
    """Owned by nobody in particular, the game runnable, everything else plain files."""
    info.uid = info.gid = 0
    info.uname = info.gname = ""
    info.mode = 0o755 if info.isdir() or info.name.endswith(".x86_64") else 0o644
    return info


def main():
    godot = arg("godot", GODOT)
    out = os.path.abspath(arg("out", os.path.join(ROOT, "..", "builds")))
    game_dir = os.path.join(out, "slampipe-deck")
    shutil.rmtree(game_dir, ignore_errors=True)
    os.makedirs(game_dir)
    binary = os.path.join(game_dir, BINARY)
    errors = export(godot, PRESET, binary)
    with open(os.path.join(ROOT, "tools", "build_readme_deck.txt"), "rb") as f:
        note = f.read().replace(b"\r\n", b"\n")   # Linux line ends
    with open(os.path.join(game_dir, "README.txt"), "wb") as f:
        f.write(note)
    day = datetime.date.today().isoformat()
    tpath = os.path.join(out, "Slampipe-steamdeck-%s.tar.gz" % day)
    with tarfile.open(tpath, "w:gz", compresslevel=9) as t:
        t.add(game_dir, "Slampipe", recursive=False, filter=for_linux)
        for name in sorted(os.listdir(game_dir)):
            t.add(os.path.join(game_dir, name), "Slampipe/" + name, filter=for_linux)
    with tarfile.open(tpath, "r:gz") as t:
        for i in t.getmembers():
            if i.isfile():
                print("  %-28s %6.1f MB  %s" % (i.name, i.size / 1e6, oct(i.mode)))
    print("build: %s (%.1f MB)%s" % (tpath, os.path.getsize(tpath) / 1e6,
                                      ("; %d export errors" % len(errors)) if errors else ""))
    for l in errors[:10]:
        print("   ", l)


if __name__ == "__main__":
    main()

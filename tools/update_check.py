"""End-to-end check of the in-game updater (scripts/updater.gd, scripts/update_install.gd) on real Windows builds, with
a fake GitHub on this PC instead of the real one.

    python tools/update_check.py [--godot=PATH] [--scratch=DIR] [--port=8765] [--reuse]
    python tools/update_check.py --fixtures     (rewrites the small archives run_tests.gd unpacks: tests/update_fixture*)

1. Exports two real Windows builds of the checkout (build_win.export, the release preset): OLD stamped with this
   commit, NEW with a made-up later commit and its own README line, and packs NEW as a release would be
   (build_win.pack and write_info: Slampipe-windows-<date>-e2e.zip and slampipe-build.json). --reuse keeps the two
   builds from the last run.
2. Serves fake "latest release" JSONs and the archives from a local server (127.0.0.1 only), some with a fault: a
   download cut short, one whose size or checksum doesn't match, a zip that isn't one, a zip without Slampipe.exe,
   a missing file.
3. Runs OLD headless (always with arguments after --, never a window) against them:
   - --update-check sees the update ("verdict newer");
   - every failure (no network, each fault, a folder Slampipe may not write in) ends in plain words with exit 1, the
     folder is exactly as it was (every file's SHA-256), and OLD still runs;
   - --update-now installs: OLD starts NEW by itself (headless) and NEW deletes Slampipe.exe.old and
     steady_locale.dll.old as it starts; Slampipe.exe then carries NEW's stamp and sees itself as up to date,
     README.txt is NEW's, the dll is there;
   - the same through Windows' curl.exe (--update-curl), and a cut-short download that way;
   - the settings file and a play log (APPDATA points into the scratch folder for every run) are untouched.
4. The Steam Deck's install, as far as Windows goes: OLD installs a real build_deck.pack .tar.gz onto a fake Slampipe
   folder (--update-platform=linux --update-target=...): the program and README.txt replaced in place under the same
   names, nothing left over, a file of the player's untouched; a damaged archive leaves the folder as it was. What
   needs a Deck: the "may run" bit (FileAccess.set_unix_permissions), rename() over the running program, and
   starting the new build again from Steam.
Prints PASS / FAIL lines and ALL PASS (exit 0), or FAILED: N (exit 1).
"""
import datetime
import hashlib
import http.server
import json
import os
import shutil
import subprocess
import sys
import tempfile
import threading
import time
import zipfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build_win import GODOT, ROOT, arg, export, make_stamp, pack, sha256, write_info  # noqa: E402
import build_deck  # noqa: E402
import privacy_check  # noqa: E402

DAY = datetime.date.today().isoformat()
NEW_COMMIT = "0e2e" * 10
NEW_STAMP = "%s %s" % (NEW_COMMIT, DAY)
fails = 0


def check(what, ok, detail=""):
    global fails
    if ok:
        print("PASS  " + what)
    else:
        fails += 1
        print("FAIL  " + what + ("  --  " + detail if detail else ""))


# --- the small archives run_tests.gd unpacks ---

def fixtures():
    """tests/update_fixture.zip (a Windows release's shape), update_fixture.tar.gz (a Steam Deck release's, with a
    file under a long name in a subfolder: a pax header) and update_fixture_evil.tar.gz (a file climbing out with
    ".."), made by the build scripts' own packers."""
    tests = os.path.join(ROOT, "tests")
    work = tempfile.mkdtemp(prefix="slampipe-fixtures-")
    win = os.path.join(work, "win")
    os.makedirs(win)
    for name, data in [("Slampipe.exe", b"MZ fixture exe\n"), ("steady_locale.dll", b"MZ fixture dll\n"),
                       ("README.txt", b"fixture readme (windows)\n")]:
        with open(os.path.join(win, name), "wb") as f:
            f.write(data)
    pack(win, os.path.join(tests, "update_fixture.zip"))
    deck = os.path.join(work, "deck")
    long = "a_file_with_a_name_long_enough_to_need_a_pax_header_" + "x" * 80 + ".txt"
    os.makedirs(os.path.join(deck, "extras"))
    for name, data in [("Slampipe.x86_64", b"\x7fELF fixture binary\n"), ("README.txt", b"fixture readme (deck)\n"),
                       ("extras/" + long, b"long name\n")]:
        with open(os.path.join(deck, name), "wb") as f:
            f.write(data)
    import tarfile
    build_deck.pack(deck, os.path.join(tests, "update_fixture.tar.gz"))
    evil = os.path.join(tests, "update_fixture_evil.tar.gz")
    with tarfile.open(evil, "w:gz") as t:
        t.add(os.path.join(deck, "README.txt"), "Slampipe/../../evil.txt", filter=build_deck.for_linux)
    shutil.rmtree(work)
    for p in ["update_fixture.zip", "update_fixture.tar.gz", "update_fixture_evil.tar.gz"]:
        print("wrote tests/%s (%d bytes)" % (p, os.path.getsize(os.path.join(tests, p))))


# --- the fake GitHub ---

class Site:
    def __init__(self):
        self.routes = {}   # path -> (bytes, {"cut": n bytes then hang up})
        self.hits = []

    def add(self, path, data, cut=None):
        self.routes[path] = (data, cut)


def serve(site, port):
    class Handler(http.server.BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"   # keep-alive, as GitHub's file servers do

        def log_message(self, *a):
            pass

        def do_GET(self):
            site.hits.append((self.path, self.headers.get("User-Agent", ""), dict(self.headers)))
            if self.path not in site.routes:
                self.send_response(404)
                self.send_header("Content-Length", "0")
                self.end_headers()
                return
            data, cut = site.routes[self.path]
            self.send_response(200)
            self.send_header("Content-Type", "application/octet-stream")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            try:
                if cut is not None:
                    self.wfile.write(data[:cut])
                    self.wfile.flush()
                    self.connection.shutdown(2)   # hang up half way
                    self.close_connection = True
                    return
                for i in range(0, len(data), 1 << 20):
                    self.wfile.write(data[i:i + (1 << 20)])
            except OSError:
                pass

    httpd = http.server.ThreadingHTTPServer(("127.0.0.1", port), Handler)
    threading.Thread(target=httpd.serve_forever, daemon=True).start()
    return httpd


def release_json(base, tag, assets, info_url=None):
    """A "latest release" as GitHub's API gives it: assets [(name, size, url, sha256 or None)]."""
    items = [{"name": n, "size": s, "browser_download_url": u, "digest": ("sha256:" + d) if d else None,
              "content_type": "application/octet-stream", "state": "uploaded"} for n, s, u, d in assets]
    if info_url:
        items.append({"name": "slampipe-build.json", "size": 300, "browser_download_url": info_url, "digest": None})
    return json.dumps({"tag_name": tag, "name": "Slampipe build, %s (e2e)" % DAY, "target_commitish": "master",
                       "html_url": base + "/release", "published_at": DAY + "T12:00:00Z",
                       "body": "**New since the last build**\n- The updater, end to end.\n", "assets": items}).encode()


# --- running the game ---

def run(exe, args, env, timeout=180):
    """The game headless with user args; returns (exit code, output)."""
    r = subprocess.run([exe, "--headless", "--"] + args, capture_output=True, text=True, env=env, timeout=timeout,
                       encoding="utf-8", errors="replace")
    return r.returncode, r.stdout + r.stderr


def lines(out, prefix="update:"):
    return [l for l in out.splitlines() if l.startswith(prefix)]


def snapshot(folder):
    """Every file under folder (relative name -> SHA-256)."""
    snap = {}
    for base, dirs, files in os.walk(folder):
        for f in files:
            p = os.path.join(base, f)
            snap[os.path.relpath(p, folder).replace("\\", "/")] = sha256(p)
    return snap


def fresh_game(scratch, name):
    """A copy of OLD in its own folder (runs/<name>/Slampipe/Slampipe.exe)."""
    d = os.path.join(scratch, "runs", name, "Slampipe")
    shutil.rmtree(os.path.dirname(d), ignore_errors=True)
    shutil.copytree(os.path.join(scratch, "builds", "old"), d)
    return os.path.join(d, "Slampipe.exe")


def wait_gone(paths, secs=40.0):
    end = time.time() + secs
    while time.time() < end:
        if not any(os.path.exists(p) for p in paths):
            return True
        time.sleep(0.25)
    return False


def main():
    if "--fixtures" in sys.argv:
        fixtures()
        return
    godot = arg("godot", GODOT)
    scratch = os.path.abspath(arg("scratch", os.path.join(tempfile.gettempdir(), "slampipe-update-check")))
    port = int(arg("port", "8765"))
    base = "http://127.0.0.1:%d" % port
    builds = os.path.join(scratch, "builds")
    old_dir = os.path.join(builds, "old")
    new_dir = os.path.join(builds, "new")
    old_stamp_path = os.path.join(builds, "old_stamp.txt")

    # 1. the builds
    t0 = time.time()
    if "--reuse" in sys.argv and os.path.exists(os.path.join(old_dir, "Slampipe.exe")) \
            and os.path.exists(os.path.join(new_dir, "Slampipe.exe")):
        with open(old_stamp_path) as f:
            old_stamp = f.read().strip()
        print("builds: reusing %s" % builds)
    else:
        shutil.rmtree(builds, ignore_errors=True)
        os.makedirs(old_dir)
        os.makedirs(new_dir)
        old_stamp = make_stamp()
        export(godot, "Windows", os.path.join(old_dir, "Slampipe.exe"), old_stamp)
        export(godot, "Windows", os.path.join(new_dir, "Slampipe.exe"), NEW_STAMP)
        with open(old_stamp_path, "w") as f:
            f.write(old_stamp)
        for d, extra in [(old_dir, ""), (new_dir, "\n(e2e: this is the NEW build's README)\n")]:
            with open(os.path.join(ROOT, "tools", "build_readme.txt"), "rb") as src, \
                    open(os.path.join(d, "README.txt"), "wb") as dst:
                dst.write(src.read() + extra.encode())
        print("builds: exported OLD and NEW in %.0f s" % (time.time() - t0))
    old_commit = old_stamp.split(" ")[0]
    check("builds: OLD (%s) and NEW (%s) each have Slampipe.exe, steady_locale.dll and README.txt" % (
        old_commit[:7], NEW_COMMIT[:7]), all(os.path.exists(os.path.join(d, n)) for d in [old_dir, new_dir]
                                             for n in ["Slampipe.exe", "steady_locale.dll", "README.txt"]))

    # the release: NEW zipped as build_win.py zips it, and its slampipe-build.json
    rel_dir = os.path.join(scratch, "release")
    shutil.rmtree(rel_dir, ignore_errors=True)
    os.makedirs(rel_dir)
    zname = "Slampipe-windows-%s-e2e.zip" % DAY
    zpath = os.path.join(rel_dir, zname)
    pack(new_dir, zpath)
    # the Deck's: a fake game (no Linux export needed: the install only moves files) packed as build_deck.py does
    deck_game = os.path.join(scratch, "deck_new")
    shutil.rmtree(deck_game, ignore_errors=True)
    os.makedirs(deck_game)
    deck_bin = b"\x7fELF" + b"NEW deck build " + os.urandom(200000)
    with open(os.path.join(deck_game, "Slampipe.x86_64"), "wb") as f:
        f.write(deck_bin)
    with open(os.path.join(deck_game, "README.txt"), "wb") as f:
        f.write(b"NEW deck readme\n")
    tname = "Slampipe-steamdeck-%s-e2e.tar.gz" % DAY
    tpath = os.path.join(rel_dir, tname)
    build_deck.pack(deck_game, tpath)
    info = write_info(rel_dir, NEW_STAMP, "windows", zpath)
    write_info(rel_dir, NEW_STAMP, "linux", tpath)
    bad = privacy_check.check_files([os.path.join(old_dir, "Slampipe.exe"), os.path.join(new_dir, "Slampipe.exe"),
                                     zpath, info])
    check("builds: the exported Slampipe.exe (both), the release zip and %s hold none of the builder's own details "
          "(tools/privacy_check.py, as the build scripts check)" % os.path.basename(info), not bad,
          "; ".join("%s: %s" % (os.path.basename(w), ", ".join(h)) for w, h in bad))
    zdata = open(zpath, "rb").read()
    tdata = open(tpath, "rb").read()
    zsha = hashlib.sha256(zdata).hexdigest()
    tsha = hashlib.sha256(tdata).hexdigest()
    junk = os.urandom(300000)
    nobin = __import__("io").BytesIO()
    with zipfile.ZipFile(nobin, "w") as z:
        z.writestr("Slampipe/README.txt", "a zip without the game in it\n")
    nobin = nobin.getvalue()

    site = Site()
    site.add("/files/" + zname, zdata)
    site.add("/files/" + tname, tdata)
    site.add("/files/slampipe-build.json", open(info, "rb").read())
    site.add("/files/commit-only.json", json.dumps({"commit": NEW_COMMIT, "date": DAY}).encode())
    site.add("/files/cut.zip", zdata, cut=len(zdata) // 3)
    site.add("/files/junk.zip", junk)
    site.add("/files/nobin.zip", nobin)
    site.add("/files/junk.tar.gz", junk)
    info_url = base + "/files/slampipe-build.json"
    bare = base + "/files/commit-only.json"
    good = [(zname, len(zdata), base + "/files/" + zname, zsha), (tname, len(tdata), base + "/files/" + tname, tsha)]
    site.add("/good.json", release_json(base, "e2e-good", good, info_url))
    site.add("/nodigest.json", release_json(base, "e2e-nodigest", [(n, s, u, None) for n, s, u, d in good], info_url))
    site.add("/cut.json", release_json(base, "e2e-cut", [(zname, len(zdata), base + "/files/cut.zip", None)], bare))
    site.add("/size.json", release_json(base, "e2e-size", [(zname, len(zdata) + 7, base + "/files/" + zname, None)],
                                        bare))
    site.add("/sha.json", release_json(base, "e2e-sha", [(zname, len(zdata), base + "/files/" + zname, "ab" * 32)],
                                       bare))
    site.add("/junk.json", release_json(base, "e2e-junk", [(zname, len(junk), base + "/files/junk.zip",
                                                            hashlib.sha256(junk).hexdigest())], bare))
    site.add("/nobin.json", release_json(base, "e2e-nobin", [(zname, len(nobin), base + "/files/nobin.zip", None)],
                                         bare))
    site.add("/gone.json", release_json(base, "e2e-gone", [(zname, len(zdata), base + "/files/missing.zip", None)],
                                        bare))
    site.add("/deckjunk.json", release_json(base, "e2e-deckjunk", [(tname, len(junk), base + "/files/junk.tar.gz",
                                                                    None)], bare))
    httpd = serve(site, port)

    # every run's user folder (settings, play logs) is in the scratch folder: a settings file and a play log in it
    appdata = os.path.join(scratch, "appdata")
    shutil.rmtree(appdata, ignore_errors=True)
    user = os.path.join(appdata, "Godot", "app_userdata", "Slampipe")
    os.makedirs(os.path.join(user, "sessions", "2026-12-12_10-00-00"))
    with open(os.path.join(user, "settings.cfg"), "w") as f:
        f.write("[screen]\n\nfov=101.0\ndisplay=\"windowed\"\n\n[sound]\n\nmusic_vol=0.3\n")
    with open(os.path.join(user, "sessions", "2026-12-12_10-00-00", "log.jsonl"), "w") as f:
        f.write('{"log": "session", "t": 0.0}\n')
    keep = {p: sha256(os.path.join(user, p)) for p in ["settings.cfg", "sessions/2026-12-12_10-00-00/log.jsonl"]}
    env = dict(os.environ, APPDATA=appdata)

    try:
        # 3. Windows
        exe = fresh_game(scratch, "check")
        code, out = run(exe, ["--update-check", "--update-url=" + base + "/good.json"], env)
        ls = lines(out)
        print("\n".join("      " + l for l in ls))
        check("check: OLD says it's %s and the release (NEW %s, %s) is newer (exit %d)" % (old_commit[:7],
              NEW_COMMIT[:7], zname, code), code == 0 and any(old_commit[:7] in l for l in ls[:1])
              and any("verdict newer, state available" in l for l in ls) and any(NEW_COMMIT in l for l in ls), out[-800:])
        agents = {h[1] for h in site.hits}
        heads = set()
        for h in site.hits:
            heads |= set(k.lower() for k in h[2])
        check("check: every request says User-Agent Slampipe-updater and nothing else about the player (%s; headers %s)"
              % (", ".join(sorted(agents)), ", ".join(sorted(heads))), agents == {"Slampipe-updater"}
              and heads <= {"host", "user-agent", "accept", "accept-encoding", "connection", "content-length"})

        code, out = run(exe, ["--update-check", "--update-url=http://127.0.0.1:1/latest.json"], env)
        check("check offline: exit 1 and plain words (%s)" % (lines(out)[-1:] or ["-"])[0], code == 1
              and any("Couldn't connect" in l or "didn't answer in time" in l for l in lines(out)), out[-600:])

        failures = [
            ("no network", "http://127.0.0.1:1/latest.json", "", []),
            ("download cut short", base + "/cut.json", "", []),
            ("size doesn't match", base + "/size.json", "wrong size", []),
            ("checksum doesn't match", base + "/sha.json", "checksum doesn't match", []),
            ("not a zip", base + "/junk.json", "isn't a zip", []),
            ("no Slampipe.exe in it", base + "/nobin.json", "doesn't have Slampipe.exe", []),
            ("file missing (404)", base + "/gone.json", "answered 404", []),
            ("download cut short, through curl.exe", base + "/cut.json", "", ["--update-curl"]),
        ]
        for name, url, words, extra in failures:
            exe = fresh_game(scratch, "fail")
            folder = os.path.dirname(exe)
            before = snapshot(folder)
            code, out = run(exe, ["--update-now", "--update-url=" + url] + extra, env)
            said = (lines(out)[-1:] or ["-"])[0]
            after = snapshot(folder)
            code2, out2 = run(exe, ["--update-check", "--update-url=" + base + "/good.json"], env)
            still = code2 == 0 and any(old_commit[:7] in l for l in lines(out2)[:1])
            check("fails cleanly, %s: exit %d, '%s'; the folder as it was (%d files), OLD still runs" % (
                name, code, said.replace("update: ", ""), len(after)),
                code == 1 and (words in out if words else any(w in out for w in ["cut short", "dropped", "wrong size",
                                                                                   "Couldn't connect", "in time"]))
                and before == after and still,
                "changed: %s / %s" % (sorted(set(before.items()) ^ set(after.items()))[:4], out[-700:]))

        # a folder Slampipe may not write in (as in Program Files): Windows' own permissions say no
        exe = fresh_game(scratch, "readonly")
        folder = os.path.dirname(exe)
        before = snapshot(folder)
        who = os.environ.get("USERNAME", "")
        subprocess.run(["icacls", folder, "/deny", who + ":(WD,AD)"], capture_output=True)
        try:
            code, out = run(exe, ["--update-now", "--update-url=" + base + "/good.json"], env)
        finally:
            subprocess.run(["icacls", folder, "/remove:d", who], capture_output=True)
        check("fails cleanly, a folder it may not write in: exit %d, '%s'; the folder as it was" % (
            code, (lines(out)[-1:] or ["-"])[0].replace("update: ", "")),
            code == 1 and "isn't allowed to write in its folder" in out and snapshot(folder) == before, out[-600:])

        # the real thing, with GitHub's checksum and then with only slampipe-build.json's
        for name, url, extra in [("HTTPRequest", base + "/good.json", []),
                                 ("curl.exe", base + "/good.json", ["--update-curl"]),
                                 ("no GitHub checksum (the build file's)", base + "/nodigest.json", [])]:
            exe = fresh_game(scratch, "install")
            folder = os.path.dirname(exe)
            t1 = time.time()
            code, out = run(exe, ["--update-now", "--update-url=" + url] + extra, env)
            ls = lines(out)
            print("\n".join("      " + l for l in ls))
            olds = [exe + ".old", os.path.join(folder, "steady_locale.dll.old"), os.path.join(folder, ".slampipe-update")]
            gone = wait_gone(olds)
            time.sleep(1.0)
            code2, out2 = run(exe, ["--update-check", "--update-url=" + base + "/good.json"], env)
            ls2 = lines(out2)
            readme = open(os.path.join(folder, "README.txt"), "rb").read()
            files = sorted(os.listdir(folder))
            check("installs (%s): exit %d in %.0f s; NEW started by itself and deleted the .old files (%s); "
                  "the folder: %s" % (name, code, time.time() - t1, gone, ", ".join(files)),
                  code == 0 and any("installed" in l for l in ls) and gone
                  and files == ["README.txt", "Slampipe.exe", "steady_locale.dll"], out[-800:])
            check("installs (%s): Slampipe.exe is now NEW (%s), up to date against the release, README.txt NEW's" % (
                name, (ls2[:1] or ["-"])[0].replace("update: ", "")),
                code2 == 0 and any(NEW_COMMIT[:7] in l for l in ls2[:1]) and any("verdict same, state none" in l
                                                                                for l in ls2)
                and b"NEW build's README" in readme and sha256(exe) == sha256(os.path.join(new_dir, "Slampipe.exe")),
                out2[-600:])
        check("--update-now with nothing to install (NEW against its own release): exit 2",
              run(exe, ["--update-now", "--update-url=" + base + "/good.json"], env)[0] == 2)

        # 4. the Steam Deck's install, on Windows, onto a fake Slampipe folder
        for name, url, ok in [("installs", base + "/good.json", True), ("damaged archive", base + "/deckjunk.json",
                                                                         False)]:
            exe = fresh_game(scratch, "deckrunner")
            deck = os.path.join(scratch, "runs", "deck", "Slampipe")
            shutil.rmtree(os.path.dirname(deck), ignore_errors=True)
            os.makedirs(deck)
            with open(os.path.join(deck, "Slampipe.x86_64"), "wb") as f:
                f.write(b"\x7fELF OLD deck build")
            with open(os.path.join(deck, "README.txt"), "wb") as f:
                f.write(b"OLD deck readme\n")
            with open(os.path.join(deck, "my notes.txt"), "wb") as f:
                f.write(b"the player's own file\n")
            before = snapshot(deck)
            target = os.path.join(deck, "Slampipe.x86_64")
            code, out = run(exe, ["--update-now", "--update-url=" + url, "--update-platform=linux",
                                  "--update-target=" + target], env)
            ls = lines(out)
            after = snapshot(deck)
            if ok:
                print("\n".join("      " + l for l in ls))
                check("steam deck (on Windows) installs the .tar.gz in place: exit %d; Slampipe.x86_64 and README.txt "
                      "NEW's, the same names, nothing else in the folder changed: %s" % (code, ", ".join(sorted(after))),
                      code == 0 and open(target, "rb").read() == deck_bin
                      and open(os.path.join(deck, "README.txt"), "rb").read() == b"NEW deck readme\n"
                      and sorted(after) == ["README.txt", "Slampipe.x86_64", "my notes.txt"]
                      and after["my notes.txt"] == before["my notes.txt"]
                      and any("installed" in l for l in ls) and os.path.exists(exe) and not os.path.exists(exe + ".old"),
                      out[-800:])
            else:
                check("steam deck (on Windows) fails cleanly, %s: exit %d, '%s'; the folder as it was" % (
                    name, code, (ls[-1:] or ["-"])[0].replace("update: ", "")), code == 1 and before == after
                    and "isn't a .tar.gz" in out, out[-600:])

        check("the settings file and the play log in the user folder are untouched", all(
            sha256(os.path.join(user, p)) == h for p, h in keep.items()))
        agents = {h[1] for h in site.hits}
        heads = set()
        for h in site.hits:
            heads |= set(k.lower() for k in h[2])
        check("all %d requests of the run (Godot's and curl.exe's) said User-Agent %s and nothing else about the player "
              "(headers %s)" % (len(site.hits), ", ".join(sorted(agents)), ", ".join(sorted(heads))),
              agents == {"Slampipe-updater"}
              and heads <= {"host", "user-agent", "accept", "accept-encoding", "connection", "content-length"})
    finally:
        httpd.shutdown()
    print("ALL PASS" if fails == 0 else "FAILED: %d check(s)" % fails)
    sys.exit(1 if fails else 0)


if __name__ == "__main__":
    main()

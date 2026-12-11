"""Makes Slampipe's background music with the ElevenLabs music API.

    python tools/make_music.py [--seconds=120] [--track=arena|all] [--force] [--credits]

Writes assets/audio/music/src/<track>.mp3 (Godot ignores that folder); tools/loop_music.py then cuts it into the
seamless loop the game plays (assets/audio/music/<track>.ogg). About 824 credits for 2 minutes.

Reads the key from ELEVENLABS_API_KEY (environment, or the Windows user environment) and never prints it.
Adapted from spoken-realms/tools/make_music.py.
"""
import json, os, sys, urllib.error, urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "audio", "music", "src")
API = "https://api.elevenlabs.io/v1"

COMMON = (" Instrumental only, no vocals, no rapping, no spoken words, no vocal chops. Starts immediately on the full "
          "beat with no intro, has no ending and no fade out, so it can loop. Strict steady tempo and even intensity "
          "the whole way through; it sits under the sound effects of a fast video game.")

TRACKS = {
    # menus and matches
    "arena": "Futuristic hip-hop instrumental for a robot ball-sports arena video game: hard-hitting boom-bap kick and "
             "snare with crisp trap hi-hat rolls, a deep rumbling 808 sub bass, punchy analog synth stabs on the "
             "off-beats, a dark glassy synth arpeggio and clanking metallic robot percussion accents. A confident, "
             "rhythmic, head-nodding groove with swagger and neon cyberpunk arena energy. Minor key, 92 BPM, 4/4."
             + COMMON,
}


def api_key() -> str:
    for n in ("ELEVENLABS_API_KEY", "ELEVENLABS"):
        k = os.environ.get(n)
        if k:
            return k.strip()
        try:
            import winreg
            with winreg.OpenKey(winreg.HKEY_CURRENT_USER, "Environment") as h:
                k, _ = winreg.QueryValueEx(h, n)
                if k:
                    return str(k).strip()
        except (OSError, ImportError):
            pass
    sys.exit("No ELEVENLABS_API_KEY found in the environment or Windows user environment.")


def credits() -> tuple:
    """(used, limit) on the account right now."""
    req = urllib.request.Request(API + "/user/subscription", headers={"xi-api-key": api_key()})
    with urllib.request.urlopen(req, timeout=60) as r:
        d = json.loads(r.read())
    return int(d.get("character_count", 0)), int(d.get("character_limit", 0))


def compose(prompt: str, seconds: int, model: str) -> tuple:
    body = json.dumps({"prompt": prompt, "music_length_ms": seconds * 1000, "model_id": model,
                       "force_instrumental": True}).encode()
    req = urllib.request.Request(API + "/music?output_format=mp3_44100_128", data=body,
                                 method="POST", headers={"xi-api-key": api_key(), "Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=600) as r:
        return r.read(), r.headers.get("character-cost", "?")


def main() -> None:
    seconds = 120
    which = "all"
    force = False
    for a in sys.argv[1:]:
        if a.startswith("--seconds="):
            seconds = int(a.split("=", 1)[1])
        elif a.startswith("--track="):
            which = a.split("=", 1)[1]
        elif a == "--force":
            force = True
        elif a == "--credits":
            used, limit = credits()
            print("CREDITS used %d of %d (%d left)" % (used, limit, limit - used))
            return
    names = list(TRACKS) if which == "all" else [which]
    os.makedirs(OUT, exist_ok=True)
    for track in names:
        if track not in TRACKS:
            sys.exit("unknown track %r; one of %s" % (track, ", ".join(TRACKS)))
        out = os.path.join(OUT, "%s.mp3" % track)
        if os.path.exists(out) and not force:
            print("MUSIC %s exists, skipped (use --force to pay for a new one)" % track)
            continue
        before = credits()
        print("CREDITS before: used %d of %d (%d left)" % (before[0], before[1], before[1] - before[0]))
        for model in ("music_v2_5", "music_v1"):
            try:
                data, cost = compose(TRACKS[track], seconds, model)
                break
            except urllib.error.HTTPError as e:
                print("MUSIC %s: %s failed (%d): %s" % (track, model, e.code, e.read()[:300].decode("utf-8", "replace")))
                if e.code in (401, 402, 403):
                    sys.exit("MUSIC refused: not spending further")
        else:
            print("MUSIC %s: no model worked" % track)
            continue
        with open(out, "wb") as f:
            f.write(data)
        after = credits()
        print("MUSIC %s  %s  %.1f MB  cost header %s, account %d credits (%d left)" % (
            track, model, len(data) / 1e6, cost, after[0] - before[0], after[1] - after[0]))


if __name__ == "__main__":
    main()

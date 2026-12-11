"""Makes Slampipe's sound effects with the ElevenLabs sound-effects API.

    python tools/make_sfx.py [--only=name,name] [--force] [--list] [--credits] [--prep]

For each sound in SOUNDS: asks for one take (raw 16-bit PCM, kept in assets/audio/sfx/src/<name>.pcm, which Godot
ignores), then preps it into the file the game plays, assets/audio/sfx/<name>.wav: mixed to mono (the API's PCM is
interleaved stereo), the silence before the sound trimmed, cut to its "max" length with a short fade, and levelled
to the sound's loudness ("lk", RMS dBFS over its loud part) with the peak kept under -1 dBFS. A "loop" sound gets
its ends cross-faded so it can play round and round. --prep re-preps every take without paying for anything.

The names are the ones scripts/audio.gd plays (Audio.SOUNDS); tools/sfx_check.py reads the finished files' numbers.
Reads the key from ELEVENLABS_API_KEY (environment, or the Windows user environment) and never prints it. Prints
the account's credits before and after. Adapted from spoken-realms/tools/make_sfx.py and tower-realms' sfx_batch.py.
"""
import array, json, math, os, sys, time, urllib.error, urllib.request, wave
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DIR = os.path.join(ROOT, "assets", "audio", "sfx")
SRC = os.path.join(DIR, "src")
API = "https://api.elevenlabs.io/v1"
FORMATS = (("pcm_44100", 44100), ("pcm_22050", 22050))   # the first the account allows

FX = " Futuristic robot sports arena video game sound effect, clean and punchy, dry, no music, no voices."
UI = " Futuristic video game menu interface sound, clean and short, no music, no voices."
CROWD = " Futuristic robot sports arena, no music, no speech."

# name: {"s": seconds asked for, "max": longest the finished sound may be, "lk": loudness (RMS dBFS of its loud
# part), "inf": prompt influence, "loop": a seamless loop, "text": the prompt}
SOUNDS = {
    # ------------------------------------------------------------ the ball
    "ball_floor": {"s": 0.6, "max": 0.45, "lk": -14, "text": "A hard rubber sports ball bouncing once on a polished metal arena floor: one punchy, solid thump with a short bright ring." + FX},
    "ball_ramp": {"s": 0.6, "max": 0.5, "lk": -14, "text": "A hard rubber ball bouncing once on a hollow sloped steel ramp: one resonant metallic bonk." + FX},
    "ball_glass": {"s": 0.6, "max": 0.5, "lk": -15, "text": "A hard ball smacking into a thick reinforced glass arena wall: one heavy dull glassy thunk with a short rattle." + FX},
    "rim": {"s": 0.8, "max": 0.7, "lk": -13, "text": "A ball clanking off a thick steel hoop rim: one loud ringing metallic clang." + FX},
    "swish": {"s": 1.2, "max": 1.1, "lk": -14, "text": "A ball dropping cleanly into a glowing energy hole: a smooth whoosh sucked down into a deep electric thrum." + FX},
    "catch": {"s": 0.5, "max": 0.35, "lk": -14, "text": "Robot hands catching a hard ball: one firm leathery smack with a tiny metallic servo click." + FX},
    "pickup": {"s": 0.5, "max": 0.35, "lk": -17, "text": "A robot hand scooping a ball off the floor: a soft quick metal clamp grab." + FX},
    # ------------------------------------------------------------ moving
    "skrrt": {"s": 0.8, "max": 0.7, "lk": -15, "text": "A fast robot skidding to change direction on a shiny metal court: a sharp high squealing skrrrt of rubber feet with a gritty metal scrape." + FX},
    "dash": {"s": 0.6, "max": 0.5, "lk": -15, "text": "A very fast airy whoosh of something darting past, short and sharp." + FX},
    "boost": {"s": 1.8, "max": 1.7, "lk": -14, "text": "A robot's rocket booster igniting: a punchy ignition pop into a roaring jet thrust that fades out." + FX},
    "jet": {"s": 0.9, "max": 0.8, "lk": -15, "text": "A short burst of a small jet thruster firing in mid-air: a hissing roaring blast." + FX},
    "truck": {"s": 1.0, "max": 0.9, "lk": -13, "text": "A huge heavy robot charging forward head down: thundering heavy metal stomps over a low engine rumble." + FX},
    "spin": {"s": 0.6, "max": 0.55, "lk": -16, "text": "A small robot spinning around fast: a quick whirling mechanical whirr whoosh." + FX},
    "launch": {"s": 0.6, "max": 0.5, "lk": -16, "text": "A robot launching off the top of a steel ramp into the air: a springy metallic kick and an upward whoosh." + FX},
    "land": {"s": 0.5, "max": 0.4, "lk": -15, "text": "A robot landing hard on its feet on a metal floor: one heavy dull clunk thump." + FX},
    "jump": {"s": 0.5, "max": 0.35, "lk": -18, "text": "A robot hopping up: a short pneumatic hiss and pop." + FX},
    "step": {"s": 0.5, "max": 0.2, "lk": -24, "text": "One tiny soft robot footstep on metal: a light tap with a faint servo whirr." + FX},
    "reassemble": {"s": 1.0, "max": 0.9, "lk": -18, "text": "Robot parts flying back together: a magnetic whoosh pulling in, ending in a crisp mechanical clack-clack lock." + FX},
    # ------------------------------------------------------------ hits
    "bump": {"s": 0.5, "max": 0.45, "lk": -14, "text": "Two robots bumping shoulders: one dull heavy metal body thud." + FX},
    "swipe": {"s": 0.5, "max": 0.35, "lk": -17, "text": "A quick robotic arm swiping at a ball: a short sharp swish." + FX},
    "tackle": {"s": 0.8, "max": 0.7, "lk": -11, "text": "A heavy robot tackling another at full speed: a crunching heavy metal collision with a deep impact." + FX},
    "blowup": {"s": 1.6, "max": 1.5, "lk": -12, "text": "A robot smashed apart: a metallic crash bursting into pieces, bolts and steel plates clattering and bouncing across a metal floor." + FX},
    "slam": {"s": 1.5, "max": 1.4, "lk": -10, "text": "A giant robot ground-pound: a massive deep booming slam on a steel floor with a shuddering low rumble." + FX},
    "shockwave": {"s": 1.0, "max": 0.9, "lk": -14, "text": "An energy shockwave ring blasting outward: a deep whoomp with a crackling electric sweep." + FX},
    # ------------------------------------------------------------ throws
    "throw": {"s": 0.5, "max": 0.4, "lk": -16, "text": "A ball thrown quickly: a short soft airy whoosh." + FX},
    "shot": {"s": 0.7, "max": 0.6, "lk": -14, "text": "A ball hurled hard and high: a strong fast whoosh with a robotic arm snap." + FX},
    "charge": {"s": 2.0, "max": 2.0, "lk": -20, "loop": True, "text": "A steady futuristic energy charge hum: one sustained synth tone with a soft pulsing electric shimmer, even and continuous." + FX},
    "fake": {"s": 0.6, "max": 0.5, "lk": -16, "text": "A charged-up energy fizzling out: a short downward deflating power-down bwomp." + FX},
    "call": {"s": 0.5, "max": 0.4, "lk": -18, "text": "A small robot calling for the ball: two quick bright electronic chirp beeps." + FX},
    # ------------------------------------------------------------ the game
    "whistle": {"s": 1.0, "max": 0.9, "lk": -14, "text": "A referee's whistle starting play in a futuristic sports arena: one sharp loud electronic whistle blast." + FX},
    "goal": {"s": 2.5, "max": 2.4, "lk": -12, "text": "A goal is scored in a futuristic robot sports arena: a big stadium goal horn blast with a crowd cheering." + CROWD},
    "dunk": {"s": 3.0, "max": 2.9, "lk": -11, "text": "A spectacular slam dunk in a futuristic robot sports arena: a huge booming electric impact, then a stadium horn and a crowd roaring." + CROWD},
    "buzzer": {"s": 2.0, "max": 1.9, "lk": -13, "text": "The final buzzer of a game: one long loud arena buzzer horn." + FX},
    "banner": {"s": 1.0, "max": 0.9, "lk": -17, "text": "A scoreboard banner sliding onto the screen: a short futuristic swoosh into a bright synth hit." + UI},
    "ui_move": {"s": 0.5, "max": 0.15, "lk": -22, "text": "A soft short digital tick for moving between menu buttons." + UI},
    "ui_accept": {"s": 0.5, "max": 0.4, "lk": -18, "text": "A crisp bright digital confirm blip, rising." + UI},
    "ui_back": {"s": 0.5, "max": 0.35, "lk": -19, "text": "A soft low digital back blip, falling." + UI},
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


class Refused(Exception):
    pass


def generate(name: str, fmt: str) -> tuple:
    """One take: (pcm bytes, credits it cost)."""
    s = SOUNDS[name]
    body = {"text": s["text"], "duration_seconds": max(0.5, float(s["s"])), "prompt_influence": float(s.get("inf", 0.5)),
            "model_id": "eleven_text_to_sound_v2"}
    if s.get("loop"):
        body["loop"] = True
    last = ""
    for attempt in range(4):
        req = urllib.request.Request(API + "/sound-generation?output_format=" + fmt, data=json.dumps(body).encode(),
                                     method="POST", headers={"xi-api-key": api_key(), "Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(req, timeout=300) as r:
                return r.read(), r.headers.get("character-cost", "?")
        except urllib.error.HTTPError as e:
            last = "%d %s" % (e.code, e.read()[:240].decode("utf-8", "replace"))
            if e.code in (429, 500, 502, 503, 504):
                time.sleep(4 * (attempt + 1))
                continue
            raise Refused(last)
        except (urllib.error.URLError, TimeoutError) as e:
            last = str(e)
            time.sleep(4 * (attempt + 1))
    raise RuntimeError(last)


# ---------------------------------------------------------------- prep

def channels_of(nbytes: int, rate: int, seconds: float) -> int:
    """The API's PCM comes back interleaved stereo; tell by its length against the length asked for."""
    frames_mono = nbytes / 2
    return 2 if abs(frames_mono / rate - 2 * seconds) < abs(frames_mono / rate - seconds) else 1


def load_take(name: str) -> tuple:
    meta = json.load(open(os.path.join(SRC, name + ".json")))
    raw = open(os.path.join(SRC, name + ".pcm"), "rb").read()
    a = array.array("h")
    a.frombytes(raw[: len(raw) // 2 * 2])
    if sys.byteorder != "little":
        a.byteswap()
    ch = channels_of(len(raw), meta["rate"], meta["seconds"])
    if ch == 2:
        a = a[: len(a) // 2 * 2]
        mono = [(a[i] + a[i + 1]) * 0.5 / 32768.0 for i in range(0, len(a), 2)]
    else:
        mono = [v / 32768.0 for v in a]
    return mono, meta["rate"], ch


def loud_rms(x: list, rate: int) -> float:
    """RMS dBFS of the loud part: the 20 ms windows within 20 dB of the loudest one."""
    w = max(1, int(rate * 0.02))
    wins = [math.sqrt(sum(v * v for v in x[i:i + w]) / len(x[i:i + w])) for i in range(0, len(x), w) if x[i:i + w]]
    top = max(wins) if wins else 0.0
    keep = [r for r in wins if r > top * 0.1]
    if not keep:
        return -120.0
    return 20 * math.log10(max(1e-9, math.sqrt(sum(r * r for r in keep) / len(keep))))


def prep(name: str) -> dict:
    s = SOUNDS[name]
    x, rate, ch = load_take(name)
    peak = max((abs(v) for v in x), default=0.0)
    if peak < 1e-4:
        return {"name": name, "error": "silent take"}
    if s.get("loop"):
        # the middle of the take, its ends cross-faded so it plays round and round
        n = min(len(x), int(rate * float(s["max"])))
        x = x[:n]
        f = int(rate * 0.12)
        body = x[: n - f]
        for i in range(f):
            g = i / f
            body[i] = body[i] * math.sin(g * math.pi / 2) + x[n - f + i] * math.cos(g * math.pi / 2)
        x = body
    else:
        th = peak * 10 ** (-36 / 20)
        start = next((i for i, v in enumerate(x) if abs(v) > th), 0)
        x = x[max(0, start - int(rate * 0.003)):]
        end = len(x)
        while end > 0 and abs(x[end - 1]) < th:
            end -= 1
        x = x[: min(end + int(rate * 0.03), int(rate * float(s["max"])))]
        # a short fade, or for a long sound (a crowd still cheering when "max" cuts it) a fifth of it, up to 0.6 s
        fade = min(len(x), int(rate * (0.05 if len(x) < rate else min(0.6, 0.2 * len(x) / rate))))
        for i in range(fade):
            x[len(x) - fade + i] *= 1.0 - (i + 1) / fade
        att = min(len(x), int(rate * 0.002))
        for i in range(att):
            x[i] *= i / att
    lk = loud_rms(x, rate)
    peak = max(abs(v) for v in x)
    gain = min(10 ** ((float(s["lk"]) - lk) / 20), 10 ** (-1 / 20) / peak)
    x = [v * gain for v in x]
    out = os.path.join(DIR, name + ".wav")
    with wave.open(out, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(array.array("h", (max(-32767, min(32767, int(round(v * 32767)))) for v in x)).tobytes())
    return {"name": name, "seconds": len(x) / rate, "rate": rate, "src_channels": ch,
            "gain_db": 20 * math.log10(gain), "loud": loud_rms(x, rate)}


def main() -> None:
    only, force = [], False
    for a in sys.argv[1:]:
        if a.startswith("--only="):
            only = [x for x in a.split("=", 1)[1].split(",") if x]
        elif a == "--force":
            force = True
        elif a == "--list":
            secs = sum(max(0.5, float(s["s"])) for s in SOUNDS.values())
            for n, s in SOUNDS.items():
                print("%-12s %4.1f s  %s" % (n, float(s["s"]), s["text"][:90]))
            print("%d sounds, %.1f seconds asked for" % (len(SOUNDS), secs))
            return
        elif a == "--credits":
            used, limit = credits()
            print("CREDITS used %d of %d (%d left)" % (used, limit, limit - used))
            return
        elif a == "--prep":
            for n in SOUNDS:
                if os.path.exists(os.path.join(SRC, n + ".pcm")):
                    print("PREP", prep(n))
            return
    for n in only:
        if n not in SOUNDS:
            sys.exit("unknown sound %r" % n)
    os.makedirs(SRC, exist_ok=True)
    ignore = os.path.join(SRC, ".gdignore")
    if not os.path.exists(ignore):
        open(ignore, "w").close()   # Godot must not import the raw takes
    jobs = [n for n in (only or list(SOUNDS)) if force or not os.path.exists(os.path.join(SRC, n + ".pcm"))]
    if not jobs:
        print("SFX nothing to make (use --force to pay for new takes)")
        return
    before = credits()
    print("CREDITS before: used %d of %d (%d left)" % (before[0], before[1], before[1] - before[0]))
    # the output format: the best one the account allows, found on the first sound
    fmt, rate = FORMATS[0]
    first = jobs[0]
    for f, r in FORMATS:
        try:
            data, cost = generate(first, f)
            fmt, rate = f, r
            break
        except Refused as e:
            print("SFX %s refused %s: %s" % (first, f, e))
            if "quota" in str(e) or "credits" in str(e) or str(e).startswith(("401", "402")):
                sys.exit("SFX refused for credits or the key: not spending further")
    else:
        sys.exit("SFX no output format worked")
    results = {first: (data, cost)}
    print("SFX format %s" % fmt)
    stop = {"why": ""}

    def work(name: str) -> tuple:
        if stop["why"]:
            return name, None, "skipped: " + stop["why"]
        try:
            return (name,) + generate(name, fmt)
        except (Refused, RuntimeError) as e:
            if isinstance(e, Refused):
                stop["why"] = str(e)
            return name, None, str(e)

    with ThreadPoolExecutor(max_workers=3) as pool:
        for name, data, cost in pool.map(work, jobs[1:]):
            results[name] = (data, cost)
    spent = 0
    for name in jobs:
        data, cost = results[name]
        if data is None:
            print("SFX %-12s FAILED: %s" % (name, cost))
            continue
        with open(os.path.join(SRC, name + ".pcm"), "wb") as fh:
            fh.write(data)
        with open(os.path.join(SRC, name + ".json"), "w") as fh:
            json.dump({"rate": rate, "seconds": max(0.5, float(SOUNDS[name]["s"])), "format": fmt, "cost": cost}, fh)
        if str(cost).isdigit():
            spent += int(cost)
        p = prep(name)
        print("SFX %-12s %6.1f kB  cost %s  %s" % (name, len(data) / 1e3, cost, p))
    after = credits()
    print("CREDITS after: used %d of %d (%d left)" % (after[0], after[1], after[1] - after[0]))
    print("CREDITS spent this run: %d by the account's count, %d by the responses' cost headers" % (after[0] - before[0], spent))


if __name__ == "__main__":
    main()

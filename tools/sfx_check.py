"""Numbers for every finished sound effect, for when nobody can listen (the way spoken-realms/tools/sfx_ears.py
and tower-realms' sfx_levels.json judge sounds without ears):

    python tools/sfx_check.py            (exit code 1 if any sound is flagged)

Per assets/audio/sfx/<name>.wav: length, peak (dBFS), loudness (RMS dBFS of its loud part, what make_sfx.py levels
to), crest (peak over loudness), attack (ms to within 6 dB of the peak), tail (the last 30 ms against the loudness:
a one-shot should have died away, a loop shouldn't), clipped samples, and brightness (zero crossings, as Hz).
Flags: missing / silent / clipped / longer than its "max" / shorter than 60 ms / quieter than asked by more than
6 dB / a one-shot that is cut off while still loud. Every variant the game rotates (<name>-2.wav up to -6.wav) is
checked too, against picks.json; a sound picked none ([]) must have no file. Also checks every file is a sound
make_sfx.py knows (or one of its variants), and every take in src/takes.json has its raw file and its audition
file (takes/<name>.<k>.wav, the sound board's).
"""
import math, os, sys, wave

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_sfx import DIR, SRC, TAKES, META, PICKS, SOUNDS, load_json, loud_rms   # noqa: E402


def read(path: str) -> tuple:
    with wave.open(path, "rb") as w:
        rate, ch, sw, n = w.getframerate(), w.getnchannels(), w.getsampwidth(), w.getnframes()
        raw = w.readframes(n)
    import array
    a = array.array("h")
    a.frombytes(raw)
    x = [v / 32768.0 for v in a[::ch]]
    return x, rate, ch, sw


def db(v: float) -> float:
    return 20 * math.log10(max(v, 1e-9))


def main() -> None:
    bad = 0
    print("%-12s %6s %7s %7s %6s %7s %7s %5s %7s  %s" % ("sound", "len s", "peak", "loud", "crest", "atk ms", "tail",
                                                         "clip", "bright", "flags"))
    picks = load_json(PICKS, {})
    files = []
    for name in SOUNDS:
        ks = picks.get(name, [None])
        if not ks:
            print("%-12s picked none: no file, the game plays nothing" % name)
        for i, k in enumerate(ks):
            files.append((name, name if i == 0 else "%s-%d" % (name, i + 1), k))
    for name, fn, k in files:
        s = SOUNDS[name]
        f = os.path.join(DIR, fn + ".wav")
        flags = []
        if not os.path.exists(f):
            print("%-12s MISSING" % fn)
            bad += 1
            continue
        x, rate, ch, sw = read(f)
        n = len(x)
        length = n / rate
        peak = max((abs(v) for v in x), default=0.0)
        loud = loud_rms(x, rate)
        ipk = max(range(n), key=lambda i: abs(x[i])) if n else 0
        atk = next((i for i in range(n) if abs(x[i]) >= peak * 0.5), 0) / rate * 1000
        t = x[-int(rate * 0.03):]
        tail = db(math.sqrt(sum(v * v for v in t) / max(1, len(t)))) - loud
        clip = sum(1 for v in x if abs(v) >= 0.999)
        zc = sum(1 for i in range(1, n) if (x[i - 1] < 0) != (x[i] < 0))
        bright = zc / max(length, 1e-6) / 2
        if peak < 10 ** (-30 / 20):
            flags.append("SILENT")
        if clip > 3:
            flags.append("CLIPPED")
        if length > float(s["max"]) + 0.05:
            flags.append("TOO LONG")
        if length < 0.06:
            flags.append("TOO SHORT")
        if loud < float(s["lk"]) - 6:
            flags.append("QUIET (asked %d)" % s["lk"])
        if not s.get("loop") and tail > -14:
            flags.append("CUT OFF LOUD")
        if ch != 1 or sw != 2:
            flags.append("NOT MONO 16-BIT")
        bad += bool(flags)
        print("%-12s %6.2f %7.1f %7.1f %6.1f %7.0f %7.1f %5d %6.0fHz  %s" % ("%s:%s" % (fn, k), length, db(peak), loud, db(peak) - loud,
                                                                         atk, tail, clip, bright, " ".join(flags) or "ok"))
    known = {fn for _, fn, _ in files}
    extra = [f for f in os.listdir(DIR) if f.endswith(".wav") and f[:-4] not in known]
    for f in extra:
        print("EXTRA file not in make_sfx.SOUNDS or picks.json: %s" % f)
    lost = []
    meta = load_json(META, {})
    for name, ks in meta.items():
        for k in ks:
            for f in (os.path.join(SRC, "%s.%s.wav" % (name, k)), os.path.join(TAKES, "%s.%s.wav" % (name, k))):
                if not os.path.exists(f):
                    lost.append(os.path.relpath(f, DIR))
    for f in lost:
        print("TAKE FILE MISSING: %s" % f)
    bad += len(extra) + len(lost)
    ntakes = sum(len(v) for v in meta.values())
    print("SFX CHECK %s: %d sounds, %d files in play, %d takes on the board, %d flagged" % (
        "PASS" if bad == 0 else "FAIL", len(SOUNDS), len(files), ntakes, bad))
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()

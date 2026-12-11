"""Turns a generated track (assets/audio/music/src/<track>.mp3, from tools/make_music.py) into a seamless loop cut on
bar lines: assets/audio/music/<track>.ogg, which scripts/audio.gd plays with looping on.

Run with Blender's Python (it bundles the audio library that reads mp3 and writes ogg; nothing is rendered):
    blender -b --factory-startup --python tools/loop_music.py -- <track> [--bpm=92]

How (adapted from spoken-realms/tools/blender/loop_music.py, which cuts by sound alone):
  1. the beat: an onset envelope (spectral flux, 100 frames/s), its autocorrelation gives the beat period near the
     asked tempo, then a fine search over the whole track pins it to a tenth of a millisecond, and the phase where
     the onsets line up best. The bar is four beats; its downbeat is the beat phase with the strongest onsets.
  2. the loop is track[a:b], with a a downbeat a few seconds in (past any quiet run-in) and b = a + n whole bars,
     n chosen so the sound (48-band spectrogram, 3 s either side) around b best matches the sound around a.
  3. the last XFADE seconds before b are blended (equal power) with the XFADE seconds before a, so the jump from b
     back to a is already playing what comes next.
"""
import os
import sys
import aud
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
TRACK = next((a for a in ARGS if not a.startswith("--")), "arena")
BPM = float(next((a.split("=", 1)[1] for a in ARGS if a.startswith("--bpm=")), "92"))
SRC = os.path.join(ROOT, "assets", "audio", "music", "src", "%s.mp3" % TRACK)
OUT = os.path.join(ROOT, "assets", "audio", "music", "%s.ogg" % TRACK)
A_SECONDS = 3.0         # the earliest the loop may start (raised past a quiet run-in)
XFADE = 0.6             # seconds of blend at the seam (short: the cut is already on a bar line)
HOP = 0.01              # analysis frame, seconds
MATCH = 3.0             # seconds either side of the seam that must sound alike
MIN_LOOP = 60.0         # the loop is at least this long
PHRASE_SLACK = 0.03     # how much worse a match a whole number of 4-bar phrases may be and still win

snd = aud.Sound(SRC)
rate = int(snd.specs[0])
pcm = snd.data().astype(np.float32)          # (samples, channels)
if pcm.ndim == 1:
    pcm = pcm[:, None]
mono = pcm.mean(1)
print("LOOP source %.1f s, %d Hz, %d ch" % (len(mono) / rate, rate, pcm.shape[1]))

hop = int(rate * HOP)
n_fft = 2048
frames = (len(mono) - n_fft) // hop
win = np.hanning(n_fft).astype(np.float32)
spec = np.empty((frames, n_fft // 2 + 1), np.float32)
for i in range(0, frames, 2048):
    idx = np.arange(i, min(frames, i + 2048))[:, None] * hop + np.arange(n_fft)[None]
    spec[i:i + len(idx)] = np.abs(np.fft.rfft(mono[idx] * win, axis=1))
edges = np.unique(np.geomspace(2, n_fft // 2, 49).astype(int))
bands = np.stack([spec[:, lo:hi].sum(1) for lo, hi in zip(edges[:-1], edges[1:])], 1)
feat = np.log1p(bands * 10)
feat -= feat.mean(0)

# --- 1. the beat
logspec = np.log1p(spec * 10)
flux = np.maximum(0.0, np.diff(logspec, axis=0)).sum(1)
flux = np.concatenate([[0.0], flux])
flux -= np.convolve(flux, np.ones(31) / 31, mode="same")        # take away the slow swell: keep the hits
flux = np.maximum(flux, 0.0)
ac = np.correlate(flux, flux, mode="full")[len(flux) - 1:]
want = 60.0 / BPM / HOP                                          # frames per beat, as asked
cands = []
for lag in range(int(60.0 / 200 / HOP), int(60.0 / 60 / HOP) + 1):
    if 0 < lag < len(ac) - 1 and ac[lag] >= ac[lag - 1] and ac[lag] >= ac[lag + 1]:
        # prefer the peak nearest the asked tempo (half / double tempo peaks are strong too)
        cands.append((ac[lag] * np.exp(-0.5 * (np.log2(lag / want) / 0.25) ** 2), lag))
lag0 = max(cands)[1] if cands else want
t = np.arange(len(flux)) * HOP


def comb(period: float, phase: float) -> float:
    k = np.arange(int((t[-1] - phase) / period))
    idx = np.round((phase + k * period) / HOP).astype(int)
    idx = idx[idx < len(flux)]
    return float(flux[idx].mean())


best = (-1.0, 0.0, 0.0)
for period in np.arange(lag0 * HOP - 0.012, lag0 * HOP + 0.012, 0.0002):
    for phase in np.arange(0.0, period, HOP):
        s = comb(period, phase)
        if s > best[0]:
            best = (s, period, phase)
_, beat, phase = best
# refine the phase below the frame size
fine = max(((comb(beat, p), p) for p in np.arange(phase - HOP, phase + HOP, 0.001) if p >= 0))[1]
phase = fine
bar = 4 * beat
down = max(range(4), key=lambda j: comb(bar, phase + j * beat))
downbeat = phase + down * beat
print("LOOP tempo %.2f BPM (beat %.4f s, bar %.4f s), first downbeat %.3f s" % (60.0 / beat, beat, bar, downbeat))

# --- 2. the loop on bar lines
sec = np.array([20 * np.log10(np.sqrt(np.mean(mono[s0:s0 + rate] ** 2)) + 1e-9) for s0 in range(0, len(mono) - rate, rate)])
med = float(np.median(sec))
start_s = min(max(A_SECONDS, float(np.argmax(sec >= med - 2.5))), 30.0)
end_s = float(len(sec) - int(np.argmax(sec[::-1] >= med - 3.0)))
print("LOOP median %.1f dBFS per second, full strength from %.0f s to %.0f s" % (med, start_s, end_s))
a_s = downbeat + bar * np.ceil((max(start_s, XFADE + MATCH) - downbeat) / bar)
m = int(MATCH / HOP)
a_f = int(round(a_s / HOP))
ref = feat[a_f - m:a_f + m].ravel()
ref = ref / np.linalg.norm(ref)
scores = []
n = 1
while True:
    b_s = a_s + n * bar
    if b_s + MATCH > min(end_s, (frames - 1) * HOP):
        break
    if b_s - a_s >= MIN_LOOP:
        b_f = int(round(b_s / HOP))
        w = feat[b_f - m:b_f + m].ravel()
        scores.append((float(ref @ w) / (np.linalg.norm(w) + 1e-9), n, b_s))
    n += 1
scores.sort(reverse=True)
print("LOOP best bar counts:", ", ".join("%d bars %.3f" % (n, s) for s, n, _ in scores[:5]))
# Hip-hop runs in 4- and 8-bar phrases: a whole number of phrases keeps the fills where they belong after the jump,
# so take the best multiple of 4 bars unless it matches clearly worse than the best of all.
phrased = [x for x in scores if x[1] % 4 == 0]
score, bars, b_s = phrased[0] if phrased and phrased[0][0] >= scores[0][0] - PHRASE_SLACK else scores[0]
sa, sb = int(round(a_s * rate)), int(round(b_s * rate))
print("LOOP a=%.3f s  b=%.3f s  loop %.3f s = %d bars  match %.3f" % (sa / rate, sb / rate, (sb - sa) / rate, bars, score))

# --- 3. the blend
x = int(XFADE * rate)
tt = np.linspace(0, np.pi / 2, x, dtype=np.float32)[:, None]
body = pcm[sa:sb].copy()
body[-x:] = pcm[sb - x:sb] * np.cos(tt) + pcm[sa - x:sa] * np.sin(tt)   # equal-power blend
peak = float(np.abs(body).max())
if peak > 0.98:
    body *= 0.98 / peak
    peak = 0.98
loud = 20 * np.log10(np.sqrt(np.mean(body ** 2)))
# the seam: how big a jump the last sample to the first is, next to the track's typical sample step
jump = float(np.abs(body[0] - body[-1]).max())
typ = float(np.percentile(np.abs(np.diff(body[:, 0])), 99))
print("LOOP peak %.3f  rms %.1f dBFS  seam step %.4f (99th percentile step %.4f)" % (peak, loud, jump, typ))

out = aud.Sound.buffer(np.ascontiguousarray(body), rate)
out.write(OUT, rate=rate, channels=aud.CHANNELS_STEREO, format=aud.FORMAT_FLOAT32,
          container=aud.CONTAINER_OGG, codec=aud.CODEC_VORBIS, bitrate=160000)
print("LOOP wrote", OUT, "%.1f MB" % (os.path.getsize(OUT) / 1e6))

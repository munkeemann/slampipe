"""Makes Slampipe's sound effects with the ElevenLabs sound-effects API, picks the best takes by their numbers, and
writes the audition page.

    python tools/make_sfx.py --only=skrrt,rim [--takes=3]    new takes (paid) for those sounds, then picks
    python tools/make_sfx.py --all [--takes=3]               new takes for every sound (paid)
    python tools/make_sfx.py --pick=skrrt:3                  play take 3 as skrrt (no new takes, nothing paid)
    python tools/make_sfx.py --pick=skrrt:3,1,rim:2          skrrt: take 3, then 1 in the rotation; rim: take 2
    python tools/make_sfx.py --pick=contest:none             contest plays nothing (its takes stay, to pick again)
    python tools/make_sfx.py --auto[=skrrt,rim]              re-pick by the numbers (every sound, or those)
    python tools/make_sfx.py --prep                          re-trim, re-level and re-score every take (free)
    python tools/make_sfx.py --board                         rewrite docs/sound_board.html
    python tools/make_sfx.py --list | --credits

Takes: each one is kept raw (mono, 16-bit) as assets/audio/sfx/src/<name>.<k>.wav, with its prompt and cost in
src/takes.json. Take 0 is the first pass's single take (judged by numbers only, kept to compare); takes 1 and up
were asked for with the prompts below. Every take is prepped into assets/audio/sfx/takes/<name>.<k>.wav (what the
audition page plays, the same way the game would): the silence before it trimmed, cut to "max" with a short fade,
levelled to "lk" (RMS dBFS of its loud part) with the peak under -1 dBFS. Neither folder is imported by Godot.

Picks: assets/audio/sfx/picks.json, name -> the take numbers in play, the first the main one. The game plays
assets/audio/sfx/<name>.wav (the first), then <name>-2.wav up to <name>-6.wav (the rest, at most MAX_VARS in all, for
the sounds that repeat a lot: scripts/audio.gd rotates them, VARIANTS there, with a small pitch and volume spread).
--pick and --auto rewrite those files and remove the ones no longer picked. A sound picked none (--pick=<name>:none,
[] in picks.json) has no file at all, so the game plays nothing for it; its takes stay on the board to pick later.

Scores (lower is better), from the prepped take: attack (ms to within 6 dB of its loudest 2 ms), ring (s from the
loudest moment until it stays 30 dB down), hits (separate onsets), brightness (RMS frequency: how fast it wiggles,
in Hz), low end (share of energy under 150 Hz), cut (how loud it still was where "max" cut it), clipping in the raw
take, and whether the peak limit kept it from reaching its loudness. Each sound's targets are its "kind" plus its own
"atk" / "ring" / "hits" / "br" / "low". --auto picks the best new take (of those asked for with the sound's current
prompt, when it has any: a rewritten prompt's takes, not the old prompt's); for a sound with "vars" > 1 it adds the
next best whose score is close and whose brightness and low end match the main one, so the rotation sounds like one
sound.

The audition page (docs/sound_board.html, rewritten by every run): the newest sounds (NEW) first, every take side by
side in take order with the --pick command that chooses it under it (a take from an earlier prompt in a row below),
then every other sound.

Reads the key from ELEVENLABS_API_KEY (environment, or the Windows user environment) and never prints it. Prints
the account's credits before and after a paid run, and stops if a call is refused.
"""
import array, html, json, math, os, shutil, sys, time, urllib.error, urllib.request, wave
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DIR = os.path.join(ROOT, "assets", "audio", "sfx")
SRC = os.path.join(DIR, "src")
TAKES = os.path.join(DIR, "takes")
PICKS = os.path.join(DIR, "picks.json")
META = os.path.join(SRC, "takes.json")
SCORES = os.path.join(TAKES, "scores.json")
BOARD = os.path.join(ROOT, "docs", "sound_board.html")
API = "https://api.elevenlabs.io/v1"
FORMATS = (("pcm_44100", 44100), ("pcm_22050", 22050))   # the first the account allows
MAX_VARS = 6   # the most takes a sound rotates: <name>.wav, <name>-2.wav ... <name>-6.wav (scripts/audio.gd VARIANTS)

FX = " Close-miked, crisp sharp transient, completely dry: no reverb, no echo, no room. Arcade sports video game sound effect, no music, no voices."
AIR = " Close-miked, tight and quick, completely dry: no reverb, no echo. Arcade sports video game sound effect, no music, no voices."
UI = " Clean arcade video game menu sound, crisp, completely dry, no reverb, no music, no voices."
BIG = " Punchy arcade sports video game sound effect, no music, no speech."
STING = " Arcade sports video game highlight sound effect, punchy and short, completely dry, no voices, no speech."
CALL = " A robot's short coded signal in an arcade sports video game: synthesized electronic tones only, crisp, completely dry, no reverb, no music, no voices, no words."

# kind: the default targets for scoring. atk: attack in ms at most; hits: separate onsets at most; ring: seconds from
# the loudest moment until it stays 30 dB down, at most.
KINDS = {
    "hit": {"atk": 6, "hits": 1},
    "boom": {"atk": 12, "hits": 2},
    "whoosh": {"atk": 160, "hits": 2},
    "long": {"atk": 40},
    "ui": {"atk": 6, "hits": 2},
    "loop": {},
}

# name: {"when": when it plays (the audition page), "s": seconds asked for, "max": longest the finished sound may be,
# "lk": loudness (RMS dBFS of its loud part), "inf": prompt influence (0..1: how literally), "takes": how many takes
# a full run asks for, "vars": how many play in rotation, "kind" and the scoring targets (see KINDS; "br" brightness
# Hz range, "low" low-end share range), "decay": shaped to die away with this time constant (s) after its peak,
# "loop": a seamless loop, "text": the prompt}
SOUNDS = {
    # ------------------------------------------------------------ the ball
    "ball_floor": {"when": "the ball bouncing on the flat floor", "s": 0.5, "max": 0.32, "lk": -14, "inf": 0.7, "takes": 4, "vars": 6,
                   "kind": "hit", "ring": 0.2, "br": (250, 2500), "low": (0.15, 0.65),
                   "text": "A basketball bouncing once on a hard court: one punchy round rubber bounce thump with a light metallic ring, short." + FX},
    "ball_ramp": {"when": "the ball bouncing on a ramp", "s": 0.5, "max": 0.42, "lk": -14, "inf": 0.7, "takes": 3, "vars": 2,
                  "kind": "hit", "ring": 0.32, "br": (300, 3000), "low": (0.02, 0.7),
                  "text": "A basketball bouncing once on a hollow sloped steel ramp: one punchy rubber bounce with a short hollow resonant metal bong." + FX},
    "ball_glass": {"when": "the ball hitting the side or end glass", "s": 0.5, "max": 0.42, "lk": -15, "inf": 0.7, "takes": 3, "vars": 2,
                   "kind": "hit", "ring": 0.3, "br": (400, 4000),
                   "text": "A hard ball slamming into a thick plexiglass hockey rink board: one sharp heavy smack with a brief board rattle." + FX},
    "rim": {"when": "the ball clanking off the hole's metal rim", "s": 0.6, "max": 0.55, "lk": -13, "inf": 0.7, "takes": 3, "vars": 2,
            "kind": "hit", "ring": 0.45, "br": (1000, 6000), "low": (0.0, 0.2),
            "text": "A basketball clanking hard off a steel basketball rim: one sharp bright metallic clang with a short ring." + FX},
    "swish": {"when": "a score: the ball going in", "s": 1.0, "max": 0.9, "lk": -14, "inf": 0.6, "takes": 3, "vars": 1,
              "kind": "long", "br": (400, 5000),
              "text": "A ball dropping through a glowing energy hoop: a fast clean net swish into a deep punchy electric whoomp." + AIR},
    "catch": {"when": "a catch, and a block (with stuff)", "s": 0.5, "max": 0.28, "lk": -14, "inf": 0.7, "takes": 4, "vars": 3,
              "kind": "hit", "ring": 0.15, "br": (500, 5000),
              "text": "A robot catching a basketball in metal hands: one tight leather slap with a crisp mechanical clamp click." + FX},
    "pickup": {"when": "picking the ball up, or it being handed back", "s": 0.5, "max": 0.28, "lk": -17, "inf": 0.7, "takes": 3, "vars": 2,
               "kind": "hit", "hits": 2, "ring": 0.15, "br": (600, 6000),
               "text": "A robot hand snatching a basketball off the floor: a quick dry rubber grab and a small servo click." + FX},
    # ------------------------------------------------------------ moving
    "skrrt": {"when": "a really sharp cut or stop at speed", "s": 0.6, "max": 0.45, "lk": -15, "inf": 0.65, "takes": 4, "vars": 3,
              "kind": "hit", "atk": 25, "hits": 2, "ring": 0.4, "br": (1800, 9000), "low": (0.0, 0.1),
              "text": "A sneaker squeak skid on a basketball court, but a robot foot on polished steel: one sharp high squealing skrrt with a gritty metal scrape, short." + FX},
    "dash": {"when": "the Vector's DASH (and a replay ending)", "s": 0.5, "max": 0.42, "lk": -15, "inf": 0.65, "takes": 3, "vars": 1,
             "kind": "whoosh", "atk": 80, "br": (1200, 8000), "low": (0.0, 0.15),
             "text": "A sharp fast airy whoosh of something blurring right past the microphone: a quick bright swell and a clean cut, no thump, no impact." + AIR},
    "boost": {"when": "the Relay's BOOST", "s": 1.2, "max": 1.0, "lk": -14, "inf": 0.6, "takes": 3, "vars": 1,
              "kind": "long", "atk": 25, "br": (500, 6000),
              "text": "A rocket booster kicking in: an explosive ignition pop then a short roaring jet blast that quickly fades." + AIR},
    "jet": {"when": "the Vector's JET", "s": 0.7, "max": 0.6, "lk": -15, "inf": 0.6, "takes": 3, "vars": 1,
            "kind": "long", "atk": 30, "br": (800, 7000),
            "text": "A short powerful burst of a jetpack thruster: a punchy pressurized whoosh-roar." + AIR},
    "truck": {"when": "the Sentinel's TRUCK", "s": 1.0, "max": 0.85, "lk": -13, "inf": 0.6, "takes": 3, "vars": 1,
              "kind": "boom", "hits": 5, "br": (150, 2500), "low": (0.1, 1.0),
              "text": "A heavy robot charging like a bull: fast pounding heavy metal stomps over a growling engine rev." + FX},
    "spin": {"when": "the Relay's SPIN", "s": 0.5, "max": 0.45, "lk": -16, "inf": 0.65, "takes": 3, "vars": 1,
             "kind": "whoosh", "atk": 60, "br": (900, 8000), "low": (0.0, 0.15),
             "text": "A fast spin move: a quick whirling double whoosh with a mechanical servo whirr." + AIR},
    "launch": {"when": "flying off the top of a ramp", "s": 0.6, "max": 0.5, "lk": -16, "inf": 0.65, "takes": 3, "vars": 1,
               "kind": "whoosh", "atk": 20, "br": (500, 6000),
               "text": "A robot springing off a steel ramp lip: a sharp metallic spring kick and a quick upward whoosh." + AIR},
    "land": {"when": "landing after a real drop", "s": 0.5, "max": 0.36, "lk": -15, "inf": 0.7, "takes": 4, "vars": 3,
             "kind": "boom", "hits": 1, "ring": 0.25, "br": (120, 2000), "low": (0.12, 1.0),
             "text": "A robot landing on a steel floor: one solid punchy metal thud-clank, weighty but not booming, short." + FX},
    "jump": {"when": "a jump", "s": 0.5, "max": 0.3, "lk": -18, "inf": 0.7, "takes": 4, "vars": 2,
             "kind": "hit", "atk": 10, "ring": 0.2, "br": (700, 7000), "low": (0.0, 0.3),
             "text": "A robot jumping off the floor: one quick pneumatic piston pop with a short puff of air, light and springy." + FX},
    "step": {"when": "your own robot's footsteps, only while it sprints", "s": 0.5, "max": 0.18, "decay": 0.045, "lk": -24, "inf": 0.7, "takes": 4, "vars": 3,
             "kind": "hit", "ring": 0.12, "br": (400, 5000), "low": (0.0, 0.5),
             "text": "One robot footstep on a metal court: a short solid tap-thud of a metal foot, mid-range, not clicky and not booming, very short." + FX},
    "reassemble": {"when": "a blown-apart robot flying back together", "s": 0.9, "max": 0.8, "lk": -18, "inf": 0.6, "takes": 3, "vars": 1,
                   "kind": "long", "atk": 200, "br": (600, 6000),
                   "text": "Scattered robot parts snapping back together: a fast reverse magnetic swoosh ending in a satisfying crisp mechanical clack-lock." + FX},
    # ------------------------------------------------------------ hits
    "bump": {"when": "a bump, a strip, a soft hit", "s": 0.5, "max": 0.32, "lk": -14, "inf": 0.7, "takes": 4, "vars": 3,
             "kind": "boom", "hits": 1, "ring": 0.25, "br": (150, 2500), "low": (0.08, 1.0),
             "text": "Two metal robots colliding shoulder to shoulder: one short punchy clank-thud, a solid metal body hit with a little crunch." + FX},
    "swipe": {"when": "the Relay's STEAL swipe", "s": 0.5, "max": 0.3, "lk": -17, "inf": 0.65, "takes": 3, "vars": 2,
              "kind": "whoosh", "atk": 50, "ring": 0.2, "br": (1500, 9000), "low": (0.0, 0.1),
              "text": "A fast arm swiping through the air like a sword: one short thin bright airy swish, no impact, no thump." + AIR},
    "tackle": {"when": "a hard hit landing", "s": 0.7, "max": 0.6, "lk": -11, "inf": 0.65, "takes": 3, "vars": 2,
               "kind": "boom", "br": (200, 3000), "low": (0.08, 1.0),
               "text": "A brutal full-speed robot tackle: a huge crunching metal collision with a deep punchy impact." + FX},
    "blowup": {"when": "a robot blown apart", "s": 1.4, "max": 1.3, "lk": -12, "inf": 0.6, "takes": 3, "vars": 2,
               "kind": "boom", "hits": 8, "br": (400, 5000),
               "text": "A robot smashed to pieces: a big crunchy metal burst, then bolts and steel plates clattering across a metal floor." + FX},
    "slam": {"when": "the Sentinel's SLAM", "s": 1.2, "max": 1.1, "lk": -10, "inf": 0.65, "takes": 3, "vars": 1,
             "kind": "boom", "br": (60, 2500), "low": (0.25, 1.0),
             "text": "Two huge metal robot fists slamming down onto a steel floor together: one heavy metal double impact boom, a deep crunching clang of steel on steel, then a short low rumble." + FX},
    "shockwave": {"when": "the Sentinel's TACKLE going off", "s": 0.9, "max": 0.8, "lk": -14, "inf": 0.65, "takes": 3, "vars": 1,
                  "kind": "boom", "br": (150, 3500), "low": (0.08, 1.0),
                  "text": "An energy shockwave blasting outward: a deep punchy whoomp with a bright crackling electric sweep." + FX},
    "lunge": {"when": "a lunge: the Vector's SHOULDER or the Sentinel's TACKLE", "s": 0.5, "max": 0.4, "lk": -15, "inf": 0.65, "takes": 5,
              "vars": 3, "kind": "whoosh", "atk": 40, "ring": 0.25, "br": (600, 6000), "low": (0.0, 0.35),
              "text": "A robot lunging forward fast: a sharp hiss of pneumatic air pistons firing and a quick bright airy whoosh, mid and high frequencies, no rumble, no bass, no impact." + AIR},
    "stuff": {"when": "STUFFED! (a dunk swatted or knocked away) and BLOCKED! (a shot caught at the hole)", "s": 0.7, "max": 0.6, "lk": -12,
              "inf": 0.65, "takes": 5, "vars": 1, "kind": "boom", "ring": 0.4, "br": (250, 3500), "low": (0.15, 0.9),
              "text": "A huge robot hand swatting a basketball away at the rim: one loud sharp metal-and-rubber palm smack, crisp and cracking like a whip, with a short punchy low thump under it." + FX},
    "strip": {"when": "STRIPPED!: a shoulder knocking the ball loose", "s": 0.5, "max": 0.4, "lk": -14, "inf": 0.7, "takes": 5, "vars": 1,
              "kind": "hit", "atk": 8, "hits": 2, "ring": 0.3, "br": (500, 5000), "low": (0.03, 0.6),
              "text": "A metal robot shoulder slamming into a basketball and knocking it loose: one loud sharp clank on the ball and a bright springy rubber boing as the ball pops free, short and punchy." + FX},
    "steal": {"when": "STOLEN! and PICKED OFF!: a steal or an interception", "s": 0.5, "max": 0.35, "lk": -15, "inf": 0.7, "takes": 5, "vars": 2,
              "kind": "hit", "atk": 40, "hits": 2, "ring": 0.2, "br": (1000, 8000), "low": (0.0, 0.3),
              "text": "A fast robot hand snatching a basketball away: a quick tight zip whoosh that ends in a crisp magnetic clamp snap, short." + FX},
    "hold": {"when": "a carrier holding on to the ball through a hit, a shoulder or a steal try (a Sentinel in his paint, a bigger robot)", "s": 0.5, "max": 0.4, "lk": -15, "inf": 0.7,
             "takes": 5, "vars": 2, "kind": "hit", "atk": 10, "hits": 2, "ring": 0.3, "br": (250, 3500), "low": (0.05, 0.7),
             "text": "A heavy robot gripping a ball tight through a hit: one solid hydraulic clamp locking shut with a short strained low servo groan, stubborn and heavy, short." + FX},
    "whiff": {"when": "the Relay's STEAL swipe missing", "s": 0.5, "max": 0.4, "lk": -18, "inf": 0.65, "takes": 5, "vars": 1,
              "kind": "whoosh", "atk": 60, "ring": 0.25, "br": (700, 7000), "low": (0.0, 0.25),
              "text": "A robot grabbing at a ball and missing: a thin empty airy swish then a small loose metal rattle as it stumbles off balance, short." + AIR},
    # ------------------------------------------------------------ throws
    "throw": {"when": "a pass (and a dunk's swing)", "s": 0.5, "max": 0.34, "lk": -16, "inf": 0.65, "takes": 4, "vars": 3,
              "kind": "whoosh", "atk": 40, "ring": 0.25, "br": (800, 8000), "low": (0.0, 0.15),
              "text": "A ball thrown fast right past the microphone: one short quick bright airy swoosh, no impact, no thump." + AIR},
    "shot": {"when": "a shot", "s": 0.6, "max": 0.5, "lk": -14, "inf": 0.65, "takes": 3, "vars": 2,
             "kind": "whoosh", "atk": 15, "br": (600, 7000),
             "text": "A basketball launched hard from a robot arm: a crisp pneumatic launch thump into a fast rising whoosh." + AIR},
    "contest": {"when": "a contested shot: a defender close enough to widen it (with the shot)", "s": 0.5, "max": 0.35, "lk": -18, "inf": 0.65,
                "takes": 5, "vars": 1, "kind": "whoosh", "atk": 30, "ring": 0.2, "br": (900, 8000), "low": (0.0, 0.2),
                "text": "A defender's metal hand flashing up right in a shooter's face: a quick tight close-up fwip with a short crackling electric zap." + AIR},
    "charge": {"when": "a person holding a throw (loops; pitch follows the power)", "s": 2.0, "max": 2.0, "lk": -20, "inf": 0.6, "takes": 3,
               "vars": 1, "kind": "loop", "loop": True, "br": (150, 3000),
               "text": "A steady charging energy hum: one smooth sustained synth drone with a gentle electric shimmer, constant pitch and constant volume." + UI},
    "fake": {"when": "a held throw running out", "s": 0.5, "max": 0.45, "lk": -16, "inf": 0.65, "takes": 3, "vars": 1,
             "kind": "long", "atk": 15, "br": (200, 4000),
             "text": "A charged power fizzling out: a quick downward deflating synth power-down bwomp." + UI},
    "call": {"when": "calling for the ball", "s": 0.5, "max": 0.5, "lk": -18, "inf": 0.65, "takes": 3, "vars": 1,
             "kind": "ui", "hits": 6, "br": (900, 9000),
             "text": "A small robot calling for the ball: two quick bright cheerful electronic chirps, bee-boop." + UI},
    # ------------------------------------------------------------ the game
    "whistle": {"when": "the tip-off drop and every restart", "s": 0.8, "max": 0.7, "lk": -14, "inf": 0.7, "takes": 3, "vars": 1,
                "kind": "long", "atk": 20, "br": (1500, 7000),
                "text": "A referee blowing a sports whistle once: one short sharp piercing blast." + FX},
    "goal": {"when": "a score (not a dunk)", "s": 2.5, "max": 2.4, "lk": -12, "inf": 0.5, "takes": 3, "vars": 1,
             "kind": "long", "br": (300, 5000),
             "text": "A goal scored in an arena: a loud punchy stadium goal horn blast with a big crowd cheer bursting in at once." + BIG},
    "dunk": {"when": "a dunk", "s": 3.0, "max": 2.9, "lk": -11, "inf": 0.5, "takes": 3, "vars": 1,
             "kind": "long", "atk": 15, "br": (200, 5000),
             "text": "A monster slam dunk in an arena: a huge booming metal rim slam impact, then a stadium horn and a roaring crowd." + BIG},
    "oop": {"when": "an alley-oop: a pass caught in the air and dunked (on top of the dunk)", "s": 1.0, "max": 0.9, "lk": -16, "inf": 0.6,
            "takes": 5, "vars": 1, "kind": "long", "atk": 200, "br": (500, 6000),
            "text": "An alley-oop highlight sting: a fast rising synth whoosh swooping up into one punchy bright synth stab hit with a quick DJ record scratch." + STING},
    "buzzer": {"when": "the clock running out", "s": 1.6, "max": 1.5, "lk": -13, "inf": 0.7, "takes": 3, "vars": 1,
               "kind": "long", "atk": 20, "br": (300, 4000),
               "text": "The final buzzer of a basketball game: one long loud harsh arena buzzer horn." + BIG},
    "banner": {"when": "a match starting, OVERTIME, the final score", "s": 1.0, "max": 0.9, "lk": -17, "inf": 0.6, "takes": 3, "vars": 1,
               "kind": "long", "atk": 150, "br": (400, 6000),
               "text": "A scoreboard title slamming onto the screen: a fast whoosh into a punchy bright synth impact hit." + UI},
    "ui_move": {"when": "menu focus moving, a setting stepped, the tip-off count", "s": 0.5, "max": 0.1, "decay": 0.025, "lk": -22, "inf": 0.7, "takes": 3,
                "vars": 1, "kind": "ui", "ring": 0.07, "br": (900, 9000),
                "text": "A tiny crisp digital menu tick, very short and clean." + UI},
    "ui_accept": {"when": "a menu button pressed", "s": 0.5, "max": 0.35, "lk": -18, "inf": 0.7, "takes": 3, "vars": 1,
                  "kind": "ui", "ring": 0.3, "br": (700, 7000),
                  "text": "A crisp bright digital confirm blip: two quick rising tones." + UI},
    "ui_back": {"when": "Back in the menus", "s": 0.5, "max": 0.3, "lk": -19, "inf": 0.7, "takes": 3, "vars": 1,
                "kind": "ui", "ring": 0.25, "br": (300, 5000),
                "text": "A soft short digital back blip: one falling tone." + UI},
    # ------------------------------------------------------------ play calls (the d-pad): one chirp each, told apart by shape
    "call_lob": {"when": "play call: LOB (1-4 / the d-pad: the caller's team hears it)", "s": 0.5, "max": 0.4, "lk": -17, "inf": 0.75, "takes": 5, "vars": 1,
                 "kind": "ui", "atk": 10, "ring": 0.3, "br": (900, 9000),
                 "text": "One bright electronic blip that slides smoothly up and back down in pitch like a ball's high arc: a quick boo-weeoo." + CALL},
    "call_screen": {"when": "play call: SCREEN (1-4 / the d-pad: the caller's team hears it)", "s": 0.5, "max": 0.4, "lk": -17, "inf": 0.75, "takes": 5, "vars": 1,
                    "kind": "ui", "ring": 0.25, "br": (300, 4500),
                    "text": "Two very short low square-wave computer beeps with a clear silent gap between them, both on the same pitch, then silence: bup ... bup." + CALL},
    "call_spread": {"when": "play call: SPREAD (1-4 / the d-pad: the caller's team hears it)", "s": 0.5, "max": 0.4, "lk": -17, "inf": 0.75, "takes": 5, "vars": 1,
                    "kind": "ui", "hits": 3, "ring": 0.25, "br": (900, 9000),
                    "text": "Three very quick bright electronic beeps stepping upward in pitch, fanning out: bip-bip-bip." + CALL},
    "call_long": {"when": "play call: GO LONG (1-4 / the d-pad: the caller's team hears it)", "s": 0.6, "max": 0.55, "lk": -17, "inf": 0.75, "takes": 5, "vars": 1,
                  "kind": "ui", "atk": 10, "hits": 1, "ring": 0.45, "br": (900, 9000),
                  "text": "One long electronic beep that zips quickly upward then holds a high steady tone, like a signal sent far away: zzweeeee." + CALL},
}
## This pass's sounds: the sound board shows them first, every take side by side with its own --pick command.
NEW = ("slam", "lunge", "stuff", "strip", "steal", "hold", "whiff", "contest", "oop", "call_lob", "call_screen", "call_spread", "call_long")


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


# ---------------------------------------------------------------- files

def load_json(path: str, default):
    try:
        with open(path) as fh:
            return json.load(fh)
    except (OSError, ValueError):
        return default


def save_json(path: str, d) -> None:
    with open(path, "w") as fh:
        json.dump(d, fh, indent=1, sort_keys=True)
        fh.write("\n")


def read_wav(path: str) -> tuple:
    with wave.open(path, "rb") as w:
        rate, ch, n = w.getframerate(), w.getnchannels(), w.getnframes()
        raw = w.readframes(n)
    a = array.array("h")
    a.frombytes(raw[: len(raw) // 2 * 2])
    if sys.byteorder != "little":
        a.byteswap()
    return [v / 32768.0 for v in a[::ch]], rate


def write_wav(path: str, x: list, rate: int) -> None:
    a = array.array("h", (max(-32767, min(32767, int(round(v * 32767)))) for v in x))
    if sys.byteorder != "little":
        a.byteswap()
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(a.tobytes())


def pcm_to_mono(raw: bytes, rate: int, seconds: float) -> list:
    """The API's PCM comes back interleaved stereo; tell by its length against the length asked for."""
    a = array.array("h")
    a.frombytes(raw[: len(raw) // 2 * 2])
    if sys.byteorder != "little":
        a.byteswap()
    stereo = abs(len(a) / rate - 2 * seconds) < abs(len(a) / rate - seconds)
    if stereo:
        a = a[: len(a) // 2 * 2]
        return [(a[i] + a[i + 1]) * 0.5 / 32768.0 for i in range(0, len(a), 2)]
    return [v / 32768.0 for v in a]


def take_numbers(name: str) -> list:
    meta = load_json(META, {})
    return sorted(int(k) for k in meta.get(name, {}) if os.path.exists(os.path.join(SRC, "%s.%s.wav" % (name, k))))


def migrate() -> None:
    """The first pass kept one raw take per sound as src/<name>.pcm + .json: make it take 0."""
    meta = load_json(META, {})
    moved = 0
    for name in SOUNDS:
        pcm = os.path.join(SRC, name + ".pcm")
        js = os.path.join(SRC, name + ".json")
        if not os.path.exists(pcm):
            continue
        m = load_json(js, {})
        x = pcm_to_mono(open(pcm, "rb").read(), int(m.get("rate", 44100)), float(m.get("seconds", 1.0)))
        write_wav(os.path.join(SRC, name + ".0.wav"), x, int(m.get("rate", 44100)))
        meta.setdefault(name, {})["0"] = {"rate": m.get("rate", 44100), "seconds": m.get("seconds"), "cost": m.get("cost"),
                                          "text": "(first pass: one take, judged by numbers only)", "inf": 0.5}
        os.remove(pcm)
        if os.path.exists(js):
            os.remove(js)
        moved += 1
    if moved:
        save_json(META, meta)
        print("MIGRATED %d first-pass takes to take 0" % moved)


# ---------------------------------------------------------------- prep and numbers

def loud_rms(x: list, rate: int) -> float:
    """RMS dBFS of the loud part: the 20 ms windows within 20 dB of the loudest one."""
    w = max(1, int(rate * 0.02))
    wins = [math.sqrt(sum(v * v for v in x[i:i + w]) / len(x[i:i + w])) for i in range(0, len(x), w) if x[i:i + w]]
    top = max(wins) if wins else 0.0
    keep = [r for r in wins if r > top * 0.1]
    if not keep:
        return -120.0
    return 20 * math.log10(max(1e-9, math.sqrt(sum(r * r for r in keep) / len(keep))))


def envelope(x: list, rate: int, ms: float) -> list:
    w = max(1, int(rate * ms / 1000))
    return [math.sqrt(sum(v * v for v in x[i:i + w]) / len(x[i:i + w])) for i in range(0, len(x), w) if x[i:i + w]]


def db(v: float) -> float:
    return 20 * math.log10(max(v, 1e-9))


def prep_signal(name: str, x: list, rate: int) -> tuple:
    """(the finished sound, facts about the cut): trimmed, cut to max with a fade, levelled."""
    s = SOUNDS[name]
    info = {"clip": sum(1 for v in x if abs(v) >= 0.998)}
    peak = max((abs(v) for v in x), default=0.0)
    if peak < 1e-4:
        return None, {"error": "silent take"}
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
        info["lead_ms"] = 0.0
        info["cut_db"] = -60.0
    else:
        th = peak * 10 ** (-36 / 20)
        start = next((i for i, v in enumerate(x) if abs(v) > th), 0)
        info["lead_ms"] = start / rate * 1000
        x = x[max(0, start - int(rate * 0.002)):]
        end = len(x)
        while end > 0 and abs(x[end - 1]) < th:
            end -= 1
        x = x[: min(end + int(rate * 0.03), int(rate * float(s["max"])))]
        if s.get("decay"):
            # shaped into a click: dies away exponentially (time constant "decay" s) from its loudest moment
            ipk = max(range(len(x)), key=lambda i: abs(x[i]))
            for i in range(ipk, len(x)):
                x[i] *= math.exp(-(i - ipk) / (rate * float(s["decay"])))
        # a short fade, or for a long sound (a crowd still cheering when "max" cuts it) a fifth of it, up to 0.6 s
        fade = min(len(x), int(rate * (0.04 if len(x) < rate else min(0.6, 0.2 * len(x) / rate))))
        # how loud it still is where the fade starts (a one-shot should have died away by then)
        w = int(rate * 0.02)
        pre = x[max(0, len(x) - fade - w): max(1, len(x) - fade)]
        top = max(envelope(x, rate, 20), default=1e-9)
        info["cut_db"] = db(math.sqrt(sum(v * v for v in pre) / max(1, len(pre)))) - db(top)
        for i in range(fade):
            x[len(x) - fade + i] *= 1.0 - (i + 1) / fade
        att = min(len(x), int(rate * 0.0015))
        for i in range(att):
            x[i] *= i / att
    lk = loud_rms(x, rate)
    peak = max(abs(v) for v in x)
    gain = min(10 ** ((float(s["lk"]) - lk) / 20), 10 ** (-1 / 20) / peak)
    info["gain_db"] = db(gain)
    return [v * gain for v in x], info


def measure(name: str, x: list, rate: int, info: dict) -> dict:
    """The numbers the score is made of (see the module doc)."""
    n = len(x)
    e2 = envelope(x, rate, 2)
    top2 = max(e2)
    atk = next(i for i, v in enumerate(e2) if v >= top2 * 0.5) * 2.0
    e10 = [db(v) for v in envelope(x, rate, 10)]
    top = max(e10)
    ipk = e10.index(top)
    last = max((i for i, v in enumerate(e10) if v > top - 30), default=ipk)
    ring = (last - ipk) * 0.01
    hits, armed, run = 0, True, -999.0
    for v in e10:
        if armed and v >= top - 10:
            hits, armed, run = hits + 1, False, v
        elif not armed:
            run = max(run, v)
            if v <= run - 9:
                armed = True
    sx = sum(v * v for v in x) or 1e-12
    sd = sum((x[i] - x[i - 1]) ** 2 for i in range(1, n))
    bright = rate / (2 * math.pi) * math.sqrt(sd / sx)
    a = 1 - math.exp(-2 * math.pi * 150 / rate)
    y1 = y2 = 0.0
    sl = 0.0
    for v in x:
        y1 += a * (v - y1)
        y2 += a * (y1 - y2)
        sl += y2 * y2
    low = sl / sx
    steady = 0.0
    if SOUNDS[name].get("loop"):
        e = [db(v) for v in envelope(x, rate, 50)]
        mu = sum(e) / len(e)
        steady = math.sqrt(sum((v - mu) ** 2 for v in e) / len(e))
    return {"len": round(n / rate, 3), "atk_ms": round(atk, 1), "ring_s": round(ring, 2), "hits": hits, "bright": round(bright),
            "low": round(low, 3), "loud": round(loud_rms(x, rate), 1), "peak": round(db(max(abs(v) for v in x)), 1),
            "cut_db": round(info.get("cut_db", -60.0), 1), "lead_ms": round(info.get("lead_ms", 0.0)), "clip": info.get("clip", 0),
            "gain_db": round(info.get("gain_db", 0.0), 1), "steady_db": round(steady, 1)}


def score(name: str, m: dict) -> tuple:
    """(penalty, why): lower is better."""
    s = SOUNDS[name]
    t = dict(KINDS[s["kind"]])
    for k in ("atk", "hits", "ring", "br", "low"):
        if k in s:
            t[k] = s[k]
    pen, why = 0.0, []

    def add(p: float, w: str) -> None:
        nonlocal pen
        if p > 0.05:
            pen += p
            why.append("%s %.1f" % (w, p))
    if "atk" in t:
        add(min(6.0, 2.0 * max(0.0, m["atk_ms"] - t["atk"]) / t["atk"]), "slow attack")
    if "ring" in t:
        add(min(6.0, 2.0 * max(0.0, m["ring_s"] - t["ring"]) / t["ring"]), "long ring")
    if "hits" in t:
        add(min(6.0, 2.0 * max(0, m["hits"] - t["hits"])), "extra hits")
    if "br" in t:
        lo, hi = t["br"]
        b = max(1.0, m["bright"])
        add(3.0 * (max(0.0, math.log2(lo / b)) + max(0.0, math.log2(b / hi))), "dull" if b < lo else "harsh")
    if "low" in t:
        lo, hi = t["low"]
        add(8.0 * (max(0.0, lo - m["low"]) + max(0.0, m["low"] - hi)), "low end")
    if not s.get("loop"):
        add(max(0.0, (m["cut_db"] + 14.0) / 4.0), "cut off")
    if m["clip"] > 3:
        add(min(3.0, 0.5 + m["clip"] / 200.0), "clipped")
    add(max(0.0, (float(s["lk"]) - m["loud"] - 1.5) * 0.5), "spiky (can't reach its loudness)")
    if m["gain_db"] > 30:
        add(1.0, "near-silent take")
    if s.get("loop"):
        add(m["steady_db"] / 2.0, "unsteady")
    return round(pen, 2), why


def prep_take(name: str, k: int, scores: dict) -> None:
    x, rate = read_wav(os.path.join(SRC, "%s.%d.wav" % (name, k)))
    y, info = prep_signal(name, x, rate)
    if y is None:
        scores.setdefault(name, {})[str(k)] = {"error": info["error"], "score": 99.0, "why": ["silent"]}
        return
    write_wav(os.path.join(TAKES, "%s.%d.wav" % (name, k)), y, rate)
    m = measure(name, y, rate, info)
    m["score"], m["why"] = score(name, m)
    scores.setdefault(name, {})[str(k)] = m


def prep_all(names: list) -> None:
    os.makedirs(TAKES, exist_ok=True)
    if not os.path.exists(os.path.join(TAKES, ".gdignore")):
        open(os.path.join(TAKES, ".gdignore"), "w").close()   # Godot must not import the audition takes
    scores = load_json(SCORES, {})
    for n in names:
        for k in take_numbers(n):
            prep_take(n, k, scores)
    save_json(SCORES, scores)


# ---------------------------------------------------------------- picks

def auto_pick(name: str, scores: dict) -> list:
    """The best new take, then (for a sound that rotates) the next best that are close and sound alike. New: take 1
    and up, only those from the current prompt when there are any (a rewritten prompt replaces the old takes)."""
    sc = {int(k): v for k, v in scores.get(name, {}).items() if "error" not in v}
    meta = load_json(META, {}).get(name, {})
    new = [k for k in sc if k > 0]
    new = sorted([k for k in new if meta.get(str(k), {}).get("text") == SOUNDS[name]["text"]] or new,
                 key=lambda k: (sc[k]["score"], k))
    if not new:
        return [0] if 0 in sc else []
    main = new[0]
    out = [main]
    m = sc[main]
    for k in new[1:]:
        if len(out) >= int(SOUNDS[name].get("vars", 1)):
            break
        o = sc[k]
        if o["score"] <= m["score"] + 2.5 and 0.62 <= o["bright"] / max(1, m["bright"]) <= 1.6 \
                and abs(o["low"] - m["low"]) <= 0.2 and abs(o["hits"] - m["hits"]) <= 1:
            out.append(k)
    return out


def apply_picks(picks: dict) -> None:
    """Copies the picked takes into the files the game plays: <name>.wav, then <name>-2.wav ... <name>-6.wav, and
    removes the ones past them (with their .import); a sound picked none ([]) loses <name>.wav too."""
    for name in SOUNDS:
        ks = picks.get(name, [])
        for i, k in enumerate(ks):
            src = os.path.join(TAKES, "%s.%d.wav" % (name, k))
            dst = os.path.join(DIR, name + (".wav" if i == 0 else "-%d.wav" % (i + 1)))
            shutil.copyfile(src, dst)
        for i in range(len(ks) if name in picks else max(1, len(ks)), MAX_VARS + 3):
            stale = os.path.join(DIR, name + (".wav" if i == 0 else "-%d.wav" % (i + 1)))
            for f in (stale, stale + ".import"):
                if os.path.exists(f):
                    os.remove(f)


def parse_picks(arg: str) -> dict:
    """skrrt:3,1,rim:2 -> {"skrrt": [3, 1], "rim": [2]}; contest:none -> {"contest": []}"""
    out, cur = {}, None
    for tok in [t.strip() for t in arg.split(",") if t.strip()]:
        if ":" in tok:
            cur, k = tok.split(":", 1)
            if cur not in SOUNDS:
                sys.exit("unknown sound %r" % cur)
            out[cur] = [] if k.strip().lower() == "none" else [int(k)]
        elif cur is not None:
            if not out[cur]:
                sys.exit("%s:none takes no other takes" % cur)
            out[cur].append(int(tok))
        else:
            sys.exit("--pick wants name:take, e.g. --pick=skrrt:3")
    return out


# ---------------------------------------------------------------- the audition page

def _take(name: str, k: int, meta: dict, scores: dict, pk: list, cmd: bool) -> str:
    """One take's play button (and with cmd, under it the command that picks it)."""
    m = scores.get(name, {}).get(str(k), {})
    if "error" in m:
        return ""
    cls = "main" if pk[:1] == [k] else ("var" if k in pk else "")
    tag = "PLAYING" if cls == "main" else ("IN ROTATION" if cls == "var" else ("first pass" if k == 0 else ""))
    tip = "%s&#10;score %s (lower is better)%s&#10;%.2f s, attack %s ms, ring %s s, %s hit(s), brightness %s Hz, low end %d%%" % (
        html.escape(meta.get(name, {}).get(str(k), {}).get("text", "")), m.get("score"),
        ("&#10;" + html.escape(", ".join(m.get("why", [])))) if m.get("why") else "", m.get("len", 0),
        m.get("atk_ms"), m.get("ring_s"), m.get("hits"), m.get("bright"), round(100 * m.get("low", 0)))
    b = ('<button class="take %s" data-src="../assets/audio/sfx/takes/%s.%d.wav" title="%s"><b>take %d</b>'
         '<small>%s</small><i>%s</i></button>' % (cls, name, k, tip, k, tag or "&nbsp;", "score %s" % m.get("score")))
    if not cmd:
        return b
    return '<div class="card">%s<code class="cmd" title="click to copy">python tools/make_sfx.py --pick=%s:%d</code></div>' % (b, name, k)


def board() -> None:
    """docs/sound_board.html: this pass's sounds (NEW) first, every take side by side in take order with the command
    that picks it (the current prompt's takes, then any from an earlier prompt), then every other sound."""
    meta = load_json(META, {})
    scores = load_json(SCORES, {})
    picks = load_json(PICKS, {})
    fresh, rows = [], []
    for name, s in SOUNDS.items():
        ks = take_numbers(name)
        pk = picks.get(name, [])
        now = ",".join(str(k) for k in pk) or ("none (plays nothing)" if name in picks else "?")
        if name in NEW:
            cur = [k for k in ks if meta.get(name, {}).get(str(k), {}).get("text") == s["text"]]
            old = [k for k in ks if k not in cur]
            cells = "".join(_take(name, k, meta, scores, pk, True) for k in cur)
            if old:
                cells += ('<div class="older"><span>earlier prompt</span>%s</div>'
                          % "".join(_take(name, k, meta, scores, pk, True) for k in old))
            rot = (" (plays in turn with %d more)" % (len(pk) - 1)) if len(pk) > 1 else ""
            fresh.append('<tr id="%s"><td class="name"><b>%s</b><small>%s</small><code>now: --pick=%s:%s%s</code></td>'
                         '<td><div class="cards">%s</div></td></tr>' % (name, name, html.escape(s["when"]), name, now, rot, cells))
            continue
        cells = [_take(name, k, meta, scores, pk, False)
                 for k in sorted(ks, key=lambda k: (k not in pk, pk.index(k) if k in pk else 0, k))]
        rows.append('<tr id="%s"><td class="name"><b>%s</b><small>%s</small><code>--pick=%s:%s</code></td><td>%s</td></tr>' % (
            name, name, html.escape(s["when"]), name, now, "".join(cells)))
    page = """<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><title>Slampipe sound board</title>
<style>
body { font: 14px/1.4 system-ui, sans-serif; margin: 24px; color: #1d2330; background: #f4f5f8; }
h1 { font-size: 20px; margin: 0 0 4px; }
h2 { font-size: 17px; margin: 26px 0 4px; }
p { margin: 4px 0 14px; color: #4a5263; max-width: 980px; }
table { border-collapse: collapse; width: 100%%; }
td { padding: 8px 10px; border-top: 1px solid #dde1ea; vertical-align: top; }
td.name { width: 260px; }
td.name b { font-size: 15px; display: block; }
td.name small { display: block; color: #5a6275; }
td.name code { display: block; margin-top: 3px; font-size: 11px; color: #8a90a0; }
button.take { display: inline-flex; flex-direction: column; align-items: flex-start; min-width: 104px; margin: 0 6px 6px 0;
  padding: 6px 10px; border: 1px solid #c8cedb; border-radius: 6px; background: #fff; cursor: pointer; text-align: left; }
button.take:hover { border-color: #5878c8; }
button.take b { font-size: 14px; }
button.take b::before { content: "\\25B6  "; color: #5878c8; }
button.take small { font-size: 10px; letter-spacing: .04em; color: #8a90a0; }
button.take i { font-style: normal; font-size: 11px; color: #8a90a0; }
button.main { background: #e3f4e6; border-color: #3c9a52; }
button.main small { color: #2c7a40; font-weight: 600; }
button.var { background: #eef6ef; border-color: #8cc79a; }
button.var small { color: #3c8a50; }
button.playing { outline: 2px solid #5878c8; }
.cards { display: flex; flex-wrap: wrap; align-items: flex-start; }
.card { display: inline-flex; flex-direction: column; margin: 0 8px 8px 0; }
.card button.take { width: 100%%; margin: 0 0 3px; box-sizing: border-box; }
code.cmd { font-size: 10.5px; color: #4a5263; background: #fff; border: 1px dashed #c8cedb; border-radius: 4px; padding: 2px 5px;
  cursor: copy; user-select: all; white-space: nowrap; }
code.cmd.copied { border-color: #3c9a52; color: #2c7a40; }
.older { display: flex; flex-wrap: wrap; align-items: flex-start; width: 100%%; margin-top: 4px; padding-top: 6px;
  border-top: 1px dotted #dde1ea; opacity: .75; }
.older > span { width: 100%%; font-size: 11px; color: #8a90a0; margin-bottom: 4px; }
.key { display: inline-block; padding: 1px 6px; border-radius: 4px; font-size: 12px; }
</style></head><body>
<h1>Slampipe sound board</h1>
<p>Click a take to hear it (each one trimmed and levelled the way the game plays it). Green is what the game plays now:
<span class="key" style="background:#e3f4e6">PLAYING</span> is the main take, <span class="key" style="background:#eef6ef">IN
ROTATION</span> takes are swapped in turn with it (with a small pitch and volume change) for the sounds that repeat a
lot. Take 0 is the old first-pass sound. Hover a take for its prompt and numbers.</p>
<p>To swap one in, say for example "steal: take 3" (or run <code>python tools/make_sfx.py --pick=steal:3</code>;
<code>--pick=steal:3,1</code> sets the rotation too, up to six takes). <code>--pick=contest:none</code> plays
nothing for that sound; its takes stay here to pick again. Nothing new is generated for a swap.</p>
<h2>New sounds: five takes each, pick the one you like</h2>
<p>Each take is in order, with the command that makes it the one the game plays under it (click the command to copy
it). The green one is your pick, or the pick by the numbers, so the game has one now. For a sound that plays in turn
(lunge, steal, hold) the take you pick leads and the rest of its rotation stays. Where the first prompt came out poorly
there is a second set of five from a better prompt, with the first set under it. slam is new again: five takes of two
metal fists slamming the floor, the old ground pounds under them. The four play calls are the chirps for a set play
called with 1-4 or the d-pad, heard by the caller's team.</p>
<table>
%s
</table>
<h2>Every other sound</h2>
<table>
%s
</table>
<script>
let cur = null, btn = null;
document.querySelectorAll("button.take").forEach(b => b.addEventListener("click", () => {
  if (cur) { cur.pause(); }
  if (btn) { btn.classList.remove("playing"); }
  cur = new Audio(b.dataset.src); btn = b; b.classList.add("playing");
  cur.addEventListener("ended", () => b.classList.remove("playing"));
  cur.play();
}));
document.querySelectorAll("code.cmd").forEach(c => c.addEventListener("click", () => {
  const done = () => { c.classList.add("copied"); setTimeout(() => c.classList.remove("copied"), 900); };
  if (navigator.clipboard) { navigator.clipboard.writeText(c.textContent).then(done, () => {}); }
}));
</script>
</body></html>
""" % ("\n".join(fresh), "\n".join(rows))
    os.makedirs(os.path.dirname(BOARD), exist_ok=True)
    with open(BOARD, "w", encoding="utf-8") as fh:
        fh.write(page)


# ---------------------------------------------------------------- paid takes

def make_takes(jobs: list) -> None:
    """jobs: [name, ...] (a name once per take wanted). Stops at the first refusal."""
    before = credits()
    print("CREDITS before: used %d of %d (%d left)" % (before[0], before[1], before[1] - before[0]))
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
    results = [(first, data, cost)]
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

    with ThreadPoolExecutor(max_workers=4) as pool:
        results += list(pool.map(work, jobs[1:]))
    meta = load_json(META, {})
    spent = 0
    for name, data, cost in results:
        if data is None:
            print("SFX %-12s FAILED: %s" % (name, cost))
            continue
        s = SOUNDS[name]
        k = max([int(x) for x in meta.get(name, {})] + [0]) + 1
        secs = max(0.5, float(s["s"]))
        write_wav(os.path.join(SRC, "%s.%d.wav" % (name, k)), pcm_to_mono(data, rate, secs), rate)
        meta.setdefault(name, {})[str(k)] = {"rate": rate, "seconds": secs, "format": fmt, "cost": cost, "text": s["text"],
                                             "inf": s.get("inf", 0.5)}
        if str(cost).isdigit():
            spent += int(cost)
        print("SFX %-12s take %d  cost %s" % (name, k, cost))
    save_json(META, meta)
    after = credits()
    print("CREDITS after: used %d of %d (%d left)" % (after[0], after[1], after[1] - after[0]))
    print("CREDITS spent this run: %d by the account's count, %d by the responses' cost headers" % (after[0] - before[0], spent))
    if stop["why"]:
        print("SFX STOPPED: a call was refused: %s" % stop["why"])


def main() -> None:
    os.makedirs(SRC, exist_ok=True)
    if not os.path.exists(os.path.join(SRC, ".gdignore")):
        open(os.path.join(SRC, ".gdignore"), "w").close()   # Godot must not import the raw takes
    migrate()
    only, takes, paid, auto, pick, prep_only, board_only = [], None, False, None, {}, False, False
    for a in sys.argv[1:]:
        if a.startswith("--only="):
            only = [x for x in a.split("=", 1)[1].split(",") if x]
            paid = True
        elif a == "--all":
            only = list(SOUNDS)
            paid = True
        elif a.startswith("--takes="):
            takes = int(a.split("=", 1)[1])
        elif a == "--auto":
            auto = list(SOUNDS)
        elif a.startswith("--auto="):
            auto = [x for x in a.split("=", 1)[1].split(",") if x]
        elif a.startswith("--pick="):
            pick.update(parse_picks(a.split("=", 1)[1]))
        elif a == "--prep":
            prep_only = True
        elif a == "--board":
            board_only = True
        elif a == "--list":
            for n, s in SOUNDS.items():
                print("%-12s %4.1f s  inf %.2f  x%d  %s" % (n, float(s["s"]), s["inf"], s["takes"], s["text"][:90]))
            print("%d sounds, %d takes in a full run" % (len(SOUNDS), sum(s["takes"] for s in SOUNDS.values())))
            return
        elif a == "--credits":
            used, limit = credits()
            print("CREDITS used %d of %d (%d left)" % (used, limit, limit - used))
            return
        else:
            sys.exit("unknown argument %r (see the top of tools/make_sfx.py)" % a)
    for n in only + (auto or []):
        if n not in SOUNDS:
            sys.exit("unknown sound %r" % n)
    picks = load_json(PICKS, {})
    if paid:
        jobs = [n for n in only for _ in range(takes or int(SOUNDS[n]["takes"]))]
        make_takes(jobs)
        prep_all(only)
        auto = sorted(set((auto or []) + only), key=list(SOUNDS).index)
    elif prep_only:
        prep_all(list(SOUNDS))
    scores = load_json(SCORES, {})
    for n in auto or []:
        picks[n] = auto_pick(n, scores)
        print("PICK %-12s %s" % (n, picks[n]))
    for n, ks in pick.items():
        have = take_numbers(n)
        for k in ks:
            if k not in have:
                sys.exit("%s has no take %d (it has %s)" % (n, k, have))
        if len(ks) > MAX_VARS:
            sys.exit("%s: %d takes picked, the game rotates at most %d" % (n, len(ks), MAX_VARS))
        if len(ks) == 1:   # one take named: it leads, the rest of the rotation stays
            ks = ks + [k for k in picks.get(n, []) if k != ks[0]][: int(SOUNDS[n].get("vars", 1)) - 1]
        picks[n] = ks
        print("PICK %-12s %s" % (n, ks or "none (plays nothing)"))
    for n in SOUNDS:
        if n not in picks and take_numbers(n):   # never picked yet; [] is picked none and stays
            picks[n] = [take_numbers(n)[0]]
    save_json(PICKS, picks)
    if paid or prep_only or auto or pick:
        apply_picks(picks)
    board()
    if board_only or pick or auto or paid or prep_only:
        print("BOARD %s" % os.path.relpath(BOARD, ROOT))


if __name__ == "__main__":
    main()

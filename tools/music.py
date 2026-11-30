# Musica di Pixelish, sintetizzata qui (niente campioni): chiptune luminosa con pad moderni.
# Ogni livello ha 6 strati (stem) da 16 battute in loop, suonati insieme e mixati dal gioco in tempo reale:
#   kick (cassa + battimani), hats (charleston e percussioni), bass, chords (pad), arp, lead.
# uv run --with numpy --with scipy python tools/music.py   ->  assets/audio/<livello>_<strato>.ogg
import os
import subprocess
import wave
import numpy as np
from scipy.signal import lfilter

SR = 32000
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "audio")
TMP = os.path.join(os.path.dirname(__file__), "..", "build", "audio")

NOTE = {"C": 0, "C#": 1, "Db": 1, "D": 2, "D#": 3, "Eb": 3, "E": 4, "F": 5, "F#": 6, "Gb": 6, "G": 7, "G#": 8,
        "Ab": 8, "A": 9, "A#": 10, "Bb": 10, "B": 11}
QUAL = {"": [0, 4, 7], "m": [0, 3, 7], "7": [0, 4, 7, 10], "m7": [0, 3, 7, 10], "maj7": [0, 4, 7, 11],
        "sus": [0, 5, 7], "add9": [0, 4, 7, 14]}


def chord(name):
    """'Am7' -> (root midi in ottava 3, intervalli)"""
    r = name[:2] if len(name) > 1 and name[1] in "#b" else name[:1]
    return 48 + NOTE[r], QUAL[name[len(r):]]


def mhz(m):
    return 440.0 * 2 ** ((m - 69) / 12)


# --- Oscillatori (additivi, senza aliasing) -----------------------------------------------------------------
def osc(kind, f, n, duty=0.5, phase=0.0):
    t = np.arange(n) / SR
    out = np.zeros(n)
    hmax = int(min(40, (SR * 0.45) / f))
    if kind == "sin":
        return np.sin(2 * np.pi * f * t + phase)
    for h in range(1, hmax + 1):
        if kind == "saw":
            a = 1.0 / h
        elif kind == "tri":
            if h % 2 == 0:
                continue
            a = (1.0 / (h * h)) * (1 if (h // 2) % 2 == 0 else -1)
        elif kind == "pulse":  # onda a impulsi con duty
            a = 2 * np.sin(np.pi * h * duty) / (np.pi * h)
        else:
            a = 0
        out += a * np.sin(2 * np.pi * f * h * t + phase * h)
    return out


def adsr(n, a=0.005, d=0.1, s=0.6, r=0.05):
    t = np.arange(n) / SR
    dur = n / SR
    e = np.where(t < a, t / max(a, 1e-5), s + (1 - s) * np.exp(-(t - a) / max(d, 1e-5)))
    rel = np.clip((dur - t) / max(r, 1e-5), 0, 1)
    return e * rel


def lp_fast(x, cutoff):
    """filtro passa basso a un polo, due passate (12 dB/ott)"""
    a = 1 - np.exp(-2 * np.pi * cutoff / SR)
    for _ in range(2):
        x = lfilter([a], [1, -(1 - a)], x)
    return x


def hp_fast(x, cutoff):
    return x - lp_fast(x, cutoff)


rng = np.random.default_rng(11)


def noise(n):
    return rng.uniform(-1, 1, n)


# --- Strumenti ---------------------------------------------------------------------------------------------
def kick(n_len=0.32):
    n = int(n_len * SR)
    t = np.arange(n) / SR
    f = 48 + 110 * np.exp(-t * 32)
    ph = 2 * np.pi * np.cumsum(f) / SR
    body = np.sin(ph) * np.exp(-t * 7)
    click = noise(n) * np.exp(-t * 300) * 0.3
    return np.tanh((body + click) * 1.6) * 0.9


def clap():
    n = int(0.25 * SR)
    t = np.arange(n) / SR
    e = np.zeros(n)
    for k, off in enumerate([0, 0.011, 0.022]):
        tt = t - off
        e += np.where(tt >= 0, np.exp(-np.clip(tt, 0, None) * (90 if k < 2 else 22)), 0)
    x = hp_fast(noise(n), 900) * e
    return lp_fast(x, 7000) * 0.6


def hat(open_=False):
    n = int((0.22 if open_ else 0.05) * SR)
    t = np.arange(n) / SR
    x = hp_fast(noise(n), 7000)
    return x * np.exp(-t * (14 if open_ else 80)) * (0.35 if open_ else 0.3)


def shaker():
    n = int(0.08 * SR)
    t = np.arange(n) / SR
    return hp_fast(noise(n), 4500) * np.minimum(1, t * 120) * np.exp(-t * 45) * 0.18


def snare():
    n = int(0.18 * SR)
    t = np.arange(n) / SR
    tone = np.sin(2 * np.pi * 190 * t) * np.exp(-t * 30) * 0.5
    nz = hp_fast(noise(n), 1500) * np.exp(-t * 22) * 0.55
    return tone + nz


def bass_note(m, dur):
    n = int(dur * SR)
    f = mhz(m)
    x = osc("pulse", f, n, 0.5) * 0.55 + osc("tri", f, n) * 0.7 + osc("sin", f / 2, n) * 0.35
    x = lp_fast(x, 900)
    return x * adsr(n, 0.004, 0.12, 0.55, 0.03) * 0.55


def pad_chord(notes, dur):
    n = int(dur * SR)
    x = np.zeros(n)
    for m in notes:
        f = mhz(m)
        for det in (-0.12, 0.0, 0.12):
            x += osc("saw", f * 2 ** (det / 12), n, phase=rng.random() * 6.28) * 0.18
    x = lp_fast(x, 2400)
    return x * adsr(n, 0.03, 0.4, 0.75, 0.08) * 0.42


def arp_note(m, dur):
    n = int(dur * SR)
    x = osc("pulse", mhz(m), n, 0.125)
    return x * adsr(n, 0.002, 0.07, 0.15, 0.02) * 0.22


def lead_note(m, dur, duty=0.25):
    n = int(dur * SR)
    t = np.arange(n) / SR
    f = mhz(m)
    vib = 1 + 0.008 * np.sin(2 * np.pi * 5.5 * t) * np.clip((t - 0.12) * 4, 0, 1)
    ph = 2 * np.pi * f * np.cumsum(vib) / SR
    x = np.zeros(n)
    hmax = int(min(30, (SR * 0.45) / f))
    for h in range(1, hmax + 1):
        x += 2 * np.sin(np.pi * h * duty) / (np.pi * h) * np.sin(ph * h)
    return x * adsr(n, 0.006, 0.18, 0.7, 0.04) * 0.3


def place(buf, x, at):
    i = int(round(at * SR))
    if i >= len(buf):
        return
    m = min(len(x), len(buf) - i)
    buf[i:i + m] += x[:m]


def echo(x, delay, fb=0.35, mix=0.3):
    d = int(delay * SR)
    y = x.copy()
    for k in range(1, 5):
        g = mix * fb ** (k - 1)
        y[d * k:] += x[:-d * k] * g if d * k < len(x) else 0
    return y


# --- Melodia ----------------------------------------------------------------------------------------------
MAJOR = [0, 2, 4, 5, 7, 9, 11]
MINOR = [0, 2, 3, 5, 7, 8, 10]


def scale_notes(tonic, mode, lo, hi):
    sc = MAJOR if mode == "major" else MINOR
    return [m for m in range(lo, hi + 1) if (m - tonic) % 12 in sc]


def make_melody(spec, rs):
    """Lista di (battuta, sedicesimo, durata in sedicesimi, midi) per 16 battute, frase A A' B A''."""
    tonic, mode = spec["tonic"], spec["mode"]
    pool = scale_notes(tonic, mode, 67, 86)
    rhythms = [
        [0, 3, 6, 8, 10, 12],
        [0, 2, 4, 7, 10, 12, 14],
        [0, 3, 6, 10, 12],
        [0, 4, 6, 8, 11, 14],
        [2, 4, 6, 8, 10, 12, 14],
    ]
    motif = [rhythms[rs.integers(len(rhythms))] for _ in range(2)]
    contour = [int(rs.integers(-2, 3)) for _ in range(16)]
    out = []
    prev = pool[len(pool) // 2]
    for bar in range(16):
        root, iv = chord(spec["chords"][bar])
        tones = [m for m in pool if (m - root) % 12 in [i % 12 for i in iv]]
        sec = bar // 4
        rhythm = motif[bar % 2] if sec != 2 else rhythms[(bar + 2) % len(rhythms)]
        if bar % 4 == 3:  # fine frase: nota lunga
            rhythm = [0, 4, 8]
        for j, s in enumerate(rhythm):
            nxt = rhythm[j + 1] if j + 1 < len(rhythm) else 16
            dur = nxt - s
            if bar % 4 == 3 and j == len(rhythm) - 1:
                dur = 8
            on_beat = s % 4 == 0
            cands = tones if on_beat or rs.random() < 0.55 else pool
            step = contour[(bar * 3 + j) % 16]
            target = prev + step * 2
            if sec == 2:
                target += 3
            m = min(cands, key=lambda c: abs(c - target) + rs.random() * 1.5)
            if bar == 15 and j == len(rhythm) - 1:
                m = min([p for p in pool if (p - tonic) % 12 == 0], key=lambda c: abs(c - prev))
            out.append((bar, s, max(1, dur - (0 if dur <= 2 else 1)), m))
            prev = m
    return out


# --- Brani ------------------------------------------------------------------------------------------------
LEVELS = {
    "pop": {"bpm": 128, "tonic": 60, "mode": "major", "seed": 3,
            "chords": ["C", "G", "Am", "F", "C", "G", "F", "G", "Am", "F", "C", "G", "F", "G", "C", "C"]},
    "gelato": {"bpm": 140, "tonic": 57, "mode": "minor", "seed": 8,
               "chords": ["Am", "F", "C", "G", "Am", "F", "C", "E", "Dm", "Am", "F", "G", "Dm", "F", "E", "E"]},
    "turbo": {"bpm": 160, "tonic": 62, "mode": "major", "seed": 21,
              "chords": ["D", "A", "Bm", "G", "D", "A", "G", "A", "Em", "G", "D", "A", "Bm", "G", "A", "D"]},
}
BARS = 16


def render(name, spec):
    bpm = spec["bpm"]
    beat = 60.0 / bpm
    s16 = beat / 4
    bar = beat * 4
    total = bar * BARS
    n = int(round(total * SR))
    tail = int(2.0 * SR)
    rs = np.random.default_rng(spec["seed"])
    st = {k: np.zeros(n + tail) for k in ["kick", "hats", "bass", "chords", "arp", "lead"]}

    # pompa del sidechain (per bass, chords, arp)
    t = np.arange(n + tail) / SR
    ph = (t % beat) / beat
    pump = 0.35 + 0.65 * np.clip(ph * 3.2, 0, 1) ** 0.7

    for b in range(BARS):
        t0 = b * bar
        root, iv = chord(spec["chords"][b])
        fill = b % 8 == 7
        # cassa dritta + battimani su 2 e 4
        for k in range(4):
            if not (fill and k == 3 and b % 16 == 15):
                place(st["kick"], kick(), t0 + k * beat)
            if k in (1, 3):
                place(st["kick"], clap(), t0 + k * beat)
        if fill:  # rullata di rullante sull'ultimo movimento
            for j in range(8):
                place(st["kick"], snare() * (0.35 + j * 0.08), t0 + 3 * beat + j * s16 / 2)
        # charleston: aperto sul levare, chiusi in sedicesimi, shaker
        for j in range(16):
            at = t0 + j * s16
            if j % 4 == 2:
                place(st["hats"], hat(True), at)
            else:
                place(st["hats"], hat() * (1.0 if j % 2 == 0 else 0.55), at)
            if j % 2 == 1:
                place(st["hats"], shaker(), at + s16 * 0.1)
        # basso: ottavi con salto d'ottava
        pat = [0, 0, 12, 0, 0, 12, 0, 7] if spec["mode"] == "major" else [0, 12, 0, 0, 12, 0, 7, 12]
        for j in range(8):
            m = root - 12 + pat[j]
            place(st["bass"], bass_note(m, beat / 2 * 0.95), t0 + j * beat / 2)
        # pad: accordo intero, voci strette attorno al Do4
        notes = [root + i for i in iv]
        notes = [m + 12 if m < 55 else m for m in notes]
        place(st["chords"], pad_chord(notes, bar), t0)
        # arpeggio in sedicesimi su due ottave, su e giù
        ar = sorted(set([root + 12 + i for i in iv] + [root + 24 + i for i in iv if i < 12]))
        seq = ar + ar[-2:0:-1]
        for j in range(16):
            place(st["arp"], arp_note(seq[(j + b) % len(seq)], s16 * 0.9), t0 + j * s16)

    for (b, s, d, m) in make_melody(spec, rs):
        place(st["lead"], lead_note(m, d * s16 * 0.95), b * bar + s * s16)
        if b >= 8 and b < 12:  # nella parte B una seconda voce un'ottava sotto
            place(st["lead"], lead_note(m - 12, d * s16 * 0.95, 0.5) * 0.45, b * bar + s * s16)

    st["arp"] = echo(st["arp"], beat * 0.75, 0.4, 0.35)
    st["lead"] = echo(st["lead"], beat * 0.75, 0.3, 0.22)
    for k in ("bass", "chords", "arp"):
        st[k] *= pump
    gains = {"kick": 0.9, "hats": 0.7, "bass": 0.85, "chords": 0.6, "arp": 0.55, "lead": 0.7}
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(TMP, exist_ok=True)
    for k, x in st.items():
        y = x[:n].copy()
        y[:tail] += x[n:n + tail]  # la coda rientra all'inizio: loop senza giunte
        y = np.tanh(y * gains[k] * 1.1) * 0.8
        wav = os.path.join(TMP, f"{name}_{k}.wav")
        with wave.open(wav, "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes((np.clip(y, -1, 1) * 32000).astype(np.int16).tobytes())
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "vorbis", "-strict", "-2", "-ac", "2", "-q:a", "3",
                        os.path.join(OUT, f"{name}_{k}.ogg")], check=True)
    # mix di prova completo
    mix = sum(np.tanh(st[k][:n] * gains[k] * 1.1) * 0.8 for k in st) * 0.45
    with wave.open(os.path.join(TMP, f"{name}_mix.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((np.clip(mix, -1, 1) * 32000).astype(np.int16).tobytes())
    print(name, f"{total:.2f}s", "peak mix", round(float(np.abs(mix).max()), 2))


if __name__ == "__main__":
    for name, spec in LEVELS.items():
        render(name, spec)

# Musica di Pixelish, sintetizzata qui (niente campioni): tre classici di pubblico dominio remixati
# (Korobeiniki, Per Elisa, Inno alla gioia), arrangiati a mano.
#
# Ogni brano è lungo esattamente quanto il suo livello e segue le sue sezioni battuta per battuta (le legge da
# scripts/levels.gd): una colonna del livello è un sedicesimo, quindi il salto sul tempo cade sulla cassa.
#   - prima sezione: intro (pad, arpeggio, la cassa che entra);
#   - sezioni con musica 2: strofa (basso che rotola, pluck, il ritornello accennato dalla campanella);
#   - l'ultima battuta prima di una sezione più forte: salita (rullata che accelera, riser di rumore, filtro che si
#     apre, cassa che si ferma sull'ultimo movimento);
#   - sezioni con musica 3: DROP con impatto e piatto (supersaw pieno, basso in levare, ritornello); nel razzo il
#     ritornello raddoppia all'ottava e l'arpeggio sale;
#   - gravità rovesciata con musica 2: ponte (mezzo tempo, campanella un'ottava sopra);
#   - ultima sezione: finale (pad e ritornello che si chiude sulla tonica).
# Il gioco carica il mix (l'arrangiamento è già nel brano) e ci mette il filtro "sott'acqua" in pausa e alla morte;
# gli strati (kick, hats, bass, chords, arp, lead) restano in build/audio per ascoltarli.
#
# uv run --with numpy --with scipy python tools/music.py [livello]   ->  assets/audio/<livello>_mix.ogg
import os
import re
import subprocess
import sys
import wave

import numpy as np
from scipy.signal import fftconvolve, lfilter

SR = 44100
ROOT = os.path.join(os.path.dirname(__file__), "..")
OUT = os.path.join(ROOT, "assets", "audio")
TMP = os.path.join(ROOT, "build", "audio")
STEMS = ["kick", "hats", "bass", "chords", "arp", "lead"]

NOTE = {"C": 0, "C#": 1, "Db": 1, "D": 2, "D#": 3, "Eb": 3, "E": 4, "F": 5, "F#": 6, "Gb": 6, "G": 7, "G#": 8,
        "Ab": 8, "A": 9, "A#": 10, "Bb": 10, "B": 11}
QUAL = {"": [0, 4, 7], "m": [0, 3, 7], "7": [0, 4, 7, 10], "m7": [0, 3, 7, 10], "sus4": [0, 5, 7]}


def n(name):
    """'C5' -> 72"""
    m = re.match(r"([A-G][#b]?)(-?\d)", name)
    return 12 * (int(m.group(2)) + 1) + NOTE[m.group(1)]


def chord(name):
    """'Am' -> (fondamentale nell'ottava 3, intervalli)"""
    r = name[:2] if len(name) > 1 and name[1] in "#b" else name[:1]
    return 48 + NOTE[r], QUAL[name[len(r):]]


def hz(m):
    return 440.0 * 2 ** ((m - 69) / 12)


rng = np.random.default_rng(7)


# --- Le sezioni dei livelli, lette da scripts/levels.gd ------------------------------------------------------
def read_levels():
    src = open(os.path.join(ROOT, "scripts", "levels.gd")).read()
    out = {}
    for lid in ("pop", "gelato", "turbo"):
        block = src[src.index(f'"{lid}": {{'):]
        block = block[:block.index('"coins"')]
        secs = []
        for m in re.finditer(r"\{([^{}]*\"bars\": \[[^\]]*\])\}", block):
            body = m.group(1)
            mode = re.search(r'"mode": "(\w+)"', body).group(1)
            mus = int(re.search(r'"mus": (\d)', body).group(1))
            g = re.search(r'"grav": (-?\d)', body)
            nb = len(re.findall(r'"(\w+)"', body[body.index('"bars"'):])) - 1
            secs.append({"mode": mode, "mus": mus, "grav": int(g.group(1)) if g else 1, "bars": nb})
        end = int(re.search(r'"end_bar": (\d+)', block if '"end_bar"' in block else src[src.index(f'"{lid}": {{'):]).group(1))
        out[lid] = (secs, end)
    return out


# --- Oscillatori e filtri ------------------------------------------------------------------------------------
def _blep(t, dt):
    y = np.zeros_like(t)
    a = t < dt
    x = t[a] / dt[a] if np.ndim(dt) else t[a] / dt
    y[a] = x + x - x * x - 1
    b = t > 1 - (dt if not np.ndim(dt) else dt)
    bb = b if not np.ndim(dt) else b
    x = (t[bb] - 1) / (dt if not np.ndim(dt) else dt[bb])
    y[bb] = x * x + x + x + 1
    return y


def saw(f, nsamp, phase=0.0):
    """dente di sega senza aliasing (polyBLEP); f può essere un array (glide, vibrato)"""
    dt = np.broadcast_to(np.asarray(f, dtype=float) / SR, (nsamp,)).copy()
    ph = (phase + np.cumsum(dt)) % 1.0
    return 2 * ph - 1 - _blep(ph, dt)


def square(f, nsamp, duty=0.5, phase=0.0):
    return 0.5 * (saw(f, nsamp, phase) - saw(f, nsamp, (phase + duty) % 1.0))


def sine(f, nsamp, phase=0.0):
    dt = np.broadcast_to(np.asarray(f, dtype=float) / SR, (nsamp,))
    return np.sin(2 * np.pi * (phase + np.cumsum(dt)))


def env(nsamp, a=0.005, d=0.2, s=0.7, r=0.05):
    t = np.arange(nsamp) / SR
    dur = nsamp / SR
    e = np.where(t < a, t / max(a, 1e-5), s + (1 - s) * np.exp(-(t - a) / max(d, 1e-5)))
    return e * np.clip((dur - t) / max(r, 1e-5), 0, 1)


def lp(x, fc):
    a = 1 - np.exp(-2 * np.pi * min(fc, SR * 0.45) / SR)
    for _ in range(2):
        x = lfilter([a], [1, -(1 - a)], x, axis=-1)
    return x


def hp(x, fc):
    return x - lp(x, fc)


def lp_sweep(x, f0, f1, block=256):
    """passa basso che si apre (o chiude) da f0 a f1 lungo il suono"""
    y = np.zeros_like(x)
    zi = np.zeros((2, 1))
    nb = (len(x) + block - 1) // block
    for i in range(nb):
        fc = f0 * (f1 / f0) ** (i / max(1, nb - 1))
        a = 1 - np.exp(-2 * np.pi * min(fc, SR * 0.45) / SR)
        seg = x[i * block:(i + 1) * block]
        for k in range(2):
            seg, zi[k] = lfilter([a], [1, -(1 - a)], seg, zi=zi[k])
        y[i * block:(i + 1) * block] = seg
    return y


def noise(nsamp):
    return rng.uniform(-1, 1, nsamp)


def st(x, pan=0.0):
    """mono -> stereo con panning (-1 sinistra, 1 destra)"""
    l = np.cos((pan + 1) * np.pi / 4)
    r = np.sin((pan + 1) * np.pi / 4)
    return np.stack([x * l * 1.414, x * r * 1.414])


# --- Strumenti -----------------------------------------------------------------------------------------------
def kick(hard=False):
    nn = int((0.42 if hard else 0.34) * SR)
    t = np.arange(nn) / SR
    f = (52 if hard else 50) + (230 if hard else 160) * np.exp(-t * (26 if hard else 30))
    body = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * (5.5 if hard else 7.5))
    click = hp(noise(nn), 2000) * np.exp(-t * 260) * 0.45
    x = body + click
    x = np.tanh(x * (5.5 if hard else 1.9)) * (0.8 if hard else 0.95)
    if hard:
        x = lp(x, 5200)
    return st(x)


def clap():
    nn = int(0.3 * SR)
    t = np.arange(nn) / SR
    e = np.zeros(nn)
    for k, off in enumerate([0, 0.009, 0.019, 0.028]):
        tt = t - off
        e += np.where(tt >= 0, np.exp(-np.clip(tt, 0, None) * (110 if k < 3 else 18)), 0)
    l = lp(hp(noise(nn), 1000) * e, 8000)
    r = lp(hp(noise(nn), 1000) * e, 8000)
    return np.stack([l, r]) * 0.55


def snare(pitch=1.0):
    nn = int(0.16 * SR)
    t = np.arange(nn) / SR
    tone = np.sin(2 * np.pi * 200 * pitch * t) * np.exp(-t * 28) * 0.5
    nz = hp(noise(nn), 1700 * pitch) * np.exp(-t * 24) * 0.6
    return st(tone + nz)


def hat(open_=False):
    nn = int((0.26 if open_ else 0.045) * SR)
    t = np.arange(nn) / SR
    x = hp(noise(nn), 8000 if open_ else 9000)
    return st(x * np.exp(-t * (11 if open_ else 90)) * (0.32 if open_ else 0.26), 0.25 if open_ else -0.2)


def ride():
    nn = int(0.35 * SR)
    t = np.arange(nn) / SR
    x = hp(noise(nn), 6000) * np.exp(-t * 9) * 0.12
    x += sum(np.sin(2 * np.pi * f * t) for f in (3150, 4870, 6230)) * np.exp(-t * 12) * 0.02
    return st(x, 0.35)


def crash():
    nn = int(2.2 * SR)
    t = np.arange(nn) / SR
    e = np.exp(-t * 2.2)
    return np.stack([hp(noise(nn), 4000) * e, hp(noise(nn), 4000) * e]) * 0.42


def impact():
    """colpo sul primo tempo del drop: boato basso"""
    nn = int(1.4 * SR)
    t = np.arange(nn) / SR
    f = 30 + 70 * np.exp(-t * 6)
    x = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 2.6)
    return st(np.tanh(x * 1.6) * 0.75)


def riser(dur):
    """rumore che sale, più una sega che sale di un'ottava: la salita verso il drop"""
    nn = int(dur * SR)
    t = np.arange(nn) / SR
    e = (t / dur) ** 1.6
    nz = lp_sweep(hp(noise(nn), 400), 600, 12000) * e * 0.55
    f = 220 * 2 ** (2 * t / dur)
    tone = lp(saw(f, nn), 3000) * e * 0.12
    x = nz + tone
    return np.stack([x, np.roll(x, 90)])


def supersaw(m, dur, voices=7, spread=0.22, cutoff=5000, a=0.01, d=0.3, s=0.8, r=0.08, sweep=None):
    nn = int(dur * SR)
    out = np.zeros((2, nn))
    f = hz(m)
    for v in range(voices):
        det = (v / (voices - 1) - 0.5) * 2 * spread if voices > 1 else 0
        x = saw(f * 2 ** (det / 12), nn, rng.random())
        pan = (v / (voices - 1) - 0.5) * 1.6 if voices > 1 else 0
        out += st(x, pan) / voices
    out = lp_sweep(out[0], *sweep) if False else out
    if sweep:
        out = np.stack([lp_sweep(out[0], *sweep), lp_sweep(out[1], *sweep)])
    else:
        out = lp(out, cutoff)
    return out * env(nn, a, d, s, r)


def pluck(m, dur, bright=4000, vol=0.3):
    nn = int(dur * SR)
    t = np.arange(nn) / SR
    x = square(hz(m), nn, 0.3) * 0.6 + saw(hz(m) * 1.003, nn) * 0.4
    x = lp(x, bright) * np.exp(-t * 14)
    return x * env(nn, 0.002, 0.1, 1.0, 0.02) * vol


def bell(m, dur, vol=0.3):
    """campanella: sinusoidi con un po' di metallo"""
    nn = int(dur * SR)
    t = np.arange(nn) / SR
    f = hz(m)
    x = np.sin(2 * np.pi * f * t) + 0.45 * np.sin(2 * np.pi * f * 2 * t) * np.exp(-t * 4) \
        + 0.25 * np.sin(2 * np.pi * f * 3.01 * t) * np.exp(-t * 7) + 0.12 * np.sin(2 * np.pi * f * 4.2 * t) * np.exp(-t * 11)
    return x * np.exp(-t * 3.2) * env(nn, 0.002, 1, 1, 0.03) * vol


def piano_stab(m, dur, vol=0.3):
    """accordo di piano rave (happy hardcore)"""
    nn = int(dur * SR)
    t = np.arange(nn) / SR
    f = hz(m)
    x = sum((1 / k) * np.sin(2 * np.pi * f * k * t) * np.exp(-t * (3 + k * 1.5)) for k in range(1, 8))
    return x * env(nn, 0.002, 1, 1, 0.04) * vol


def bass_saw(m, dur, cutoff=900, vol=0.5, glide=None):
    nn = int(dur * SR)
    f = hz(m)
    x = saw(f, nn) * 0.6 + sine(f / 2, nn) * 0.55 + square(f, nn, 0.5) * 0.25
    x = lp(x, cutoff)
    return x * env(nn, 0.003, 0.15, 0.75, 0.02) * vol


def lead_note(m, dur, kind="saw", vol=0.3):
    nn = int(dur * SR)
    t = np.arange(nn) / SR
    vib = 1 + 0.006 * np.sin(2 * np.pi * 5.6 * t) * np.clip((t - 0.15) * 4, 0, 1)
    f = hz(m) * vib
    if kind == "saw":
        out = np.zeros((2, nn))
        for v, det in enumerate((-0.14, -0.05, 0.0, 0.05, 0.14)):
            out += st(saw(f * 2 ** (det / 12), nn, rng.random()), (v - 2) * 0.35) / 5
        out += st(square(f * 2, nn, 0.25)) * 0.18  # brillantezza un'ottava sopra
        out = lp(out, 7000)
    else:  # square: chip
        out = st(square(f, nn, 0.25) * 0.8)
        out = lp(out, 6000)
    return out * env(nn, 0.006, 0.25, 0.75, 0.05) * vol


def place(buf, x, at):
    i = int(round(at * SR))
    if x.ndim == 1:
        x = st(x)
    if i >= buf.shape[1] or i + x.shape[1] <= 0:
        return
    m = min(x.shape[1], buf.shape[1] - i)
    buf[:, i:i + m] += x[:, :m]


def pingpong(x, delay, fb=0.4, mix=0.3):
    d = int(delay * SR)
    y = x.copy()
    for k in range(1, 6):
        g = mix * fb ** (k - 1)
        if d * k >= x.shape[1]:
            break
        src = x[:, :-d * k]
        if k % 2:
            y[0, d * k:] += src[1] * g
            y[1, d * k:] += src[0] * g
        else:
            y[:, d * k:] += src * g
    return y


_IR = None


def reverb(x, mix=0.2):
    global _IR
    if _IR is None:
        nn = int(2.4 * SR)
        t = np.arange(nn) / SR
        e = np.exp(-t * 2.6)
        _IR = np.stack([lp(noise(nn), 6000) * e, lp(noise(nn), 6000) * e]) * 0.035
        _IR[:, : int(0.012 * SR)] = 0  # predelay
    wet = np.stack([fftconvolve(x[0], _IR[0])[: x.shape[1]], fftconvolve(x[1], _IR[1])[: x.shape[1]]])
    return x + wet * mix * 4


# --- I brani -------------------------------------------------------------------------------------------------
# Ritornelli: 8 battute, ognuna una lista di (sedicesimo, durata in sedicesimi, nota).
def H(*bars):
    return [[(s, d, n(x)) for (s, d, x) in b] for b in bars]


SONGS = {
    # Melodie di pubblico dominio, riarrangiate qui (accordi, ritmo, suoni sono nostri).
    # Re minore, 128: Korobeiniki (canto popolare russo, 1861) in versione dance tamarra
    "pop": {
        "bpm": 128, "prog": ["Dm", "Dm", "A", "Dm", "Gm", "F", "A", "Dm"], "hard": False, "arp_oct": 1,
        "hook": H(
            [(0, 4, "A5"), (4, 2, "E5"), (6, 2, "F5"), (8, 4, "G5"), (12, 2, "F5"), (14, 2, "E5")],
            [(0, 4, "D5"), (4, 2, "D5"), (6, 2, "F5"), (8, 4, "A5"), (12, 2, "G5"), (14, 2, "F5")],
            [(0, 6, "E5"), (6, 2, "F5"), (8, 4, "G5"), (12, 4, "A5")],
            [(0, 4, "F5"), (4, 4, "D5"), (8, 6, "D5")],
            [(2, 4, "G5"), (6, 2, "Bb5"), (8, 4, "D6"), (12, 2, "C6"), (14, 2, "Bb5")],
            [(0, 6, "A5"), (6, 2, "F5"), (8, 4, "A5"), (12, 2, "G5"), (14, 2, "F5")],
            [(0, 4, "E5"), (4, 2, "E5"), (6, 2, "F5"), (8, 4, "G5"), (12, 4, "A5")],
            [(0, 4, "F5"), (4, 4, "D5"), (8, 6, "D5")],
        ),
        "tonic": "D5",
    },
    # La minore, 140: Per Elisa (Beethoven, 1810) in versione trance epica
    "gelato": {
        "bpm": 140, "prog": ["Am", "E", "Am", "E", "C", "G", "Am", "E"], "hard": False, "arp_oct": 1,
        "hook": H(
            [(0, 1, "E6"), (1, 1, "D#6"), (2, 1, "E6"), (3, 1, "D#6"), (4, 1, "E6"), (5, 1, "B5"), (6, 1, "D6"),
             (7, 1, "C6"), (8, 4, "A5"), (12, 1, "C5"), (13, 1, "E5"), (14, 2, "A5")],
            [(0, 4, "B5"), (4, 1, "E5"), (5, 1, "G#5"), (6, 2, "B5"), (8, 6, "C6"), (14, 2, "E5")],
            [(0, 1, "E6"), (1, 1, "D#6"), (2, 1, "E6"), (3, 1, "D#6"), (4, 1, "E6"), (5, 1, "B5"), (6, 1, "D6"),
             (7, 1, "C6"), (8, 4, "A5"), (12, 1, "C5"), (13, 1, "E5"), (14, 2, "A5")],
            [(0, 4, "B5"), (4, 1, "E5"), (5, 1, "C6"), (6, 2, "B5"), (8, 4, "A5"), (12, 1, "B5"), (13, 1, "C6"),
             (14, 2, "D6")],
            [(0, 4, "E6"), (4, 1, "G5"), (5, 1, "F6"), (6, 2, "E6"), (8, 4, "D6"), (12, 1, "F5"), (13, 1, "E6"),
             (14, 2, "D6")],
            [(0, 4, "C6"), (4, 1, "E5"), (5, 1, "D6"), (6, 2, "C6"), (8, 4, "B5"), (12, 2, "E5"), (14, 1, "E6"),
             (15, 1, "D#6")],
            [(0, 1, "E6"), (1, 1, "D#6"), (2, 1, "E6"), (3, 1, "D#6"), (4, 1, "E6"), (5, 1, "B5"), (6, 1, "D6"),
             (7, 1, "C6"), (8, 4, "A5"), (12, 1, "C5"), (13, 1, "E5"), (14, 2, "A5")],
            [(0, 4, "B5"), (4, 1, "E5"), (5, 1, "C6"), (6, 2, "B5"), (8, 8, "A5")],
        ),
        "tonic": "A5",
    },
    # Re maggiore, 160: Inno alla gioia (Beethoven, Nona sinfonia, 1824) in versione happy hardcore
    "turbo": {
        "bpm": 160, "prog": ["D", "A", "D", "D", "A", "A", "D", "D"], "hard": True, "arp_oct": 2,
        "hook": H(
            [(0, 2, "F#6"), (2, 2, "F#6"), (4, 2, "G6"), (6, 2, "A6"), (8, 2, "A6"), (10, 2, "G6"), (12, 2, "F#6"), (14, 2, "E6")],
            [(0, 2, "D6"), (2, 2, "D6"), (4, 2, "E6"), (6, 2, "F#6"), (8, 3, "F#6"), (11, 1, "E6"), (12, 4, "E6")],
            [(0, 2, "F#6"), (2, 2, "F#6"), (4, 2, "G6"), (6, 2, "A6"), (8, 2, "A6"), (10, 2, "G6"), (12, 2, "F#6"), (14, 2, "E6")],
            [(0, 2, "D6"), (2, 2, "D6"), (4, 2, "E6"), (6, 2, "F#6"), (8, 3, "E6"), (11, 1, "D6"), (12, 4, "D6")],
            [(0, 2, "E6"), (2, 2, "E6"), (4, 2, "F#6"), (6, 2, "D6"), (8, 2, "E6"), (10, 1, "F#6"), (11, 1, "G6"), (12, 2, "F#6"), (14, 2, "D6")],
            [(0, 2, "E6"), (2, 1, "F#6"), (3, 1, "G6"), (4, 2, "F#6"), (6, 2, "E6"), (8, 2, "D6"), (10, 2, "E6"), (12, 4, "A5")],
            [(0, 2, "F#6"), (2, 2, "F#6"), (4, 2, "G6"), (6, 2, "A6"), (8, 2, "A6"), (10, 2, "G6"), (12, 2, "F#6"), (14, 2, "E6")],
            [(0, 2, "D6"), (2, 2, "D6"), (4, 2, "E6"), (6, 2, "F#6"), (8, 3, "E6"), (11, 1, "D6"), (12, 4, "D6")],
        ),
        "tonic": "D6",
    },
}


def bar_plan(secs):
    """per ogni battuta: ruolo, battuta nella sezione, se è l'ultima prima di una salita, inizio di drop"""
    plan = []
    for si, s in enumerate(secs):
        last = si == len(secs) - 1
        if si == 0 and s["mus"] <= 1:
            role = "intro"
        elif last and s["mus"] <= 1:
            role = "outro"
        elif s["mus"] >= 3:
            role = "rocket" if s["mode"] == "razzo" else "drop"
        elif s["grav"] < 0:
            role = "bridge"
        else:
            role = "verse"
        nxt = secs[si + 1] if not last else None
        builds = nxt is not None and (nxt["mus"] > s["mus"] or (nxt["mus"] >= 3 and role in ("drop", "rocket")))
        for b in range(s["bars"]):
            plan.append({"role": role, "ib": b, "sec": si, "build": builds and b == s["bars"] - 1,
                         "prebuild": builds and b == s["bars"] - 2 and s["bars"] >= 4,
                         "start": b == 0, "n": s["bars"]})
    return plan


def render(lid, level):
    secs, end_bar = level
    sp = SONGS[lid]
    bpm = sp["bpm"]
    beat = 60.0 / bpm
    s16 = beat / 4
    barlen = beat * 4
    plan = bar_plan(secs)
    nbars = len(plan)
    total = nbars * barlen
    tail = 3.0
    N = int(round((total + tail) * SR))
    S = {k: np.zeros((2, N)) for k in STEMS}
    hard = sp["hard"]
    k_smp = kick(hard)
    pump = np.ones(N)  # sidechain: si abbassa a ogni cassa

    def duck(at, depth=0.65, rel=None):
        i = int(at * SR)
        ln = int((rel or beat * 0.9) * SR)
        if i >= N:
            return
        t = np.arange(min(ln, N - i)) / SR
        cur = 1 - depth * np.exp(-t / ((rel or beat * 0.9) * 0.28))
        pump[i:i + len(cur)] = np.minimum(pump[i:i + len(cur)], cur)

    for b, p in enumerate(plan):
        t0 = b * barlen
        role = p["role"]
        root, iv = chord(sp["prog"][p["ib"] % 8])
        big = role in ("drop", "rocket")
        last_bar = b == end_bar  # il traguardo: accordo finale
        if b > end_bar:
            continue

        # ---- batteria
        if role == "outro":
            if p["ib"] == 0:
                place(S["hats"], crash() * 0.7, t0)
            if last_bar:
                place(S["hats"], crash(), t0)
                place(S["kick"], impact(), t0)
                place(S["kick"], k_smp, t0)
            else:
                for k in range(4):
                    place(S["kick"], k_smp * 0.8, t0 + k * beat)
                    duck(t0 + k * beat, 0.4)
        elif role == "bridge":
            # mezzo tempo: cassa sull'1, battimani sul 3
            place(S["kick"], k_smp, t0)
            duck(t0, 0.5, beat * 1.8)
            place(S["kick"], clap(), t0 + 2 * beat)
            for j in range(8):
                place(S["hats"], hat() * 0.8, t0 + j * beat / 2 + beat / 4)
        else:
            kick_on = not (role == "intro" and b < 2)
            for k in range(4):
                if p["build"] and k == 3:
                    continue  # la cassa si ferma: si trattiene il respiro prima del drop
                if kick_on:
                    place(S["kick"], k_smp, t0 + k * beat)
                    duck(t0 + k * beat, 0.7 if big else 0.5)
                if k in (1, 3) and role != "intro":
                    place(S["kick"], clap() * (1.0 if big else 0.8), t0 + k * beat)
            for j in range(16):
                at = t0 + j * s16
                if j % 4 == 2 and role != "intro":
                    place(S["hats"], hat(True), at)  # aperto in levare: il tamarro
                elif role != "intro" or j % 2 == 0:
                    place(S["hats"], hat() * (1.0 if j % 2 == 0 else 0.6), at)
                if big and j % 4 == 0 and hard:
                    place(S["hats"], ride(), at)
            if p["start"] and big:
                place(S["hats"], crash(), t0)
                place(S["kick"], impact(), t0)
        # rullata e riser della salita
        if p["prebuild"]:
            for j in range(8):
                place(S["kick"], snare(0.9) * (0.18 + j * 0.03), t0 + j * beat / 2)
        if p["build"]:
            hits = [(j * beat / 2, 0) for j in range(4)] + [(2 * beat + j * s16, 1) for j in range(4)] + \
                   [(3 * beat + j * s16 / 2, 2) for j in range(8)]
            for i, (off, lvl) in enumerate(hits):
                place(S["kick"], snare(1.0 + i * 0.03) * (0.3 + i * 0.035), t0 + off)
            place(S["hats"], riser(barlen * (2 if p["n"] >= 4 else 1)), t0 - (barlen if p["n"] >= 4 else 0))

        # ---- basso
        if role == "intro":
            if b >= 2:
                for j in range(4):
                    place(S["bass"], bass_saw(root - 12, beat * 0.9, 500, 0.45), t0 + j * beat)
        elif role == "outro":
            if not last_bar:
                place(S["bass"], bass_saw(root - 12, barlen * 0.95, 400, 0.45), t0)
            else:
                place(S["bass"], bass_saw(root - 12, barlen * 2, 350, 0.5), t0)
        elif role == "bridge":
            place(S["bass"], bass_saw(root - 12, barlen * 0.98, 350, 0.55), t0)
        elif big:
            # in levare (sugli "e"), con la sub sotto: la pompa da festival
            for j in range(4):
                place(S["bass"], bass_saw(root - 12, beat / 2 * 0.9, 1400 if hard else 1100, 0.6), t0 + j * beat + beat / 2)
                if hard:
                    place(S["bass"], bass_saw(root - 12, beat / 4 * 0.8, 1600, 0.35), t0 + j * beat + beat * 0.75)
        else:  # strofa: ottavi che rotolano
            pat = [0, 0, 12, 0, 0, 12, 0, 7]
            stop = 6 if p["build"] else 8
            for j in range(stop):
                place(S["bass"], bass_saw(root - 12 + pat[j], beat / 2 * 0.85, 700, 0.5), t0 + j * beat / 2)

        # ---- accordi
        notes = [root + 12 + i for i in iv]
        notes = [m - 12 if m > 72 else m for m in notes] + [root + 24]
        if role == "intro":
            for m in notes:
                place(S["chords"], supersaw(m, barlen, 5, 0.18, sweep=(500 + b * 250, 900 + b * 300), a=0.08, d=1, s=0.9) * 0.28, t0)
        elif role == "outro":
            dur = barlen * (3 if last_bar else 1)
            for m in notes:
                place(S["chords"], supersaw(m, dur, 7, 0.2, cutoff=2600, a=0.02, d=1.2, s=0.85, r=1.5 if last_bar else 0.1) * 0.3, t0)
        elif big and hard:
            # piano rave in levare + supersaw lungo sotto
            for j in range(8):
                if j % 2 == 1 or j in (0,):
                    for m in notes:
                        place(S["chords"], st(piano_stab(m + 12, beat * 0.45, 0.16)), t0 + j * beat / 2)
            for m in notes:
                place(S["chords"], supersaw(m, barlen, 7, 0.24, cutoff=4500) * 0.16, t0)
        elif big:
            for m in notes:
                place(S["chords"], supersaw(m, barlen, 7, 0.24, cutoff=6500, a=0.005, d=0.4, s=0.85) * 0.3, t0)
        elif p["build"]:
            for m in notes:
                place(S["chords"], supersaw(m, barlen, 7, 0.2, sweep=(900, 9000), a=0.01, d=1, s=1) * 0.3, t0)
        else:  # strofa e ponte
            for m in notes:
                place(S["chords"], supersaw(m, barlen, 5, 0.18, cutoff=1800 if role == "verse" else 1300, a=0.04, d=1, s=0.85) * 0.26, t0)

        # ---- arpeggio
        if role in ("intro", "verse", "rocket", "drop") and not last_bar:
            ar = sorted(set([root + 12 * sp["arp_oct"] + 12 + i for i in iv] + [root + 12 * sp["arp_oct"] + 24 + i for i in iv if i < 12]))
            seq = ar + ar[-2:0:-1]
            up = 12 if role == "rocket" else 0
            vol = 0.22 if role in ("intro", "verse") else 0.15
            bright = 1500 + 600 * p["ib"] if role == "intro" else (5000 if big else 3200)
            for j in range(16):
                m = seq[(j + p["ib"] * 3) % len(seq)] + up
                place(S["arp"], st(pluck(m, s16 * 0.95, bright, vol), 0.3 if j % 2 else -0.3), t0 + j * s16)
        elif role == "bridge":
            for j in range(0, 16, 2):
                m = root + 36 + iv[(j // 2) % len(iv)]
                place(S["arp"], st(pluck(m, s16 * 1.8, 2400, 0.16), 0.4 if j % 4 else -0.4), t0 + j * s16)

        # ---- melodia
        hk = sp["hook"][p["ib"] % 8]
        if big:
            for (s, d, m) in hk:
                place(S["lead"], lead_note(m, d * s16 * 0.95, "saw", 0.34), t0 + s * s16)
                place(S["lead"], lead_note(m - 12, d * s16 * 0.95, "square", 0.12), t0 + s * s16)
                if role == "rocket":
                    place(S["lead"], lead_note(m + 12, d * s16 * 0.95, "square", 0.09), t0 + s * s16)
                elif p["sec"] > 0 and plan[b - p["ib"] - 1]["role"] in ("drop", "rocket") and False:
                    pass
        elif role == "verse" and not p["build"]:
            # la melodia si riconosce già in strofa: campanella + pluck, più piano del drop
            for (s, d, m) in hk:
                place(S["lead"], st(bell(m, d * s16 * 1.6, 0.17), 0.15), t0 + s * s16)
                place(S["lead"], st(pluck(m - 12, d * s16 * 0.9, 2600, 0.1), -0.2), t0 + s * s16)
        elif role == "intro" and p["ib"] >= 4:
            # anticipo: le prime battute del tema, lontane
            for (s, d, m) in sp["hook"][p["ib"] - 4]:
                place(S["lead"], st(bell(m, d * s16 * 1.4, 0.1), 0.2), t0 + s * s16)
        elif role == "bridge":
            for (s, d, m) in hk:
                place(S["lead"], st(bell(m + 12, d * s16 * 1.6, 0.13), -0.1), t0 + s * s16)
        elif role == "outro":
            if not last_bar:
                for (s, d, m) in hk:
                    place(S["lead"], st(bell(m, d * s16 * 1.6, 0.17)), t0 + s * s16)
            else:
                place(S["lead"], lead_note(n(sp["tonic"]), barlen * 2, "saw", 0.26), t0)

    # ---- effetti e mix
    S["arp"] = reverb(pingpong(S["arp"], beat * 0.75, 0.38, 0.3), 0.12)
    S["lead"] = reverb(pingpong(S["lead"], beat * 0.75, 0.3, 0.2), 0.22)
    S["chords"] = reverb(S["chords"], 0.18)
    S["hats"] = reverb(S["hats"], 0.06)
    for k in ("bass", "chords", "arp"):
        S[k] *= pump
    S["lead"] *= 0.55 + 0.45 * pump
    gains = {"kick": 1.0, "hats": 0.75, "bass": 0.9, "chords": 0.8, "arp": 0.6, "lead": 0.85}
    for k in STEMS:
        S[k] = np.tanh(S[k] * gains[k] * 1.2) / 1.2
    L = int(round(total * SR))
    for k in STEMS:
        x = S[k][:, :L].copy()
        x[:, :N - L] += S[k][:, L:]
        S[k] = x
    mix = sum(S[k] for k in STEMS)
    g = 0.95 / max(1e-6, float(np.abs(mix).max()))
    # tagliato alla fine del livello (la coda resta: il gioco smette di suonare quando finisce)
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(TMP, exist_ok=True)

    def write(path, x):
        with wave.open(path, "wb") as w:
            w.setnchannels(2)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes((np.clip(x.T, -1, 1) * 32000).astype(np.int16).tobytes())

    # strati separati solo per ascoltarli (build/audio); il gioco carica il mix
    for k in STEMS:
        write(os.path.join(TMP, f"{lid}_{k}.wav"), S[k] * g)
    wav = os.path.join(TMP, f"{lid}_mix.wav")
    write(wav, mix * g)
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "vorbis", "-strict", "-2", "-q:a", "5",
                    os.path.join(OUT, f"{lid}_mix.ogg")], check=True)
    roles = [p["role"][0] for p in plan]
    print(lid, f"{nbars} battute, {total:.1f}s", "".join(roles))


if __name__ == "__main__":
    levels = read_levels()
    only = sys.argv[1:] or list(SONGS)
    for lid in only:
        render(lid, levels[lid])

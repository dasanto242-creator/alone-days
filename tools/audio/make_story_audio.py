"""Trilha e sons da abertura (o passado do herói), tudo por síntese.

Uso: python3 tools/audio/make_story_audio.py      (numpy + scipy + ffmpeg para .ogg)

Música (assets/audio/music/, .ogg):
  story_peace   — infância: alaúde dedilhado em ré maior, flauta simples, cordas suaves.
  story_raid    — o ataque: bordão grave, coração (tambor), cordas em trêmulo subindo, golpes.
  story_grief   — o luto: violoncelo lento em ré menor sobre um colchão de cordas.
  story_journey — a partida: começa baixinho e cresce — tambores, cordas e trompa no tema.
Sons (assets/audio/sfx/, .wav): fogo grande (loop), porta arrombada, galope de vários cavalos
(loop), vento suave (loop), batida do coração.
"""
import os
import subprocess
import sys

import numpy as np
from scipy import signal

sys.path.insert(0, os.path.dirname(__file__))
import make_sounds as M  # noqa: E402
import make_world_audio as W  # noqa: E402

SR = M.SR
rng = np.random.default_rng(1977)
bp, lp, hp = M.bp, M.lp, M.hp
hz, pluck, pad, drum, place, t_axis, noise = W.hz, W.pluck, W.pad, W.drum, W.place, W.t_axis, W.noise
MUSIC = os.path.join(os.path.dirname(__file__), "../../assets/audio/music")


def save_ogg(name, x, peak=0.8):
    x = np.asarray(x, dtype=float)
    x = x / (np.max(np.abs(x)) + 1e-9) * peak
    # fade de entrada/saída curtinho
    f = int(0.05 * SR)
    x[:f] *= np.linspace(0, 1, f)
    x[-f * 20:] *= np.linspace(1, 0, f * 20) ** 1.5
    os.makedirs(MUSIC, exist_ok=True)
    tmp = os.path.join("/tmp", name + ".wav")
    import wave
    data = (np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(tmp, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())
    out = os.path.join(MUSIC, name + ".ogg")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-c:a", "libvorbis", "-q:a", "5", out], check=True)
    print(f"{name:16s} {len(x) / SR:5.1f} s -> {os.path.getsize(out) // 1024} KB")


def voice(f, d, kind="flute", vib=5.0, vib_amt=0.006, attack=0.08, release=0.4):
    """Instrumento solo: flauta (seno + sopro), violoncelo (dente de serra filtrado), trompa."""
    tt = t_axis(d)
    vibr = 1 + vib_amt * np.sin(2 * np.pi * vib * tt) * np.minimum(1, tt / 0.4)
    ph = 2 * np.pi * np.cumsum(f * vibr) / SR
    if kind == "flute":
        x = np.sin(ph) + 0.18 * np.sin(2 * ph) + 0.05 * np.sin(3 * ph)
        x += bp(noise(d), f * 0.8, min(f * 4, 9000)) * 0.08
    elif kind == "cello":
        x = signal.sawtooth(ph) * 0.7 + signal.sawtooth(ph * 1.003) * 0.3
        x = lp(x, min(f * 5, 3000))
        x += bp(noise(d), 200, 1800) * 0.02
    else:  # trompa
        x = signal.sawtooth(ph)
        x = lp(x, min(f * 3.2, 2200)) + 0.3 * np.sin(ph)
    env = np.minimum(1, tt / attack) * np.minimum(1, np.maximum(d - tt, 0) / release)
    return x * env


def strings(freqs, d, attack=1.5, bright=1200, trem=0.0):
    tt = t_axis(d)
    x = np.zeros(len(tt))
    for f in freqs:
        for det in (-0.006, -0.002, 0.003, 0.007):
            x += signal.sawtooth(2 * np.pi * f * (1 + det) * tt + rng.uniform(0, 6))
    x = lp(x, bright)
    if trem > 0:
        x *= 0.65 + 0.35 * np.sign(np.sin(2 * np.pi * trem * tt))
    e = np.minimum(1, tt / attack) * np.minimum(1, np.maximum(d - tt, 0) / min(attack, d * 0.4))
    return x * e / (len(freqs) * 2)


def hit(d=3.0):
    """Golpe de orquestra: tambor grave + prato + acorde."""
    tt = t_axis(d)
    boom = np.sin(2 * np.pi * np.cumsum(45 * (1 + 2 * np.exp(-tt * 18))) / SR) * np.exp(-tt * 2.5)
    crash = hp(noise(d), 3000) * np.exp(-tt * 3) * 0.25
    return boom + crash


# ---------------------------------------------------------------- músicas

def peace():
    bpm = 76
    beat = 60 / bpm
    bar = beat * 4
    prog = [["D", "F#", "A"], ["G", "B", "D"], ["B", "D", "F#"], ["A", "C#", "E"]] * 4 + [["G", "B", "D"], ["D", "F#", "A"]]
    d = bar * len(prog) + 3
    tr = np.zeros(int(d * SR) + SR)
    for i, ch in enumerate(prog):
        place(tr, strings([hz(ch[0], 2), hz(ch[1], 3), hz(ch[2], 3)], bar + 1.0, 1.0, 900) * 0.35, i * bar)
        arp = [hz(ch[0], 3), hz(ch[2], 3), hz(ch[1], 4), hz(ch[2], 4), hz(ch[0], 4), hz(ch[2], 3)]
        for k in range(8):
            place(tr, pluck(arp[k % 6], 1.8, 0.4) * (0.32 if k % 2 == 0 else 0.22), i * bar + k * beat / 2 + rng.uniform(0, 0.012))
    # flauta: tema simples (entra no 3º compasso)
    theme = [("F#", 5, 2), ("E", 5, 1), ("D", 5, 1), ("E", 5, 2), ("A", 4, 2), ("B", 4, 2), ("D", 5, 1), ("E", 5, 1),
             ("F#", 5, 3), ("E", 5, 1), ("D", 5, 2), ("B", 4, 2), ("A", 4, 4),
             ("D", 5, 2), ("F#", 5, 1), ("A", 5, 1), ("G", 5, 2), ("F#", 5, 2), ("E", 5, 2), ("D", 5, 1), ("C#", 5, 1),
             ("D", 5, 6)]
    t = bar * 2
    for n, o, beats in theme * 2:
        dur = beats * beat
        place(tr, voice(hz(n, o), dur + 0.25, "flute") * 0.16, t)
        t += dur
        if t > d - bar * 2:
            break
    save_ogg("story_peace", W.reverb(tr[: int(d * SR)], 2.4, 0.4), 0.62)


def raid():
    d = 54.0
    tr = np.zeros(int(d * SR) + SR)
    # bordão grave e cordas graves crescendo
    place(tr, strings([hz("D", 1), hz("A", 1)], d, 6.0, 500) * 0.8, 0)
    place(tr, strings([hz("D", 2), hz("F", 2), hz("G#", 2)], 22, 8.0, 800, trem=7.0) * 0.5, 8)
    place(tr, strings([hz("D", 3), hz("F", 3), hz("A#", 3)], 24, 4.0, 1600, trem=9.0) * 0.55, 26)
    # coração: tum-tum, acelerando
    t = 2.0
    gap = 1.3
    while t < d - 3:
        place(tr, drum(0.5, 55, 11) * 0.7, t)
        place(tr, drum(0.5, 50, 12) * 0.5, t + 0.28)
        t += gap
        gap = max(0.55, gap * 0.975)
    # tambores de guerra no meio
    for k in range(32):
        at = 22 + k * 0.6
        if at < d - 4:
            place(tr, drum(0.7, 70 if k % 4 else 50, 9) * 0.55, at)
    # golpes (porta, a espada, a queda)
    for at in (18.5, 30.0, 34.5):
        place(tr, hit(3.5) * 0.9, at)
    # metais graves dissonantes no clímax
    place(tr, strings([hz("D", 2), hz("D#", 2), hz("A", 2)], 9, 0.4, 2200) * 0.6, 34.5)
    save_ogg("story_raid", W.reverb(tr[: int(d * SR)], 1.8, 0.35), 0.75)


def grief():
    beat = 60 / 54
    bar = beat * 4
    prog = [["D", "F", "A"], ["A#", "D", "F"], ["F", "A", "C"], ["A", "C#", "E"]] * 3
    d = bar * len(prog) + 4
    tr = np.zeros(int(d * SR) + SR)
    for i, ch in enumerate(prog):
        place(tr, strings([hz(ch[0], 2), hz(ch[1], 3), hz(ch[2], 3)], bar + 2.0, 2.0, 800) * 0.5, i * bar)
        if i % 2 == 1:
            place(tr, pluck(hz(ch[0], 4), 3.0, 0.1) * 0.15, i * bar + beat * 2)
    mel = [("A", 3, 3), ("G", 3, 1), ("F", 3, 2), ("E", 3, 2), ("D", 3, 4),
           ("F", 3, 2), ("A", 3, 2), ("D", 4, 3), ("C", 4, 1), ("A#", 3, 4), ("A", 3, 4),
           ("D", 4, 2), ("E", 4, 1), ("F", 4, 1), ("E", 4, 2), ("C#", 4, 2), ("D", 4, 8)]
    t = bar
    for n, o, beats in mel:
        dur = beats * beat
        place(tr, voice(hz(n, o), dur + 0.4, "cello", 4.5, 0.008, 0.25, 0.6) * 0.22, t)
        t += dur
    save_ogg("story_grief", W.reverb(tr[: int(d * SR)], 3.2, 0.5), 0.6)


def journey():
    bpm = 84
    beat = 60 / bpm
    bar = beat * 4
    prog = [["D", "F#", "A"], ["A", "C#", "E"], ["B", "D", "F#"], ["G", "B", "D"]] * 6
    d = bar * len(prog) + 4
    tr = np.zeros(int(d * SR) + SR)
    for i, ch in enumerate(prog):
        lvl = min(1.0, 0.3 + i * 0.06)
        place(tr, strings([hz(ch[0], 2), hz(ch[1], 3), hz(ch[2], 3), hz(ch[0], 4)], bar + 1.0, 0.8, 900 + lvl * 1600) * 0.45 * lvl,
              i * bar)
        # ostinato de cordas (entra no 5º compasso)
        if i >= 4:
            for k in range(8):
                tt = t_axis(beat / 2)
                f = hz(ch[0], 3) * (2 if k % 4 == 2 else 1)
                st = lp(signal.sawtooth(2 * np.pi * f * tt), 1800) * np.exp(-tt * 6)
                place(tr, st * 0.16 * lvl, i * bar + k * beat / 2)
        # tambores (do 8º compasso)
        if i >= 8:
            for at, f0, a in ((0, 55, 0.6), (beat * 1.5, 70, 0.35), (beat * 2, 55, 0.5), (beat * 3, 80, 0.3),
                              (beat * 3.5, 80, 0.3)):
                place(tr, drum(0.7, f0, 9) * a, i * bar + at)
        if i in (8, 16):
            place(tr, hit(4.0) * 0.6, i * bar)
    # trompa: tema heróico (duas vezes, a 2ª uma oitava acima no fim)
    theme = [("D", 4, 2), ("A", 4, 2), ("F#", 4, 1), ("G", 4, 1), ("A", 4, 2), ("B", 4, 3), ("A", 4, 1), ("G", 4, 2),
             ("F#", 4, 2), ("E", 4, 3), ("F#", 4, 1), ("D", 4, 4), ("A", 3, 4)]
    t = bar * 8
    for rep in range(2):
        for n, o, beats in theme:
            dur = beats * beat
            place(tr, voice(hz(n, o + rep * 0), dur + 0.2, "horn", 5.0, 0.004, 0.06, 0.3) * 0.22, t)
            place(tr, voice(hz(n, o + 1), dur + 0.2, "flute", 5.0, 0.004, 0.06, 0.3) * 0.06 * rep, t)
            t += dur
    save_ogg("story_journey", W.reverb(tr[: int(d * SR)], 2.6, 0.38), 0.75)


# ---------------------------------------------------------------- sons

def sounds():
    # fogo grande: estalos + rugido grave
    d = 8.0
    tt = t_axis(d)
    roar = lp(W.noise(d), 500) * (0.7 + 0.3 * np.sin(2 * np.pi * 0.3 * tt))
    x = roar * 0.8 + bp(noise(d), 1500, 6000) * 0.1
    for k in range(90):
        at = rng.uniform(0, d - 0.1)
        n = int(rng.uniform(0.004, 0.02) * SR)
        p = int(at * SR)
        x[p:p + n] += hp(rng.uniform(-1, 1, n), 1500) * rng.uniform(0.4, 1.2) * np.exp(-np.linspace(0, 6, n))
    W.save_loop("fire_big_loop", x, 0.7)
    # porta arrombada: pancada + madeira rachando + farpas
    d = 1.4
    tt = t_axis(d)
    thud = np.sin(2 * np.pi * np.cumsum(80 * (1 + np.exp(-tt * 25))) / SR) * np.exp(-tt * 9)
    crack = bp(noise(d), 600, 4000) * np.exp(-tt * 7) * 0.8
    splint = np.zeros(len(tt))
    for k in range(14):
        p = int(rng.uniform(0.02, 0.6) * SR)
        n = int(0.02 * SR)
        splint[p:p + n] += hp(rng.uniform(-1, 1, n), 2500) * np.exp(-np.linspace(0, 5, n)) * 0.6
    M._save_raw("door_smash", thud + crack + splint, 0.9)
    # galope de vários cavalos (loop)
    d = 4.0
    x = np.zeros(int(d * SR))
    for horse in range(4):
        off = rng.uniform(0, 0.4)
        t = off
        while t < d:
            for k, dt in enumerate((0.0, 0.08, 0.2)):
                at = t + dt + rng.uniform(-0.01, 0.01)
                n = int(0.07 * SR)
                p = int(at * SR) % len(x)
                tk = np.arange(n) / SR
                h = (np.sin(2 * np.pi * 120 * tk) * 0.6 + lp(rng.uniform(-1, 1, n), 1500)) * np.exp(-tk * 50)
                e = min(n, len(x) - p)
                x[p:p + e] += h[:e] * rng.uniform(0.5, 1.0)
            t += 0.42 + rng.uniform(-0.02, 0.02)
    W.save_loop("gallop_many_loop", W.reverb(x, 0.4, 0.2), 0.75)
    # vento suave (loop)
    d = 10.0
    tt = t_axis(d)
    x = bp(noise(d), 200, 1200) * (0.6 + 0.4 * np.sin(2 * np.pi * 0.11 * tt) * np.sin(2 * np.pi * 0.07 * tt + 1))
    W.save_loop("wind_soft_loop", x, 0.5)
    # coração
    d = 0.6
    tt = t_axis(d)
    beat = np.sin(2 * np.pi * 50 * tt) * np.exp(-tt * 16)
    beat2 = np.sin(2 * np.pi * 45 * tt) * np.exp(-tt * 18)
    x = np.zeros(int(0.9 * SR))
    place(x, beat, 0)
    place(x, beat2 * 0.7, 0.24)
    M._save_raw("heartbeat", lp(x, 300), 0.9)


if __name__ == "__main__":
    which = sys.argv[1:] or ["sounds", "peace", "raid", "grief", "journey"]
    for w in which:
        globals()[w]()

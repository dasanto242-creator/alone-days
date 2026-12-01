"""Sons do mundo aberto (tudo por código): clima, regiões, vida e música dinâmica.

Uso: python3 tools/audio/make_world_audio.py   (numpy + scipy)

Clima: chuva fraca/forte, vento forte, trovões. Regiões: mar, cachoeira, pântano (sapos e
insetos), grilos à noite, vento do deserto, feira (vozes), ferreiro. Bichos: coruja, lobo
uivando, cervo, gaivota, galo. Música: exploração (dia), noite, cidade e combate.
"""
import os
import sys

import numpy as np
from scipy import signal

sys.path.insert(0, os.path.dirname(__file__))
import make_sounds as M  # noqa: E402

SR = M.SR
rng = np.random.default_rng(2026)
bp, lp, hp = M.bp, M.lp, M.hp


def t_axis(d):
    return np.arange(int(d * SR)) / SR


def noise(d):
    return rng.uniform(-1, 1, int(d * SR))


def loop(x, fade_s=0.6):
    """Emenda sem corte: metade final cruzada com o começo."""
    n = len(x)
    h = n // 2
    w = np.ones(h)
    f = int(fade_s * SR)
    a = x[:h].copy()
    b = x[h:2 * h].copy()
    ramp = np.linspace(0, 1, f) ** 0.5
    out = b.copy()
    out[-f:] = b[-f:] * ramp[::-1] + a[:f] * 0 + out[-f:] * 0
    # versão simples e robusta: soma em contrafase de janelas senoidais
    win = np.sin(np.linspace(0, np.pi, n)) ** 2
    y = x * win
    return y[:h] + y[h:2 * h]


def reverb(x, dur=1.2, wet=0.35):
    n = int(dur * SR)
    ir = rng.normal(0, 1, n) * np.exp(-np.linspace(0, 7, n))
    ir = lp(ir, 5000)
    y = signal.fftconvolve(x, ir)[: len(x)]
    y = y / (np.max(np.abs(y)) + 1e-9) * np.max(np.abs(x))
    return x * (1 - wet) + y * wet


def save_loop(name, x, peak=0.7):
    M._save_raw(name, loop(np.asarray(x, dtype=float)), peak)


# ---------------------------------------------------------------- clima

def weather():
    d = 10.0
    n = int(d * SR)
    # chuva: chiado + milhares de gotas
    for name, drops, body in (("rain_light_loop", 2200, 0.35), ("rain_heavy_loop", 9000, 0.8)):
        x = bp(noise(d), 1200, 9000) * body
        x += lp(noise(d), 500) * body * 0.5
        for i in range(drops):
            p = rng.integers(0, n - 400)
            tt = np.arange(300) / SR
            f = rng.uniform(2000, 7000)
            x[p:p + 300] += np.sin(2 * np.pi * f * tt) * np.exp(-tt * 400) * rng.uniform(0.05, 0.25)
        save_loop(name, x, 0.6)
    # vento forte (rajadas que sobem e descem)
    gust = lp(rng.normal(0, 1, n), 0.4)
    gust = (gust - gust.min()) / (np.ptp(gust) + 1e-9)
    x = bp(noise(d), 120, 1400) * (0.3 + gust) + bp(noise(d), 600, 2500) * gust ** 2 * 0.4
    save_loop("wind_strong_loop", x, 0.6)
    # vento do deserto: mais agudo, assobiando em dunas
    whistle = np.sin(2 * np.pi * np.cumsum(700 + 220 * lp(rng.normal(0, 1, n), 0.3) * 8) / SR) * gust * 0.15
    x = bp(noise(d), 300, 3500) * (0.25 + gust * 0.9) + whistle
    save_loop("desert_wind_loop", x, 0.55)
    # trovões: estalo + ronco longo
    for k in range(3):
        d2 = 5.0 + k
        n2 = int(d2 * SR)
        tt = t_axis(d2)
        crack = bp(noise(d2), 400, 6000) * np.exp(-tt * (18 - k * 5)) * (1.5 - k * 0.4)
        rumble = lp(M.brown(d2), 120) * np.exp(-tt * 0.8) * (1 - np.exp(-tt * 6)) * 3.0
        rolls = np.zeros(n2)
        for j in range(8):
            p = int(rng.uniform(0.2, d2 * 0.6) * SR)
            seg = lp(noise(1.2), 200) * np.exp(-np.linspace(0, 4, int(1.2 * SR))) * rng.uniform(0.5, 1.5)
            rolls[p:p + len(seg)] += seg[: max(0, min(len(seg), n2 - p))]
        M.save("thunder_%d" % k, crack + rumble + rolls, 0.95)


# ---------------------------------------------------------------- regiões

def regions():
    d = 12.0
    n = int(d * SR)
    tt = t_axis(d)
    # mar: ondas chegando e quebrando a cada ~4 s
    x = bp(noise(d), 200, 3000) * 0.25
    for w0 in np.arange(0.5, d, 3.8):
        p = int((w0 + rng.uniform(-0.4, 0.4)) * SR)
        ln = int(3.2 * SR)
        e = np.concatenate([np.linspace(0, 1, int(1.2 * SR)) ** 2, np.exp(-np.linspace(0, 4, ln - int(1.2 * SR)))])
        wave = bp(noise(3.2), 250, 5000) * e * rng.uniform(0.7, 1.1)
        seg = min(ln, n - p)
        if seg > 0:
            x[p:p + seg] += wave[:seg]
    save_loop("sea_waves", x, 0.6)
    # cachoeira: ronco grave contínuo + chiado
    x = lp(M.brown(d), 300) * 1.2 + bp(noise(d), 500, 8000) * 0.6
    save_loop("waterfall_loop", x, 0.7)
    # pântano: insetos (zumbido pulsado) e sapos (coaxadas)
    x = bp(noise(d), 4000, 7000) * (0.5 + 0.5 * np.sin(2 * np.pi * 28 * tt)) * 0.12
    for i in range(30):
        p = int(rng.uniform(0, d - 0.6) * SR)
        f = rng.uniform(140, 320)
        ln = int(rng.uniform(0.15, 0.35) * SR)
        t2 = np.arange(ln) / SR
        croak = signal.sawtooth(2 * np.pi * f * t2) * (0.5 + 0.5 * np.sign(np.sin(2 * np.pi * 22 * t2)))
        croak = bp(croak, 200, 1800) * np.sin(np.pi * t2 / t2[-1]) * rng.uniform(0.3, 0.8)
        x[p:p + ln] += croak
    save_loop("swamp_loop", x, 0.55)
    # grilos (noite)
    x = np.zeros(n)
    for c in range(5):
        f = rng.uniform(4200, 5200)
        rate = rng.uniform(2.5, 4.0)
        chirp = (np.sin(2 * np.pi * rate * tt + rng.uniform(0, 6)) > 0.6).astype(float)
        chirp *= (np.sin(2 * np.pi * 60 * tt) > 0).astype(float)
        x += np.sin(2 * np.pi * f * tt) * lp(chirp, 300) * rng.uniform(0.2, 0.5)
    save_loop("crickets_loop", x, 0.4)
    # feira: murmúrio de vozes (vogais com entonação) + uma risada aqui e ali
    x = np.zeros(n)
    vowels = [[(700, 1.0), (1200, 0.6), (2600, 0.3)], [(300, 1.0), (2300, 0.5), (3000, 0.3)],
              [(500, 1.0), (900, 0.6), (2500, 0.2)], [(400, 1.0), (2000, 0.5), (2600, 0.25)]]
    for i in range(260):
        p = int(rng.uniform(0, d - 0.4) * SR)
        ln = int(rng.uniform(0.08, 0.25) * SR)
        f0 = rng.choice([110, 140, 190, 220]) * rng.uniform(0.9, 1.15)
        t2 = np.arange(ln) / SR
        src = signal.sawtooth(2 * np.pi * np.cumsum(f0 * (1 + 0.1 * np.sin(2 * np.pi * 3 * t2))) / SR)
        v = M.formants(src, vowels[rng.integers(0, 4)], 5.0)
        x[p:p + ln] += v * np.sin(np.pi * t2 / t2[-1]) * rng.uniform(0.1, 0.4)
    x = lp(x, 3000) + bp(noise(d), 200, 1500) * 0.03
    save_loop("market_loop", reverb(x, 0.6, 0.3), 0.5)
    # ferreiro: martelada na bigorna (metal ressonante)
    d3 = 1.2
    t3 = t_axis(d3)
    clang = sum(np.sin(2 * np.pi * f * t3) * np.exp(-t3 * dk) * g for f, dk, g in
                ((1180, 6, 1.0), (2630, 9, 0.6), (3950, 12, 0.4), (5300, 16, 0.25)))
    hit = bp(noise(d3), 2000, 9000) * np.exp(-t3 * 60)
    M.save("forge_hammer", clang + hit, 0.8)


# ---------------------------------------------------------------- bichos

def animals():
    # coruja: dois "hu-hu" graves
    d = 1.6
    tt = t_axis(d)
    x = np.zeros(len(tt))
    for s0, ln in ((0.0, 0.35), (0.55, 0.7)):
        m = (tt >= s0) & (tt < s0 + ln)
        tl = tt[m] - s0
        x[m] = np.sin(2 * np.pi * (390 - 40 * tl / ln) * tl) * np.sin(np.pi * tl / ln) ** 1.5
    M.save("owl", reverb(x, 1.5, 0.4), 0.6)
    # lobo uivando: sobe, segura com vibrato e cai
    d = 3.4
    tt = t_axis(d)
    f = 380 + 260 * np.sin(np.pi * np.clip(tt / 3.0, 0, 1)) ** 0.6 + 8 * np.sin(2 * np.pi * 5 * tt)
    src = np.sin(2 * np.pi * np.cumsum(f) / SR) + 0.3 * np.sin(4 * np.pi * np.cumsum(f) / SR)
    x = src * np.sin(np.pi * np.clip(tt / d, 0, 1)) ** 0.7 + bp(noise(d), 800, 3000) * 0.05
    M.save("wolf_howl", reverb(x, 2.0, 0.45), 0.7)
    # lobo rosnando
    d = 1.2
    tt = t_axis(d)
    g = signal.sawtooth(2 * np.pi * np.cumsum(85 + 15 * np.sin(2 * np.pi * 7 * tt)) / SR)
    x = bp(g, 120, 1500) * (0.6 + 0.4 * np.abs(np.sin(2 * np.pi * 9 * tt))) + bp(noise(d), 200, 1200) * 0.3
    M.save("wolf_growl", x * np.sin(np.pi * tt / d) ** 0.5, 0.7)
    # cervo: latido curto de alarme
    d = 0.45
    tt = t_axis(d)
    x = bp(signal.sawtooth(2 * np.pi * np.cumsum(620 - 300 * tt / d) / SR), 400, 3000) * np.exp(-tt * 9)
    M.save("deer_call", x, 0.6)
    # gaivota
    d = 0.9
    tt = t_axis(d)
    f = 1700 + 600 * np.sin(np.pi * tt / d)
    x = M.formants(signal.sawtooth(2 * np.pi * np.cumsum(f) / SR), [(1800, 1.0), (3200, 0.4)], 4.0)
    M.save("seagull", x * np.sin(np.pi * tt / d) ** 2, 0.5)
    # galo (amanhecer nas vilas)
    d = 1.5
    tt = t_axis(d)
    f = np.interp(tt, [0, 0.15, 0.4, 1.0, 1.5], [500, 750, 820, 760, 420])
    x = M.formants(signal.sawtooth(2 * np.pi * np.cumsum(f) / SR), [(900, 1.0), (1900, 0.5), (3000, 0.2)], 5.0)
    M.save("rooster", x * np.sin(np.pi * np.clip(tt / d, 0, 1)) ** 0.5, 0.55)
    # asas (bando levantando voo)
    d = 1.4
    tt = t_axis(d)
    x = bp(noise(d), 300, 2500) * (0.5 + 0.5 * np.sin(2 * np.pi * 11 * tt)) ** 2 * np.exp(-tt * 1.6)
    M.save("wings_flock", x, 0.6)


# ---------------------------------------------------------------- música

NOTE = {n: i for i, n in enumerate(["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"])}


def hz(name, octave):
    return 440.0 * 2 ** ((NOTE[name] + 12 * (octave + 1) - 69) / 12)


def pluck(f, d, bright=0.5):
    """Karplus-Strong (alaúde/harpa)."""
    n = int(d * SR)
    p = max(int(SR / f), 2)
    buf = rng.uniform(-1, 1, p)
    out = np.zeros(n)
    for i in range(n):
        out[i] = buf[i % p]
        buf[i % p] = (buf[i % p] + buf[(i + 1) % p]) * 0.5 * (0.993 + bright * 0.006)
    return out * np.exp(-np.linspace(0, 3, n))


def pad(freqs, d, attack=2.0):
    tt = t_axis(d)
    x = np.zeros(len(tt))
    for f in freqs:
        for det in (-0.004, 0.0, 0.005):
            x += signal.sawtooth(2 * np.pi * f * (1 + det) * tt + rng.uniform(0, 6))
    x = lp(x, 900)
    e = np.minimum(1, tt / attack) * np.minimum(1, (d - tt) / attack)
    return x * e / len(freqs)


def drum(d, f0=70, decay=12):
    tt = t_axis(d)
    return np.sin(2 * np.pi * np.cumsum(f0 * (1 + 1.5 * np.exp(-tt * 30))) / SR) * np.exp(-tt * decay) + \
        bp(noise(d), 100, 900) * np.exp(-tt * 40) * 0.4


def place(track, x, at):
    p = int(at * SR)
    ln = min(len(x), len(track) - p)
    if ln > 0:
        track[p:p + ln] += x[:ln]


def music():
    # exploração (dia): ré dórico, cordas largas + alaúde dedilhado + tambor de mão espaçado
    bar = 3.2
    chords = [["D", "A", "F"], ["C", "G", "E"], ["G", "D", "B"], ["A", "E", "C"], ["D", "A", "F"], ["F", "C", "A"],
              ["G", "D", "B"], ["A", "E", "C#"]]
    d = bar * len(chords)
    tr = np.zeros(int(d * SR) + SR)
    for i, ch in enumerate(chords):
        place(tr, pad([hz(ch[0], 2), hz(ch[1], 3), hz(ch[2], 3)], bar + 1.5, 1.2) * 0.5, i * bar)
        arp = [hz(ch[0], 3), hz(ch[1], 3), hz(ch[2], 4), hz(ch[1], 4)]
        for k in range(6):
            if rng.uniform() < 0.82:
                place(tr, pluck(arp[k % 4], 1.6) * 0.35, i * bar + k * bar / 6)
        if i % 2 == 1:
            place(tr, drum(0.6, 90, 14) * 0.25, i * bar)
    M._save_raw("music_explore", reverb(tr[: int(d * SR)], 2.2, 0.4), 0.6)
    # noite: harpa lenta e um bordão grave
    bar = 4.0
    chords = [["A", "E", "C"], ["F", "C", "A"], ["G", "D", "B"], ["E", "B", "G"]] * 2
    d = bar * len(chords)
    tr = np.zeros(int(d * SR) + SR)
    place(tr, pad([hz("A", 1), hz("E", 2)], d, 4.0) * 0.4, 0.0)
    for i, ch in enumerate(chords):
        notes = [hz(ch[0], 4), hz(ch[1], 4), hz(ch[2], 5)]
        for k in range(3):
            if rng.uniform() < 0.75:
                place(tr, pluck(notes[(k + i) % 3], 2.5, 0.2) * 0.3, i * bar + k * bar / 3 + rng.uniform(0, 0.2))
    M._save_raw("music_night", reverb(tr[: int(d * SR)], 3.0, 0.5), 0.5)
    # cidade: sol mixolídio alegre, alaúde rápido + flauta + pandeiro
    bar = 2.4
    chords = [["G", "D", "B"], ["F", "C", "A"], ["C", "G", "E"], ["G", "D", "B"]] * 3
    d = bar * len(chords)
    tr = np.zeros(int(d * SR) + SR)
    melody = ["D", "E", "F", "G", "A", "G", "E", "D", "C", "D", "B", "G"]
    for i, ch in enumerate(chords):
        for k in range(8):
            f = [hz(ch[0], 3), hz(ch[2], 3), hz(ch[1], 4), hz(ch[2], 4)][k % 4]
            place(tr, pluck(f, 0.9, 0.7) * 0.28, i * bar + k * bar / 8)
        for k in range(4):
            place(tr, bp(noise(0.12), 3000, 9000) * np.exp(-t_axis(0.12) * 35) * 0.12, i * bar + k * bar / 4 + bar / 8)
        if i % 2 == 0:
            nt = melody[(i // 2) % len(melody)]
            tt = t_axis(bar * 2)
            f = hz(nt, 5) * (1 + 0.006 * np.sin(2 * np.pi * 5 * tt))
            fl = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.minimum(1, tt / 0.1) * np.exp(-tt * 0.6)
            place(tr, fl * 0.15, i * bar)
    M._save_raw("music_town", reverb(tr[: int(d * SR)], 1.4, 0.3), 0.55)
    # combate: tambores graves, cordas em ostinato e acordes de metal
    bar = 1.8
    d = bar * 12
    tr = np.zeros(int(d * SR) + SR)
    for i in range(12):
        for k, (at, f0) in enumerate(((0, 60), (0.45, 75), (0.9, 60), (1.2, 90), (1.35, 60))):
            place(tr, drum(0.7, f0, 9) * 0.6, i * bar + at)
        root = [hz("D", 2), hz("D", 2), hz("A#", 1), hz("C", 2)][(i // 3) % 4]
        for k in range(8):
            tt = t_axis(bar / 8)
            st = lp(signal.sawtooth(2 * np.pi * root * (2 if k % 2 else 1) * tt), 1400) * np.exp(-tt * 10)
            place(tr, st * 0.25, i * bar + k * bar / 8)
        if i % 3 == 0:
            place(tr, pad([root * 2, root * 3, root * 4], bar * 1.5, 0.08) * 0.35, i * bar)
    M._save_raw("music_combat", reverb(tr[: int(d * SR)], 1.0, 0.25), 0.7)


def steps():
    """Passos por superfície: areia, neve, madeira (assoalho/píer), pedra e lama."""
    r = np.random.default_rng(77)
    for k in range(4):
        d = 0.26
        t = t_axis(d)
        n = len(t)
        # areia: chiado macio que escorrega
        x = r.uniform(-1, 1, n) * np.exp(-t / 0.06) * (1 - np.exp(-t / 0.008))
        x = bp(x, 700 + k * 90, 4200) * 0.8 + lp(r.uniform(-1, 1, n), 500) * np.exp(-t / 0.04) * 0.5
        M._save_raw(f"step_sand_{k}", x, 0.5)
        # neve: estalidos densos (cristais esmagados)
        clicks = (r.uniform(0, 1, n) > 0.93).astype(float) * r.uniform(-1, 1, n)
        y = (bp(clicks, 1500, 6000) * 1.4 + lp(r.uniform(-1, 1, n), 900) * 0.6) * np.exp(-t / 0.09) * (1 - np.exp(-t / 0.012))
        M._save_raw(f"step_snow_{k}", y, 0.55)
        # madeira: baque grave + batida oca
        f0 = 95 + k * 12
        z = np.sin(2 * np.pi * f0 * t) * np.exp(-t / 0.05) + bp(r.uniform(-1, 1, n), 500, 1800) * np.exp(-t / 0.018) * 0.7
        M._save_raw(f"step_wood_{k}", z, 0.6)
        # lama: chupão (filtro que sobe) + estalo molhado
        sweep = np.zeros(n)
        nz = r.uniform(-1, 1, n)
        for i, (lo, hi) in enumerate([(200, 500), (350, 900), (500, 1400)]):
            seg = slice(i * n // 3, (i + 1) * n // 3)
            sweep[seg] = bp(nz, lo, hi)[seg]
        w = sweep * np.exp(-t / 0.08) * (1 - np.exp(-t / 0.02))
        M._save_raw(f"step_mud_{k}", w, 0.55)


def town_sounds():
    """Sino da igreja (badaladas) e carroça (rodas de madeira rangendo, cascos ao fundo)."""
    d = 6.0
    t = t_axis(d)
    bell = np.zeros(len(t))
    for start in (0.0, 2.0, 4.0):
        tt = np.clip(t - start, 0, None)
        on = (t >= start).astype(float)
        for ratio, amp, dec in ((1.0, 1.0, 2.2), (2.0, 0.5, 1.4), (2.76, 0.35, 1.0), (5.4, 0.15, 0.5)):
            bell += on * amp * np.sin(2 * np.pi * 220 * ratio * tt) * np.exp(-tt / dec)
    M._save_raw("church_bell", reverb(bell, 2.0, 0.4), 0.6)
    d = 6.0
    t = t_axis(d)
    creak = np.zeros(len(t))
    for k in range(6):
        c0 = k * 1.0 + 0.2
        tt = t - c0
        m = (tt > 0) & (tt < 0.5)
        creak[m] += np.sin(2 * np.pi * (300 + 160 * np.sin(tt[m] * 9)) * tt[m]) * np.exp(-tt[m] / 0.25)
    rumble = lp(noise(d), 180) * 0.5
    save_loop("cart_loop", bp(creak, 200, 2000) * 0.5 + rumble, 0.5)


if __name__ == "__main__":
    os.makedirs(M.OUT, exist_ok=True)
    if os.environ.get("ONLY") == "town":
        steps()
        town_sounds()
        sys.exit(0)
    if os.environ.get("SKIP_WEATHER") != "1":
        weather()
    regions()
    animals()
    music()

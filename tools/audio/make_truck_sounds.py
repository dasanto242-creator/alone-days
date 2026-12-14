"""Sons da CAMINHONETE (v1.1), por síntese. Motor diesel 4 cilindros em camadas que o jogo mistura
pela rotação (marcha lenta / médio / alto), turbo, pneus por tipo de chão, vento, água, suspensão,
câmbio, partida e desligar, portas, tampa da caçamba, capô e buzina de dois tons.

Laços (sufixo _loop) são emendados sem clique: comprimento = número inteiro de ciclos do motor e
as pontas cruzam (crossfade circular).

Uso: python3 tools/audio/make_truck_sounds.py
"""
import os
import sys
import wave

import numpy as np

sys.path.insert(0, os.path.dirname(__file__))
import make_sounds as M  # noqa: E402

SR = M.SR
rng = np.random.default_rng(2207)
bp, lp, hp, env, noise, save = M.bp, M.lp, M.hp, M.env, M.noise, M.save


def save_loop(name, x, peak=0.85, xfade=0.06):
    """Grava um laço: as últimas `xfade` s cruzam com as primeiras (sem fade de entrada/saída)."""
    x = np.asarray(x, dtype=float)
    k = int(xfade * SR)
    head = x[:k].copy()
    tail = x[-k:]
    ramp = np.linspace(0.0, 1.0, k)
    x = x[:-k].copy()
    x[:k] = head * ramp + tail * (1.0 - ramp)
    x = x / (np.max(np.abs(x)) + 1e-9) * peak
    data = (np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(os.path.join(M.OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())
    print(f"{name:16s} {len(x) / SR:5.2f} s (laço)")


def _firing(rpm, cycles, rough=0.25, clatter=0.35, body=1.0):
    """Trem de explosões de um diesel 4 cilindros: cada explosão = baque grave + estalo (bico/válvula).
    `cycles` ciclos completos (2 voltas cada) + sobra para o crossfade."""
    cyc = 120.0 / rpm                   # s por ciclo (4 tempos = 2 voltas)
    fire = cyc / 4.0
    d = cyc * cycles + 0.06
    n = int(d * SR)
    x = np.zeros(n)
    # cada cilindro tem seu "jeito" (a mesma sequência se repete todo ciclo: laço sem costura)
    amp = rng.uniform(1.0 - rough, 1.0, 4)
    tone = rng.uniform(0.9, 1.1, 4)
    k = 0
    t0 = 0.0
    while t0 < d:
        i = int(t0 * SR)
        c = k % 4
        m = min(int(fire * 1.6 * SR), n - i)
        if m <= 0:
            break
        tt = np.arange(m) / SR
        thump = np.sin(2 * np.pi * (70.0 + rpm * 0.02) * tone[c] * tt) * np.exp(-tt * (28.0 + rpm * 0.01))
        thump += 0.5 * np.sin(2 * np.pi * (140.0 + rpm * 0.04) * tone[c] * tt) * np.exp(-tt * 45.0)
        x[i:i + m] += thump * amp[c] * body
        # estalo metálico do diesel (bico injetor)
        cm = min(int(0.006 * SR), n - i)
        if cm > 0:
            ct = np.arange(cm) / SR
            x[i:i + cm] += clatter * np.sin(2 * np.pi * 2600 * tone[c] * ct) * np.exp(-ct * 900) * amp[c]
        k += 1
        t0 = k * fire
    return x, d


def engine_layer(name, rpm, seconds, rough, clatter, breath):
    cyc = 120.0 / rpm
    cycles = max(1, int(round(seconds / cyc)))
    x, d = _firing(rpm, cycles, rough, clatter)
    n = len(x)
    # escape: o ronco "embolado" (passa-baixa) + ar entrando no filtro (chiado que sobe com o giro)
    x = lp(x, 900 + rpm * 0.25) + 0.35 * bp(x, 120, 400)
    hiss = bp(noise(d), 800 + rpm * 0.4, 3500 + rpm * 0.8) * breath
    # o chiado pulsa junto com as explosões (mesmo período: continua sem costura)
    t = np.arange(n) / SR
    puls = 0.6 + 0.4 * np.sin(2 * np.pi * (4.0 / cyc) * t) ** 2
    x = x + hiss * puls
    save_loop(name, x, 0.85)


def turbo_loop():
    d = 1.06
    n = int(d * SR)
    t = np.arange(n) / SR
    # frequências inteiras (Hz) num laço de 1 s: emenda sem clique
    w = np.sin(2 * np.pi * 3100 * t) + 0.35 * np.sin(2 * np.pi * 6200 * t) + 0.2 * np.sin(2 * np.pi * 4700 * t)
    w *= 0.85 + 0.15 * np.sin(2 * np.pi * 3 * t)
    x = w * 0.25 + bp(noise(d), 2500, 7000) * 0.5
    save_loop("truck_turbo_loop", x, 0.6)


def turbo_blow():
    d = 0.55
    n = int(d * SR)
    x = bp(noise(d), 1500, 7500) * env(n, 0.01, 0.4)
    t = np.arange(n) / SR
    x += 0.2 * np.sin(2 * np.pi * (4200 - 3000 * t / d) * t) * env(n, 0.005, 0.3)
    save("truck_turbo_blow", x, 0.55)


def _rev(rpms, d, rough=0.3, clatter=0.35):
    """Explosões com rotação variável no tempo (partida, desligar). rpms(t) em rpm."""
    n = int(d * SR)
    x = np.zeros(n)
    t0 = 0.0
    k = 0
    amp = rng.uniform(1.0 - rough, 1.0, 4)
    while True:
        r = rpms(t0)
        if r < 60:
            t0 += 0.02
            if t0 >= d:
                break
            continue
        fire = 30.0 / r
        i = int(t0 * SR)
        if i >= n:
            break
        m = min(int(0.09 * SR), n - i)
        tt = np.arange(m) / SR
        x[i:i + m] += (np.sin(2 * np.pi * 75 * tt) * np.exp(-tt * 30) + 0.4 * np.sin(2 * np.pi * 150 * tt) * np.exp(-tt * 50)) * amp[k % 4]
        cm = min(int(0.006 * SR), n - i)
        ct = np.arange(cm) / SR
        x[i:i + cm] += clatter * np.sin(2 * np.pi * 2500 * ct) * np.exp(-ct * 900)
        k += 1
        t0 += fire
    return lp(x, 1200)


def engine_start():
    d = 2.3
    n = int(d * SR)
    t = np.arange(n) / SR
    # motor de arranque: zumbido com os pistões comprimindo (~3 compressões/s por cilindro)
    crank_d = 0.95
    cm = int(crank_d * SR)
    ct = t[:cm]
    crank = (np.sin(2 * np.pi * 310 * ct) * 0.25 + bp(noise(crank_d), 300, 1800) * 0.3) * (0.6 + 0.4 * np.abs(np.sin(2 * np.pi * 6.5 * ct)))
    x = np.zeros(n)
    x[:cm] += crank * env(cm, 0.02, 0.05, 1.0)

    def rpm(tt):
        if tt < crank_d:
            return 0.0
        u = tt - crank_d
        return 780 + 700 * np.exp(-((u - 0.35) / 0.25) ** 2) if u < 0.35 else 780 + 700 * np.exp(-((u - 0.35) / 0.4) ** 2)
    x += _rev(rpm, d) * 1.1
    save("truck_start", x, 0.85)


def engine_stop():
    d = 1.3
    x = _rev(lambda tt: max(0.0, 780 * (1.0 - tt / 0.75)), d)
    n = len(x)
    x += bp(noise(d), 60, 300) * env(n, 0.01, 0.9) * 0.3   # o motor sacode e para
    save("truck_stop", x, 0.75)


def gear_shift():
    d = 0.3
    n = int(d * SR)
    t = np.arange(n) / SR
    x = np.sin(2 * np.pi * 180 * t) * np.exp(-t * 40) * 0.6
    x += bp(noise(d), 1200, 4000) * np.exp(-t * 60) * 0.5
    x[int(0.08 * SR):] += (np.sin(2 * np.pi * 240 * t[: n - int(0.08 * SR)]) * np.exp(-t[: n - int(0.08 * SR)] * 50)) * 0.5
    save("truck_gear", x, 0.6)


def _grains(d, rate, lo, hi, dur=(0.004, 0.02)):
    """Pedrinhas: grãos curtos espalhados de forma circular (o laço não tem costura)."""
    n = int(d * SR)
    x = np.zeros(n)
    count = int(rate * d)
    for _ in range(count):
        i = rng.integers(0, n)
        m = int(rng.uniform(*dur) * SR)
        g = rng.standard_normal(m) * np.exp(-np.arange(m) / SR * rng.uniform(150, 500)) * rng.uniform(0.3, 1.0)
        idx = (i + np.arange(m)) % n
        x[idx] += g
    return bp(x, lo, hi)


def road_loops():
    d = 1.3
    gravel = _grains(d, 900, 700, 6000) + lp(M.brown(d), 300) * 0.6
    save_loop("truck_gravel_loop", gravel, 0.7)
    tarmac = lp(M.brown(d), 250) * 1.2 + bp(noise(d), 600, 2200) * 0.25
    save_loop("truck_road_loop", tarmac, 0.6)
    mud = _grains(d, 220, 150, 1200, (0.02, 0.06)) + lp(M.brown(d), 200) * 0.8
    save_loop("truck_mud_loop", mud, 0.65)
    sand = bp(noise(d), 1500, 7000) * 0.5 + _grains(d, 1600, 3000, 8000, (0.002, 0.006)) * 0.6
    save_loop("truck_sand_loop", sand, 0.55)
    t = np.arange(int(d * SR)) / SR
    water = bp(noise(d), 300, 3500) * (0.5 + 0.5 * np.abs(np.sin(2 * np.pi * 3 * t))) + _grains(d, 300, 500, 4000, (0.01, 0.04))
    save_loop("truck_water_loop", water, 0.7)


def wind_loop():
    d = 2.06
    t = np.arange(int(d * SR)) / SR
    x = bp(noise(d), 250, 1600) * (0.7 + 0.3 * np.sin(2 * np.pi * 0.5 * t)) + lp(M.brown(d), 120) * 0.5
    save_loop("truck_wind_loop", x, 0.6, xfade=0.2)


def suspension():
    d = 0.45
    n = int(d * SR)
    t = np.arange(n) / SR
    x = np.sin(2 * np.pi * 55 * t) * np.exp(-t * 14) + 0.5 * np.sin(2 * np.pi * 110 * t) * np.exp(-t * 22)
    # chapa e ferragem chacoalhando
    x += _grains(d, 120, 1500, 6000, (0.003, 0.01))[:n] * np.exp(-t * 9) * 0.6
    save("truck_thump", x, 0.8)


def doors():
    d = 0.6
    n = int(d * SR)
    t = np.arange(n) / SR
    # fechar: baque surdo da porta pesada + clique da fechadura + vidro vibrando
    close = np.sin(2 * np.pi * 70 * t) * np.exp(-t * 18) + 0.6 * np.sin(2 * np.pi * 160 * t) * np.exp(-t * 30)
    close += bp(noise(d), 300, 1500) * np.exp(-t * 40) * 0.7
    li = int(0.03 * SR)
    close[li:li + 200] += np.sin(2 * np.pi * 3800 * np.arange(200) / SR) * np.exp(-np.arange(200) / SR * 700) * 0.6
    close += bp(noise(d), 3000, 8000) * np.exp(-t * 25) * 0.15
    save("truck_door_close", close, 0.9)
    # abrir: trinco + dobradiça
    d2 = 0.5
    n2 = int(d2 * SR)
    t2 = np.arange(n2) / SR
    op = np.zeros(n2)
    op[:300] += np.sin(2 * np.pi * 3000 * t2[:300]) * np.exp(-t2[:300] * 600)
    hinge = np.sin(2 * np.pi * (500 + 300 * t2) * t2) * env(n2, 0.05, 0.3) * 0.15
    op += hinge + bp(noise(d2), 500, 2500) * env(n2, 0.02, 0.2) * 0.2
    save("truck_door_open", op, 0.6)


def tailgate():
    d = 0.9
    n = int(d * SR)
    t = np.arange(n) / SR
    x = np.zeros(n)
    # corrente/cabos esticando e a tampa batendo no batente: clang metálico
    for at, f, a in ((0.0, 900, 0.5), (0.22, 420, 1.0), (0.3, 1300, 0.4)):
        i = int(at * SR)
        m = n - i
        tt = np.arange(m) / SR
        x[i:] += a * (np.sin(2 * np.pi * f * tt) + 0.5 * np.sin(2 * np.pi * f * 2.76 * tt)) * np.exp(-tt * 9)
    x += _grains(d, 60, 2000, 7000, (0.004, 0.01))[:n] * np.exp(-t * 4) * 0.4
    save("truck_tailgate", x, 0.85)
    d2 = 0.55
    n2 = int(d2 * SR)
    t2 = np.arange(n2) / SR
    hood = np.sin(2 * np.pi * 65 * t2) * np.exp(-t2 * 15) + 0.4 * (np.sin(2 * np.pi * 520 * t2) * np.exp(-t2 * 20))
    save("truck_hood", hood, 0.85)


def horn():
    d = 0.9
    n = int(d * SR)
    t = np.arange(n) / SR
    x = np.zeros(n)
    for f in (415.0, 500.0):
        ph = 2 * np.pi * f * t
        x += np.sign(np.sin(ph)) * 0.5 + np.sin(ph) * 0.5
    x = bp(x, 300, 3000)
    x = M.formants(x, [(900, 1.0), (1700, 0.6), (2600, 0.3)], q=4.0) if hasattr(M, "formants") else x
    x *= env(n, 0.01, 0.05, 1.0)
    save("horn", x, 0.75)


def main():
    engine_layer("truck_idle_loop", 780, 1.2, rough=0.35, clatter=0.55, breath=0.08)
    engine_layer("truck_mid_loop", 1700, 1.2, rough=0.2, clatter=0.35, breath=0.18)
    engine_layer("truck_high_loop", 3000, 1.2, rough=0.12, clatter=0.25, breath=0.3)
    turbo_loop()
    turbo_blow()
    engine_start()
    engine_stop()
    gear_shift()
    road_loops()
    wind_loop()
    suspension()
    doors()
    tailgate()
    horn()


if __name__ == "__main__":
    main()

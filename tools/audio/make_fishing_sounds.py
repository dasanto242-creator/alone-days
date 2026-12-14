"""Sons da pescaria (v1.0), por síntese:
  whoosh      vara cortando o ar no arremesso
  reel_drag   fricção do molinete soltando linha (zumbido/catraca)
  reel_crank  molinete recolhendo (cliques rápidos)
  bell        guizo da pesca de fundo
  snap        linha arrebentando (estalo seco)
  fish_flop   peixe se debatendo na mão/no chão
  cooler_lid  tampa do cooler (plástico oco)
  ice_pour    gelo caindo no cooler
  horn        buzina da caminhonete
Uso: python3 tools/audio/make_fishing_sounds.py
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(__file__))
import make_sounds as M  # noqa: E402

SR = M.SR
rng = np.random.default_rng(1001)
bp, lp, hp, env, noise, save = M.bp, M.lp, M.hp, M.env, M.noise, M.save


def whoosh():
    d = 0.45
    n = int(d * SR)
    t = np.arange(n) / SR
    x = noise(d)
    # banda que sobe e desce (a ponta da vara passando)
    a = np.sin(np.pi * t / d) ** 2
    x = bp(x, 500, 3500) * a
    save("whoosh", x, 0.6)


def reel_drag():
    d = 0.22
    n = int(d * SR)
    t = np.arange(n) / SR
    x = np.zeros(n)
    # catraca: cliques a ~70/s com zumbido de metal
    step = int(SR / 70)
    for i in range(0, n, step):
        m = min(int(0.006 * SR), n - i)
        tt = np.arange(m) / SR
        x[i:i + m] += np.sin(2 * np.pi * 3200 * tt) * np.exp(-tt * 900) * rng.uniform(0.6, 1.0)
    x += bp(noise(d), 2000, 6000) * 0.25
    x *= env(n, 0.005, 0.05)
    save("reel_drag", x, 0.55)


def reel_crank():
    d = 0.3
    n = int(d * SR)
    x = np.zeros(n)
    step = int(SR / 28)
    for i in range(0, n, step):
        m = min(int(0.008 * SR), n - i)
        tt = np.arange(m) / SR
        x[i:i + m] += np.sin(2 * np.pi * 2400 * tt) * np.exp(-tt * 700)
    x += lp(noise(d), 600) * 0.15
    save("reel_crank", x, 0.4)


def bell():
    d = 1.2
    n = int(d * SR)
    t = np.arange(n) / SR
    x = np.zeros(n)
    for k in range(3):
        t0 = int(k * 0.16 * SR)
        tt = t[: n - t0]
        s = (np.sin(2 * np.pi * 2650 * tt) + 0.6 * np.sin(2 * np.pi * 4100 * tt) + 0.3 * np.sin(2 * np.pi * 6200 * tt))
        s *= np.exp(-tt * 7.0) * (1.0 - k * 0.25)
        x[t0:] += s
    save("bell", x, 0.5)


def snap():
    d = 0.35
    n = int(d * SR)
    x = hp(noise(d), 1500) * env(n, 0.0003, 0.03) * 1.5
    tt = np.arange(n) / SR
    x += np.sin(2 * np.pi * 180 * tt) * np.exp(-tt * 40) * 0.4
    save("snap", x, 0.8)


def fish_flop():
    d = 0.9
    n = int(d * SR)
    x = np.zeros(n)
    for k in range(6):
        t0 = int(rng.uniform(0.0, 0.75) * SR)
        m = int(0.07 * SR)
        s = lp(noise(0.07), 900) * env(m, 0.001, 0.03) * rng.uniform(0.5, 1.0)
        s += bp(noise(0.07), 2000, 5000) * env(m, 0.0005, 0.01) * 0.3
        e = min(n, t0 + m)
        x[t0:e] += s[: e - t0]
    save("fish_flop", x, 0.6)


def cooler_lid():
    d = 0.4
    n = int(d * SR)
    tt = np.arange(n) / SR
    x = lp(noise(d), 1200) * env(n, 0.001, 0.08)
    x += np.sin(2 * np.pi * 210 * tt) * np.exp(-tt * 30) * 0.5
    save("cooler_lid", x, 0.6)


def ice_pour():
    d = 1.4
    n = int(d * SR)
    x = np.zeros(n)
    for k in range(90):
        t0 = int(rng.uniform(0.0, 1.2) * SR)
        m = int(0.02 * SR)
        tt = np.arange(m) / SR
        f = rng.uniform(1800, 4200)
        s = np.sin(2 * np.pi * f * tt) * np.exp(-tt * rng.uniform(150, 300)) * rng.uniform(0.2, 0.6)
        e = min(n, t0 + m)
        x[t0:e] += s[: e - t0]
    x += hp(noise(d), 3000) * 0.05
    save("ice_pour", x, 0.6)


def horn():
    d = 0.6
    n = int(d * SR)
    tt = np.arange(n) / SR
    x = np.sign(np.sin(2 * np.pi * 420 * tt)) * 0.4 + np.sign(np.sin(2 * np.pi * 520 * tt)) * 0.35
    x = lp(x, 2500) * env(n, 0.01, 0.06)
    save("horn", x, 0.5)


if __name__ == "__main__":
    for f in (whoosh, reel_drag, reel_crank, bell, snap, fish_flop, cooler_lid, ice_pour, horn):
        f()
    print("ok")

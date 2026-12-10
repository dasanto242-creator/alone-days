"""Sons do realismo (v0.9), por síntese:
  pot_break   pote de barro quebrando: estalo seco + cacos tilintando e rolando
  prop_tumble balde/cesto de madeira tombando e rolando
  rustle_0..2 mato/arbusto roçando no corpo
  body_fall   corpo caindo sentado no chão (baque abafado)
Uso: python3 tools/audio/make_real_sounds.py
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(__file__))
import make_sounds as M  # noqa: E402

SR = M.SR
rng = np.random.default_rng(909)
bp, lp, hp, env, noise, save = M.bp, M.lp, M.hp, M.env, M.noise, M.save


def pot_break():
    d = 1.1
    n = int(d * SR)
    x = np.zeros(n)
    crack = bp(noise(0.08), 900, 6000) * env(int(0.08 * SR), 0.0005, 0.02) * 2.0
    x[:len(crack)] += crack
    thud = lp(noise(0.12), 260) * env(int(0.12 * SR), 0.001, 0.05) * 1.6
    x[:len(thud)] += thud
    # cacos: estalinhos agudos espalhados, cada um com um tom de barro
    for k in range(34):
        t0 = int(rng.uniform(0.01, 0.9) ** 1.6 * SR)
        f = rng.uniform(1800, 5200)
        m = int(0.03 * SR)
        tt = np.arange(m) / SR
        c = np.sin(2 * np.pi * f * tt) * np.exp(-tt * rng.uniform(90, 200)) * rng.uniform(0.2, 0.6)
        c *= np.exp(-t0 / SR * 2.2)
        e = min(n, t0 + m)
        x[t0:e] += c[:e - t0]
    save("pot_break", x, 0.8)


def prop_tumble():
    d = 0.9
    n = int(d * SR)
    x = np.zeros(n)
    for k, t in enumerate([0.0, 0.18, 0.33, 0.45, 0.55, 0.63]):
        t0 = int(t * SR)
        m = int(0.1 * SR)
        knock = bp(noise(0.1), 300, 1800) * env(m, 0.001, 0.03) * (1.0 - k * 0.14)
        e = min(n, t0 + m)
        x[t0:e] += knock[:e - t0]
    roll = bp(noise(d), 200, 900) * np.linspace(0.25, 0.0, n)
    save("prop_tumble", x + roll * 0.4, 0.7)


def rustle():
    for i in range(3):
        d = 0.5 + i * 0.1
        n = int(d * SR)
        base = bp(noise(d), 1800, 7000) * env(n, 0.06, 0.35)
        twig = (rng.uniform(0, 1, n) > 0.985) * bp(noise(d), 2500, 6000) * 0.8
        save(f"rustle_{i}", base * 0.6 + twig * env(n, 0.01, 0.3), 0.45)


def body_fall():
    d = 0.5
    n = int(d * SR)
    thud = lp(noise(d), 160) * env(n, 0.002, 0.09) * 2.0
    cloth = bp(noise(d), 600, 3000) * env(n, 0.01, 0.12) * 0.5
    save("body_fall", thud + cloth, 0.8)


if __name__ == "__main__":
    pot_break()
    prop_tumble()
    rustle()
    body_fall()

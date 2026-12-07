"""Sons da caça e do assado: faca cortando couro e carne, couro sendo arrancado, carne crua
caindo no couro e o chiado da gordura pingando no fogo (loop). Síntese pura.

Uso: python3 tools/audio/make_hunt_sounds.py [pasta de saída]
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_sounds as M  # noqa: E402
from make_sounds import SR, bp, env, lp, mix, noise, rng, save  # noqa: E402

if len(sys.argv) > 1:
    M.OUT = sys.argv[1]


def main():
    # faca: passada úmida (ruído médio que desliza de tom) com um estalo de fibra no fim
    d = 0.32
    n = int(d * SR)
    x = noise(d)
    out = np.zeros(n)
    for i in range(6):
        seg = slice(int(i * n / 6), int((i + 1) * n / 6))
        out[seg] = bp(x[seg], 900 + i * 260, 3200 + i * 380)
    wet = lp(noise(d), 500) * env(n, 0.01, 0.2) * 0.5
    save("knife_cut", out * env(n, 0.02, 0.26) + wet, 0.42)
    # couro arrancado: rasgo granulado (estalinhos aleatórios sobre ruído grave), 0,9 s
    d = 0.9
    n = int(d * SR)
    base = bp(noise(d), 250, 1600) * env(n, 0.08, 0.7, 0.5)
    clicks = np.zeros(n)
    for _ in range(70):
        i = int(rng.uniform(0, n - 400))
        k = bp(noise(0.008), 1500, 6000)
        clicks[i:i + len(k)] += k * rng.uniform(0.3, 1.0)
    save("hide_tear", base + clicks * env(n, 0.05, 0.8, 0.6) * 0.6, 0.45)
    # carne crua caindo no couro: baque mole
    d = 0.22
    n = int(d * SR)
    save("meat_drop", lp(noise(d), 380) * env(n, 0.002, 0.12) + bp(noise(d), 600, 1800) * env(n, 0.001, 0.05) * 0.3, 0.5)
    # gordura chiando no fogo (loop de 2 s): chiado agudo contínuo + estalos de gota
    d = 2.0
    n = int(d * SR)
    hiss = bp(noise(d), 2500, 9000) * (0.55 + 0.45 * np.abs(np.sin(np.linspace(0, 9 * np.pi, n))) ** 3)
    pops = np.zeros(n)
    for _ in range(26):
        i = int(rng.uniform(0, n - 900))
        k = bp(noise(0.02), 1200, 7000) * env(int(0.02 * SR), 0.0005, 0.012)
        pops[i:i + len(k)] += k * rng.uniform(0.5, 1.2)
    loop = hiss * 0.5 + pops
    # emenda o fim no começo (sem clique no loop)
    f = int(0.05 * SR)
    loop[-f:] = loop[-f:] * np.linspace(1, 0, f) + loop[:f] * np.linspace(0, 1, f)
    save("sizzle_loop", loop[:-f] if False else loop, 0.35)


if __name__ == "__main__":
    main()

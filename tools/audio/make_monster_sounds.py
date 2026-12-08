"""Sons dos monstros das masmorras (síntese pura):
- skeleton_hurt_0..2: chocalho de ossos (estalos secos de madeira/osso batendo em sequência);
- golem_hurt_0..1: pedra rangendo e lascando (ronco grave com estilhaços);
- crawler_hurt_0..1: guincho da fera (chiado agudo que sobe e desce com aspereza);
- monster_death: desmoronar (ossos/pedra caindo, longo).

Uso: python3 tools/audio/make_monster_sounds.py [pasta de saída]
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_sounds as M  # noqa: E402
from make_sounds import SR, bp, env, lp, noise, rng, save  # noqa: E402

if len(sys.argv) > 1:
    M.OUT = sys.argv[1]


def clack(freq_lo, freq_hi, dur=0.035):
    n = int(dur * SR)
    return bp(noise(dur), freq_lo, freq_hi) * env(n, 0.0004, dur * 0.6)


def main():
    for v in range(3):
        d = 0.5
        n = int(d * SR)
        out = np.zeros(n)
        t = 0.0
        while t < 0.36:
            i = int(t * SR)
            k = clack(1200 + rng.uniform(-300, 600), 5200 + rng.uniform(-800, 1500), rng.uniform(0.02, 0.045))
            out[i:i + len(k)] += k * rng.uniform(0.5, 1.0) * (1.0 - t * 1.6)
            t += rng.uniform(0.018, 0.06)
        hol = bp(noise(d), 250, 900) * env(n, 0.005, 0.18) * 0.35   # oco do crânio
        save("skeleton_hurt_%d" % v, out + hol, 0.55)
    for v in range(2):
        d = 0.7
        n = int(d * SR)
        grind = lp(noise(d), 160 + v * 40) * env(n, 0.03, 0.55) * 1.4
        chips = np.zeros(n)
        for _ in range(18):
            i = int(rng.uniform(0, n * 0.5))
            k = clack(1800, 7000, 0.02)
            chips[i:i + len(k)] += k * rng.uniform(0.3, 0.8)
        crack = bp(noise(0.08), 300, 2500) * env(int(0.08 * SR), 0.001, 0.07)
        out = grind + chips
        out[:len(crack)] += crack * 1.2
        save("golem_hurt_%d" % v, out, 0.6)
    for v in range(2):
        d = 0.55
        n = int(d * SR)
        tt = np.arange(n) / SR
        f0 = 900 + 500 * np.sin(np.pi * tt / d) + v * 180
        ph = 2 * np.pi * np.cumsum(f0) / SR
        tone = np.sign(np.sin(ph)) * 0.3 + np.sin(ph * 2.01) * 0.3
        rasp = bp(noise(d), 2000, 7000) * 0.6
        out = (tone * (0.6 + 0.4 * np.sin(tt * 90)) + rasp) * env(n, 0.02, 0.45)
        save("crawler_hurt_%d" % v, bp(out, 500, 8000), 0.45)
    d = 1.4
    n = int(d * SR)
    out = np.zeros(n)
    t = 0.0
    while t < 1.1:
        i = int(t * SR)
        k = clack(700 + rng.uniform(0, 900), 4000 + rng.uniform(0, 2500), rng.uniform(0.03, 0.07))
        out[i:i + len(k)] += k * rng.uniform(0.3, 1.0) * (1.2 - t)
        t += rng.uniform(0.02, 0.09) * (1.0 + t)
    thud = lp(noise(0.3), 200) * env(int(0.3 * SR), 0.005, 0.25)
    out[int(0.15 * SR):int(0.15 * SR) + len(thud)] += thud * 1.2
    save("monster_death", out, 0.6)


if __name__ == "__main__":
    main()

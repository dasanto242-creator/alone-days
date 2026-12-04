"""Sons do dia a dia (taverna, hospedaria, cidade, corpo): moedas, servir bebida, cadeira
arrastando, caneca e prato na mesa, vassoura, latido, miado, ronco, respiração no frio, capa
batendo no vento, risadas e brinde da taverna, martelo de pregar. Síntese pura (sem gravações).

Uso: python3 tools/audio/make_life_sounds.py [pasta de saída]
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_sounds as M  # noqa: E402
from make_sounds import SR, bp, env, hp, lp, mix, noise, rng, save, t_axis, tone, voice  # noqa: E402

if len(sys.argv) > 1:
    M.OUT = sys.argv[1]


def ring(freq, dur, decay):
    n = int(dur * SR)
    t = t_axis(dur)
    x = np.zeros(n)
    for k, (m, g) in enumerate(((1.0, 1.0), (2.76, 0.5), (5.4, 0.25), (8.9, 0.12))):
        x += g * np.sin(2 * np.pi * freq * m * t + k)
    return x * env(n, 0.001, decay)


def main():
    # moedas: tilintar de 3-4 moedas caindo umas nas outras
    parts = []
    for k, f in enumerate((3100, 3900, 2700, 4400)):
        parts.append((ring(f, 0.25, 0.12) * (0.9 - k * 0.15), 0.03 + k * 0.06 + rng.uniform(0, 0.02)))
    save("coin", mix(0.5, *parts), 0.55)
    # servir bebida: líquido escorrendo (ruído filtrado que sobe de tom enquanto enche)
    d = 1.6
    x = noise(d)
    out = np.zeros_like(x)
    for i in range(8):
        seg = slice(int(i * d * SR / 8), int((i + 1) * d * SR / 8))
        out[seg] = bp(x[seg], 500 + i * 120, 2200 + i * 260)
    gl = np.zeros_like(x)
    for k in np.linspace(0.1, 1.4, 10):
        g = tone(np.linspace(300 + k * 200, 500 + k * 250, int(0.05 * SR)), 0.05, "sin") * env(int(0.05 * SR), 0.005, 0.03)
        i = int(k * SR)
        gl[i:i + len(g)] += g * 0.3
    save("pour", (out * env(len(x), 0.1, 1.4, 0.6) + gl), 0.45)
    # cadeira arrastando no assoalho
    d = 0.5
    scr = bp(noise(d), 300, 1800) * (0.6 + 0.4 * np.sin(2 * np.pi * 37 * t_axis(d)) ** 2) * env(int(d * SR), 0.05, 0.35, 0.4)
    save("chair", scr + lp(noise(d), 200) * env(int(d * SR), 0.01, 0.2) * 0.4, 0.5)
    # caneca de madeira e prato de barro na mesa
    save("mug_down", lp(noise(0.15), 900) * env(int(0.15 * SR), 0.001, 0.05) + ring(420, 0.15, 0.05) * 0.3, 0.5)
    save("plate_down", mix(0.3, (ring(1300, 0.3, 0.1) * 0.5, 0.0),
                           (bp(noise(0.1), 800, 4000) * env(int(0.1 * SR), 0.001, 0.03), 0.0)), 0.45)
    # vassoura: varrida de palha
    d = 0.7
    save("sweep", bp(noise(d), 1500, 7000) * env(int(d * SR), 0.15, 0.5, 0.2), 0.3)
    # latidos (dois tipos) e miado
    for k, f0 in enumerate((330, 420)):
        b = voice(f0, 0.22, [(600, 1.0), (1400, 0.6), (2600, 0.3)], rough=0.9, breath=0.4,
                  bend=lambda t: 1.0 + 0.4 * np.exp(-t * 18))
        b *= env(len(b), 0.01, 0.12)
        save(f"dog_bark_{k}", mix(0.6, (b, 0.0), (b * 0.8, 0.25)) if k == 0 else b, 0.7)
    m = voice(520, 0.7, [(800, 1.0), (1700, 0.5), (3000, 0.25)], rough=0.15, breath=0.2,
              bend=lambda t: 1.0 + 0.5 * np.sin(np.pi * np.clip(t / 0.7, 0, 1)))
    save("cat_meow", m * env(len(m), 0.08, 0.5, 0.3), 0.5)
    # ronco (quem dorme na taverna ou na cama)
    d = 2.4
    t = t_axis(d)
    sn = lp(noise(d), 300) * (0.5 + 0.5 * np.sin(2 * np.pi * 28 * t)) * np.clip(np.sin(2 * np.pi * t / 2.4), 0, 1) ** 2
    save("snore", sn, 0.35)
    # respiração no frio (soprada)
    d = 0.9
    save("breath_cold", bp(noise(d), 400, 2500) * env(int(d * SR), 0.15, 0.6), 0.25)
    # capa batendo no vento
    d = 0.6
    fl = bp(noise(d), 120, 900) * (np.abs(np.sin(2 * np.pi * 9 * t_axis(d))) ** 3) * env(int(d * SR), 0.05, 0.5)
    save("cloth_flap", fl, 0.35)
    # risadas da taverna (algumas vozes "ha-ha-ha") e brinde (canecas batendo)
    parts = []
    for v in range(3):
        f0 = [140, 190, 230][v]
        for k in range(5):
            h = voice(f0 * (1.0 + 0.04 * k), 0.12, [(700, 1.0), (1200, 0.6), (2500, 0.3)], rough=0.3, breath=0.5)
            parts.append((h * env(len(h), 0.01, 0.08) * (0.9 - k * 0.12), 0.05 + v * 0.13 + k * 0.17))
    save("crowd_laugh", mix(1.6, *parts), 0.5)
    parts = [(lp(noise(0.12), 1200) * env(int(0.12 * SR), 0.001, 0.05) + ring(380 + 60 * k, 0.12, 0.05)[:int(0.12 * SR)] * 0.4,
              0.05 + k * 0.07) for k in range(4)]
    save("cheers", mix(0.6, *parts), 0.5)
    # martelo pregando tábua
    save("hammer_nail", mix(0.2, (ring(1800, 0.2, 0.06) * 0.6, 0.0),
                            (lp(noise(0.08), 1500) * env(int(0.08 * SR), 0.001, 0.03), 0.0)), 0.6)
    # bater na porta / porta rangendo
    d = 1.1
    cr = tone(np.linspace(380, 240, int(d * SR)), d, "saw")
    cr = bp(cr * (0.6 + 0.4 * (rng.uniform(0, 1, int(d * SR)) > 0.7)), 600, 3000) * env(int(d * SR), 0.1, 0.9, 0.3)
    save("door_creak", cr, 0.3)


if __name__ == "__main__":
    main()

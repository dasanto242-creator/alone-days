"""Texturas da água (tudo por código, repetíveis):
- water_normal.png: ondulação fina (RGB = normal, A = altura) — espectro com mais energia nas
  ondas que andam com a correnteza (eixo Y da textura = rio abaixo);
- water_foam.png: espuma em células (bordas de bolhas) + manchas, em tons de cinza.

Uso: python3 tools/make_water_textures.py   (precisa de numpy e Pillow)
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(__file__))
from make_world_textures import fbm, voronoi, normal_map, save  # noqa: E402


def water_normal(n=512):
    rng = np.random.default_rng(71)
    w = rng.normal(size=(n, n))
    fy = np.fft.fftfreq(n)[:, None]
    fx = np.fft.fftfreq(n)[None, :]
    f = np.sqrt(fx * fx + fy * fy) * n
    f[0, 0] = 1.0
    # ondas curtas (capilares) e médias; um pouco alongadas de lado (cristas atravessando o rio)
    amp = np.exp(-((np.log(f) - np.log(14.0)) ** 2) / 0.9) + 0.45 * np.exp(-((np.log(f) - np.log(40.0)) ** 2) / 0.5)
    aniso = 1.0 + 0.6 * (np.abs(fy) * n / f)
    amp = amp * aniso
    amp[0, 0] = 0.0
    h = np.real(np.fft.ifft2(np.fft.fft2(w) * amp))
    h = (h - h.min()) / (h.max() - h.min())
    # cristas um pouco mais agudas (água de verdade não é senoide)
    h = 1.0 - np.abs(h * 2.0 - 1.0) ** 0.8 * 0.5 - 0.5 * (1.0 - h)
    h = (h - h.min()) / (h.max() - h.min())
    save("water_normal", normal_map(h, 7.0), h)


def water_foam(n=512):
    f1, f2, _ = voronoi(n, 160, seed=9)
    edges = np.clip(1.0 - (f2 - f1) * 55.0, 0, 1) ** 1.5
    f1b, f2b, _ = voronoi(n, 520, seed=21)
    small = np.clip(1.0 - (f2b - f1b) * 120.0, 0, 1)
    blot = fbm(n, 2.2, 5)
    foam = np.clip(edges * 0.8 + small * 0.55, 0, 1) * np.clip(blot * 1.6 - 0.25, 0, 1)
    foam = np.clip(foam + np.clip(blot - 0.62, 0, 1) * 1.4, 0, 1)
    save("water_foam", np.dstack([foam] * 3))


if __name__ == "__main__":
    water_normal()
    water_foam()

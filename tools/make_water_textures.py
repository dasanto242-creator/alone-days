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




def sand(n=512):
    """Areia do deserto e das praias: grãos finos, ondinhas do vento e manchas."""
    rng = np.random.default_rng(5)
    yy, xx = np.mgrid[0:n, 0:n] / n
    warp = fbm(n, 2.4, 13) * 0.08
    ripples = 0.5 + 0.5 * np.sin((yy + warp + xx * 0.15) * np.pi * 2 * 22)
    ripples = ripples ** 1.6
    grain = rng.uniform(0, 1, (n, n))
    blot = fbm(n, 2.0, 17)
    h = ripples * 0.55 + grain * 0.12 + blot * 0.33
    base = np.array([0.80, 0.66, 0.46])
    dark = np.array([0.66, 0.5, 0.33])
    t = np.clip(blot * 1.3 - 0.15, 0, 1)[..., None]
    col = base * (1 - t) + dark * t
    col = col * (0.9 + 0.12 * ripples[..., None]) * (0.93 + 0.12 * grain[..., None])
    save("sand_albedo", col)
    save("sand_normal", normal_map(h, 5.0))


def _blot(alpha, shade, cx, cy, rx, ry, ang, value):
    h, w = alpha.shape
    r = int(max(rx, ry)) + 2
    x0, x1 = max(int(cx) - r, 0), min(int(cx) + r, w)
    y0, y1 = max(int(cy) - r, 0), min(int(cy) + r, h)
    if x0 >= x1 or y0 >= y1:
        return
    yy, xx = np.mgrid[y0:y1, x0:x1]
    dx, dy = xx - cx, yy - cy
    c, s = np.cos(ang), np.sin(ang)
    u = (dx * c + dy * s) / rx
    v = (-dx * s + dy * c) / ry
    m = np.clip((1.0 - (u * u + v * v)) * 6.0, 0, 1)
    sub = alpha[y0:y1, x0:x1]
    shade[y0:y1, x0:x1] = np.where(m > sub, value * (0.85 + 0.15 * u), shade[y0:y1, x0:x1])
    alpha[y0:y1, x0:x1] = np.maximum(sub, m)


def leaves(n=512):
    """Cacho de folhas largas (carvalho) com transparência: folhas ovais em todas as direções,
    as de dentro mais escuras."""
    rng = np.random.default_rng(33)
    alpha = np.zeros((n, n))
    shade = np.zeros((n, n))
    for _ in range(520):
        r = np.sqrt(rng.uniform(0, 1)) * 0.46
        a = rng.uniform(0, 2 * np.pi)
        cx, cy = n * (0.5 + np.cos(a) * r), n * (0.52 + np.sin(a) * r * 0.9)
        ln = rng.uniform(14, 26)
        _blot(alpha, shade, cx, cy, ln, ln * 0.48, rng.uniform(0, np.pi), 0.35 + 0.65 * (r / 0.46) * rng.uniform(0.6, 1.0))
    dark = np.array([0.08, 0.15, 0.05])
    light = np.array([0.3, 0.42, 0.14])
    t = shade[..., None]
    c = dark * (1 - t) + light * t
    save("leaves", c, alpha)


def palm_frond(w=256, h=512):
    """Folha de palmeira: talo no meio (de baixo para cima) e folíolos finos para os lados."""
    rng = np.random.default_rng(44)
    alpha = np.zeros((h, w))
    shade = np.zeros((h, w))
    for k in range(70):
        t = k / 70
        y = h * (0.97 - t * 0.93)
        ln = w * 0.46 * np.sin(np.pi * min(t * 1.1 + 0.05, 1.0))
        for side in (-1, 1):
            for j in range(int(ln)):
                x = w * 0.5 + side * j
                yy = y - j * 0.55
                rr = 1.6 * (1 - j / max(ln, 1)) + 0.6
                _blot(alpha, shade, x, yy, rr + 0.5, rr + 0.5, 0.0, 0.5 + 0.5 * (j / max(ln, 1)) * rng.uniform(0.7, 1.0))
    for k in range(int(h * 0.94)):
        _blot(alpha, shade, w * 0.5, h * 0.97 - k, 3.0, 2.0, 0.0, 0.15)
    dark = np.array([0.12, 0.2, 0.06])
    light = np.array([0.38, 0.48, 0.17])
    t = shade[..., None]
    save("palm_frond", dark * (1 - t) + light * t, alpha)


if __name__ == "__main__":
    water_normal()
    water_foam()
    sand()
    leaves()
    palm_frond()

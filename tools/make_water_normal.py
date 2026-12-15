"""Mapa de normais da água: superfície de ondas de verdade (espectro de Phillips com várias
direções e um vento dominante), periódica (frequências inteiras => sem emenda ao repetir).
Saída: RGB = normal (tangente), A = altura (cristas claras, para espuma/brilho no shader).
Uso: python3 tools/make_water_normal.py assets/textures/world/water_normal.png"""
import sys
import numpy as np
from PIL import Image

N = 512
rng = np.random.default_rng(42)
k = np.fft.fftfreq(N, d=1.0 / N)          # frequências inteiras (ciclos por textura)
kx, ky = np.meshgrid(k, k)
kk = np.sqrt(kx ** 2 + ky ** 2) + 1e-9
wind = np.array([0.86, 0.5])
cosang = (kx * wind[0] + ky * wind[1]) / kk
# Phillips: ondas maiores na direção do vento, pequenas em todas as direções
L = 7.0
# ondas principais: cristas longas atravessadas ao vento
ph = np.exp(-1.0 / (kk / L) ** 2) / kk ** 4 * (0.12 + 0.88 * np.abs(cosang) ** 6)
ph *= np.exp(-(kk / 34.0) ** 2)             # corta o ruído fino demais (era o "granulado")
# marola fina (capilar) bem mais fraca, em todas as direções: detalhe de perto
cap = np.exp(-((kk - 46.0) / 14.0) ** 2) / kk ** 4 * 0.06 * (0.5 + 0.5 * np.abs(cosang))
ph = ph + cap
ph[kk < 1.5] = 0.0
amp = np.sqrt(ph)
spec = amp * (rng.normal(size=(N, N)) + 1j * rng.normal(size=(N, N)))
h = np.real(np.fft.ifft2(spec))
# cristas um pouco mais pontudas (água de verdade não é senoide)
h = h / np.abs(h).max()
h = np.sign(h) * np.abs(h) ** 0.85
# derivadas no domínio da frequência (exatas e periódicas)
H = np.fft.fft2(h)
dx = np.real(np.fft.ifft2(H * 2j * np.pi * kx / N))
dy = np.real(np.fft.ifft2(H * 2j * np.pi * ky / N))
s = 2.2 / max(np.abs(dx).max(), np.abs(dy).max())
nx, ny, nz = -dx * s, -dy * s, np.ones_like(dx)
ln = np.sqrt(nx ** 2 + ny ** 2 + nz ** 2)
nx, ny, nz = nx / ln, ny / ln, nz / ln
rgb = np.stack([nx * 0.5 + 0.5, -ny * 0.5 + 0.5, nz * 0.5 + 0.5], axis=-1)
a = (h - h.min()) / (h.max() - h.min())
img = np.concatenate([rgb, a[..., None]], axis=-1)
Image.fromarray((np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(sys.argv[1])
print("ok", sys.argv[1], "inclinação média", float(np.mean(np.sqrt(dx ** 2 + dy ** 2)) * s))

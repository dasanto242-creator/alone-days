"""Texturas PBR do chão (v1.2), por código, sem fotos: capim, terra de mata (folhas, gravetos,
pedrinhas), rocha (camadas, rachaduras, líquen), areia, lama molhada e cascalho de rio.

Cada material sai em dois arquivos repetíveis (tileable) de 1024 px:
  <nome>_albedo.png  RGB = cor (com a oclusão de ambiente já aplicada), A = aspereza (roughness)
  <nome>_normal.png  mapa de normais (convenção OpenGL, a do Godot)

Tudo é desenhado "dando a volta" nas bordas, então a textura emenda sem costura.
Uso: python3 tools/make_terrain_textures.py
"""
import os

import cv2
import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(__file__), "../assets/textures/world")
N = 1024
rng = np.random.default_rng(1207)


# ---------------------------------------------------------------- blocos

def fbm(n, beta=2.0, seed=0):
    r = np.random.default_rng(seed)
    w = r.normal(size=(n, n))
    f = np.fft.fftfreq(n)[:, None] ** 2 + np.fft.fftfreq(n)[None, :] ** 2
    f[0, 0] = 1.0
    amp = 1.0 / np.power(f, beta / 2.0)
    amp[0, 0] = 0.0
    x = np.real(np.fft.ifft2(np.fft.fft2(w) * amp))
    x -= x.min()
    return x / (x.max() + 1e-9)


def blur(x, s):
    # desfoque que dá a volta nas bordas (mantém a textura repetível)
    p = int(s * 3) + 1
    big = np.pad(x, ((p, p), (p, p)) + ((0, 0),) * (x.ndim - 2), mode="wrap")
    big = cv2.GaussianBlur(big, (0, 0), s)
    return big[p:-p, p:-p]


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def col(c):
    return np.array(c, dtype=np.float32)[None, None, :]


def mix(a, b, t):
    if np.ndim(t) == 2:
        t = t[..., None]
    return a * (1 - t) + b * t


def normal_map(h, strength):
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
    nz = np.ones_like(h)
    ln = np.sqrt(dx * dx + dy * dy + nz)
    return np.stack([(-dx / ln) * 0.5 + 0.5, (dy / ln) * 0.5 + 0.5, nz / ln * 0.5 + 0.5], -1)


def cavity_ao(h, s=6.0, k=2.2):
    """Oclusão: o que está abaixo da média em volta fica mais escuro (frestas, entre pedras)."""
    d = h - blur(h, s)
    return np.clip(1.0 + d * k, 0.55, 1.0)


def save(name, albedo, rough, nrm):
    a = (np.clip(albedo, 0, 1) * 255 + 0.5).astype(np.uint8)
    r = (np.clip(rough, 0, 1) * 255 + 0.5).astype(np.uint8)
    Image.fromarray(np.dstack([a, r]), "RGBA").save(os.path.join(OUT, name + "_albedo.png"))
    nn = (np.clip(nrm, 0, 1) * 255 + 0.5).astype(np.uint8)
    Image.fromarray(nn, "RGB").save(os.path.join(OUT, name + "_normal.png"))
    print("  %-8s ok" % name)


class Canvas:
    """Desenho com antisserrilhado que dá a volta nas bordas (cópias nos 8 vizinhos)."""

    def __init__(self, n, ch=3, fill=0.0):
        self.n = n
        self.big = np.full((n * 3, n * 3, ch) if ch > 1 else (n * 3, n * 3), fill, np.float32)

    def _offs(self, x, y, r):
        n = self.n
        xs = [x + n]
        ys = [y + n]
        if x < r:
            xs.append(x + 2 * n)
        if x > n - r:
            xs.append(x)
        if y < r:
            ys.append(y + 2 * n)
        if y > n - r:
            ys.append(y)
        return [(a, b) for a in xs for b in ys]

    def line(self, p0, p1, color, th):
        r = max(abs(p1[0] - p0[0]), abs(p1[1] - p0[1])) + th + 2
        for ox, oy in self._offs(p0[0], p0[1], r):
            dx, dy = ox - p0[0], oy - p0[1]
            cv2.line(self.big, (int((p0[0] + dx) * 16), int((p0[1] + dy) * 16)),
                     (int((p1[0] + dx) * 16), int((p1[1] + dy) * 16)), color, max(1, int(th)), cv2.LINE_AA, 4)

    def ellipse(self, c, axes, ang, color, fill=True):
        r = max(axes) + 2
        for ox, oy in self._offs(c[0], c[1], r):
            cv2.ellipse(self.big, (int(ox * 16), int(oy * 16)), (max(1, int(axes[0] * 16)), max(1, int(axes[1] * 16))),
                        ang, 0, 360, color, -1 if fill else 1, cv2.LINE_AA, 4)

    def poly(self, pts, color):
        r = int(np.max(np.abs(pts - pts[0]))) + 2
        x0, y0 = pts[0]
        for ox, oy in self._offs(x0, y0, r):
            q = ((pts + np.array([ox - x0, oy - y0])) * 16).astype(np.int32)
            cv2.fillPoly(self.big, [q], color, cv2.LINE_AA, 4)

    def result(self):
        n = self.n
        b = self.big
        # dobra as 9 partes uma sobre a outra (o que saiu por um lado entra pelo outro)
        out = b[n:2 * n, n:2 * n].copy()
        return out


def stamp(n, count, draw, seed):
    r = np.random.default_rng(seed)
    return r, count


# ---------------------------------------------------------------- materiais

def grass():
    n = N
    soil = mix(col((0.2, 0.15, 0.1)), col((0.3, 0.23, 0.15)), fbm(n, 1.8, 2))
    big = fbm(n, 2.5, 3)
    dry = smoothstep(0.55, 0.8, big)
    # folhas do capim (vistas de cima/de lado): muitas lâminas finas curvadas, cada uma com seu tom
    cv = Canvas(n, 3)
    hv = Canvas(n, 1)
    for i in range(52000):
        x, y = rng.uniform(0, n, 2)
        ln = rng.uniform(9, 30)
        ang = rng.uniform(0, np.pi * 2)
        bend = rng.uniform(-0.6, 0.6)
        d = int(dry[int(y) % n, int(x) % n] * 100) / 100
        g = rng.uniform(0, 1)
        base = np.array((0.16 + 0.1 * g, 0.26 + 0.12 * g, 0.07 + 0.03 * g))
        straw = np.array((0.46, 0.42, 0.22)) * rng.uniform(0.8, 1.1)
        c = base * (1 - d * 0.75) + straw * d * 0.75
        c *= rng.uniform(0.75, 1.15)
        p0 = np.array((x, y))
        p1 = p0 + np.array((np.cos(ang), np.sin(ang))) * ln * 0.5
        p2 = p1 + np.array((np.cos(ang + bend), np.sin(ang + bend))) * ln * 0.5
        th = rng.uniform(1.4, 3.2)
        hgt = float(rng.uniform(0.5, 1.0))
        cv.line(p0, p1, tuple(float(v) for v in c), th)
        cv.line(p1, p2, tuple(float(v) for v in c * 1.12), max(1.0, th * 0.7))
        hv.line(p0, p1, hgt * 0.7, th)
        hv.line(p1, p2, hgt, max(1.0, th * 0.7))
    blades = cv.result()
    bh = hv.result()
    cover = np.clip(blur(bh, 1.0) * 1.6, 0, 1)
    # trevos e folhinhas largas espalhadas
    cl = Canvas(n, 3)
    clh = Canvas(n, 1)
    for i in range(1600):
        x, y = rng.uniform(0, n, 2)
        c = np.array((0.14, 0.3, 0.08)) * rng.uniform(0.8, 1.2)
        for k in range(3):
            a = rng.uniform(0, 360) + k * 120
            off = np.array((np.cos(np.radians(a)), np.sin(np.radians(a)))) * 4
            cl.ellipse((x + off[0], y + off[1]), (4.5, 3.2), a, tuple(float(v) for v in c))
            clh.ellipse((x + off[0], y + off[1]), (4.5, 3.2), a, 0.8)
    clov = cl.result()
    clm = clh.result()

    alb = soil * 1.0

    alb = mix(alb, blades, np.clip(cover * 1.2, 0, 1))
    alb = mix(alb, clov, np.clip(clm * (1 - dry) * 0.9, 0, 1))
    h = bh * 0.8 + clm * 0.5 + fbm(n, 1.2, 5) * 0.15
    ao = cavity_ao(h, 4.0, 1.6) * (0.7 + 0.3 * cover)
    alb = alb * ao[..., None] * (0.92 + 0.16 * fbm(n, 2.0, 7)[..., None])
    rough = 0.86 + 0.1 * (1 - cover)
    save("grass", alb, rough, normal_map(blur(h, 0.6), 3.0))


def dirt():
    """Chão de mata/terra batida: torrões, pedrinhas, gravetos e folhas secas caídas."""
    n = N
    base = fbm(n, 1.9, 11)
    fine = fbm(n, 0.7, 12)
    soil = mix(col((0.27, 0.2, 0.13)), col((0.38, 0.29, 0.19)), base)
    soil = mix(soil, col((0.2, 0.15, 0.1)), fine * 0.45)
    h = base * 0.35 + fine * 0.25
    # torrões (bolotas de terra)
    ca = Canvas(n, 3)
    ch = Canvas(n, 1)
    for i in range(5000):
        x, y = rng.uniform(0, n, 2)
        r = rng.uniform(2, 7)
        t = rng.uniform(0.85, 1.15)
        ca.ellipse((x, y), (r, r * rng.uniform(0.6, 1)), rng.uniform(0, 180), tuple(float(v) for v in np.array((0.33, 0.25, 0.17)) * t))
        ch.ellipse((x, y), (r, r * 0.8), 0, float(rng.uniform(0.4, 0.8)))
    clods = ca.result()
    clh = blur(ch.result(), 1.5)
    soil = mix(soil, clods, np.clip(clh * 1.5, 0, 0.8))
    h = h + clh * 0.5
    # pedrinhas
    pa = Canvas(n, 3)
    ph = Canvas(n, 1)
    for i in range(650):
        x, y = rng.uniform(0, n, 2)
        r = rng.uniform(3, 8)
        g = rng.uniform(0.28, 0.46)
        tint = np.array((g, g * 0.97, g * 0.9))
        pa.ellipse((x, y), (r, r * rng.uniform(0.55, 0.95)), rng.uniform(0, 180), tuple(float(v) for v in tint))
        ph.ellipse((x, y), (r, r * 0.8), 0, 1.0)
    peb = pa.result()
    pm = ph.result()
    pdome = blur(pm, 2.0)
    # gravetos
    ta = Canvas(n, 3)
    th_ = Canvas(n, 1)
    for i in range(420):
        x, y = rng.uniform(0, n, 2)
        ln = rng.uniform(25, 90)
        a = rng.uniform(0, np.pi)
        p0 = np.array((x, y))
        p1 = p0 + np.array((np.cos(a), np.sin(a))) * ln
        c = np.array((0.3, 0.22, 0.14)) * rng.uniform(0.7, 1.2)
        w = rng.uniform(2, 5)
        ta.line(p0, p1, tuple(float(v) for v in c), w)
        th_.line(p0, p1, 1.0, w)
    twig = ta.result()
    tm = th_.result()
    # folhas secas (marrom, laranja, amarelo apagado)
    la = Canvas(n, 3)
    lh = Canvas(n, 1)
    for i in range(2600):
        x, y = rng.uniform(0, n, 2)
        L = rng.uniform(7, 16)
        a = rng.uniform(0, 180)
        hue = rng.uniform(0, 1)
        c = np.array((0.36, 0.24, 0.13)) * (1 - hue) + np.array((0.46, 0.37, 0.21)) * hue
        c *= rng.uniform(0.6, 1.1)
        la.ellipse((x, y), (L, L * 0.42), a, tuple(float(v) for v in c))
        lh.ellipse((x, y), (L, L * 0.42), a, 1.0)
    leaf = la.result()
    lm = lh.result()
    litter = smoothstep(0.45, 0.7, fbm(n, 2.2, 19))
    alb = soil
    alb = mix(alb, leaf, np.clip(lm * litter, 0, 1))
    alb = mix(alb, twig, np.clip(tm, 0, 1))
    alb = mix(alb, peb * (0.8 + 0.4 * pdome[..., None]), np.clip(pm, 0, 1))
    h = h + pdome * 0.9 + tm * 0.5 + lm * litter * 0.25
    ao = cavity_ao(h, 5.0, 1.8)
    alb = alb * ao[..., None]
    rough = 0.93 - pm * 0.18
    save("dirt", alb, rough, normal_map(blur(h, 0.7), 3.2))


def rock():
    """Rocha: camadas (estratos), rachaduras, arestas claras gastas e manchas de líquen."""
    n = N
    big = fbm(n, 2.4, 21)
    mid = fbm(n, 1.6, 22)
    fine = fbm(n, 0.6, 23)
    ridge = 1.0 - np.abs(fbm(n, 1.9, 24) * 2 - 1)
    yy = np.mgrid[0:n, 0:n][0] / n
    strata = np.sin((yy * 9 + big * 2.2) * 2 * np.pi) * 0.5 + 0.5
    # faces (blocos) — degraus suaves no relevo, como pedra lascada
    facets = np.floor((big * 0.6 + mid * 0.4) * 7.0) / 7.0
    h = big * 0.25 + ridge * 0.3 + mid * 0.15 + fine * 0.1 + strata * 0.08 + blur(facets, 2.5) * 0.35
    # placas de pedra (Voronoi periódico): rachaduras nas bordas, cada placa num tom e altura
    import sys as _s
    _s.path.insert(0, os.path.dirname(__file__))
    from make_world_textures import voronoi
    f1, f2, ident = voronoi(n, 22, 25, (1.0, 0.65))
    edge = f2 - f1 + (fine - 0.5) * 0.012
    # só parte das bordas vira rachadura (pedra natural não é calçamento)
    crack = (1.0 - smoothstep(0.0, 0.0055, edge)) * smoothstep(0.5, 0.66, fbm(n, 1.6, 29))
    plate = np.random.default_rng(26).uniform(0.0, 1.0, 22)[ident]
    h = h + blur(plate, 6.0) * 0.18 + smoothstep(0.0, 0.05, edge) * 0.08
    h = h - crack * 0.3
    c = mix(col((0.34, 0.33, 0.31)), col((0.55, 0.53, 0.49)), mid)
    c = mix(c, col((0.45, 0.4, 0.33)), strata * 0.35)
    c = c * (0.88 + 0.18 * blur(plate, 6.0)[..., None])
    c = c * (0.8 + 0.35 * ridge[..., None]) * (0.85 + 0.25 * blur(facets, 2.5)[..., None])
    # líquen e musgo (manchas pequenas), mais na parte "de cima" do relevo
    lich = smoothstep(0.62, 0.8, fbm(n, 1.4, 27)) * smoothstep(0.4, 0.6, h)
    c = mix(c, col((0.48, 0.5, 0.33)), lich * 0.65)
    moss = smoothstep(0.68, 0.85, fbm(n, 2.0, 28)) * (1 - smoothstep(0.35, 0.55, h))
    c = mix(c, col((0.18, 0.26, 0.1)), moss * 0.55)
    c = mix(c, col((0.16, 0.15, 0.13)), crack * 0.65)
    ao = cavity_ao(h, 8.0, 2.4)
    c = c * ao[..., None]
    rough = 0.78 + 0.15 * fine - moss * 0.05
    save("rock", c, rough, normal_map(blur(h, 0.6), 5.0))


def sand():
    n = N
    yy, xx = np.mgrid[0:n, 0:n] / n
    warp = fbm(n, 2.4, 31)
    rip = np.sin((yy * 24 + warp * 3.0 + xx * 1.0) * 2 * np.pi) * 0.5 + 0.5
    grain = np.random.default_rng(32).uniform(0, 1, (n, n)).astype(np.float32)
    grain = blur(grain, 0.6)
    tone = fbm(n, 2.0, 33)
    c = mix(col((0.72, 0.6, 0.42)), col((0.84, 0.74, 0.55)), tone)
    c = c * (0.9 + 0.2 * grain[..., None]) * (0.94 + 0.08 * rip[..., None])
    # pedrinhas e conchinhas raras
    pa = Canvas(n, 3)
    ph = Canvas(n, 1)
    for i in range(500):
        x, y = rng.uniform(0, n, 2)
        r = rng.uniform(2, 5)
        g = rng.uniform(0.5, 0.9)
        pa.ellipse((x, y), (r, r * 0.7), rng.uniform(0, 180), (g, g * 0.95, g * 0.88))
        ph.ellipse((x, y), (r, r * 0.7), 0, 1.0)
    pm = ph.result()
    c = mix(c, pa.result(), pm)
    h = rip * 0.5 + grain * 0.15 + blur(pm, 1.2) * 0.6
    c = c * cavity_ao(h, 5.0, 1.0)[..., None]
    save("sand", c, 0.94 - pm * 0.1, normal_map(blur(h, 0.8), 2.6))


def mud():
    """Lama molhada de beira de rio: escura, lisa e brilhante nas poças, marcas e bolhas."""
    n = N
    base = fbm(n, 2.1, 41)
    fine = fbm(n, 0.9, 42)
    puddle = smoothstep(0.66, 0.74, fbm(n, 1.4, 43)) * 0.9
    c = mix(col((0.22, 0.17, 0.12)), col((0.32, 0.25, 0.17)), base)
    c = mix(c, col((0.16, 0.13, 0.1)), puddle * 0.6)
    # marcas (bichos, gotas) e torrõezinhos
    ma = Canvas(n, 1)
    for i in range(900):
        x, y = rng.uniform(0, n, 2)
        r = rng.uniform(2, 6)
        ma.ellipse((x, y), (r, r * rng.uniform(0.5, 1)), rng.uniform(0, 180), float(rng.uniform(-1, 1)))
    marks = blur(ma.result(), 1.2)
    streak = blur(np.random.default_rng(44).uniform(0, 1, (n, n)).astype(np.float32), 0.8)
    c = c * (0.9 + 0.18 * streak[..., None])
    h = base * 0.4 + fine * 0.3 + marks * 0.3 + streak * 0.1
    h = h * (1 - puddle * 0.8) + puddle * 0.1
    c = c * cavity_ao(h, 5.0, 1.4)[..., None]
    rough = 0.55 - puddle * 0.45 + fine * 0.1
    save("mud", c, rough, normal_map(blur(h, 1.0), 2.0))


def gravel():
    """Cascalho de rio: pedras roladas (arredondadas) encostadas umas nas outras, frestas escuras."""
    n = N
    pa = Canvas(n, 3)
    ph = Canvas(n, 1)
    # várias camadas: grandes primeiro, pequenas preenchendo
    for layer, (count, rmin, rmax) in enumerate([(420, 14, 26), (1900, 7, 14), (9000, 3, 7)]):
        for i in range(count):
            x, y = rng.uniform(0, n, 2)
            r = rng.uniform(rmin, rmax)
            hue = rng.uniform(0, 1)
            g = rng.uniform(0.35, 0.72)
            tint = np.array((g, g * 0.97, g * 0.92)) * (1 - hue * 0.25) + np.array((0.5, 0.42, 0.32)) * hue * 0.25
            ang = rng.uniform(0, 180)
            ax = (r, r * rng.uniform(0.55, 0.9))
            pa.ellipse((x, y), ax, ang, tuple(float(v) for v in tint))
            ph.ellipse((x, y), ax, ang, float(0.4 + layer * 0.0 + rng.uniform(0, 0.1)))
    stones = pa.result()
    m = ph.result()
    dome = blur(m, 3.0)
    h = dome * 0.9 + fbm(n, 0.6, 52) * 0.08
    gap = 1.0 - smoothstep(0.02, 0.3, m)
    sand_fill = mix(col((0.3, 0.26, 0.2)), col((0.42, 0.37, 0.28)), fbm(n, 1.0, 53))
    c = mix(stones * (0.72 + 0.45 * dome[..., None]), sand_fill, gap)
    c = c * cavity_ao(h, 6.0, 2.2)[..., None]
    rough = 0.62 + 0.2 * gap
    save("gravel", c, rough, normal_map(blur(h, 0.7), 5.5))


if __name__ == "__main__":
    for f in (grass, dirt, rock, sand, mud, gravel):
        f()

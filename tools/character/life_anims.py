"""Animações do DIA A DIA (taverna, hospedaria, ofícios, clima e emoções), geradas por código.

Todas usam o mesmo referencial (armadura no Blender): frente = -Y, cima = +Z, esquerda = +X, e
a ORIGEM é o lugar onde o personagem está em pé quando a animação começa/termina ("âncora").
Assim nenhuma interação teletransporta o corpo: quem anda até a âncora e toca a animação vê o
movimento inteiro (puxar a cadeira, dar o passo para o lado, sentar...), e ao levantar ele
termina exatamente na âncora de novo.

Geometria combinada com o jogo (scripts/world/seat.gd, table_item.gd, bed.gd):
  CADEIRA à direita da âncora: assento em x = -0.45. Encaixada: y = -0.25; puxada: y = 0.0;
          com a pessoa sentada (depois de chegar para a frente): y = -0.20. Altura 0.46 m.
  MESA à frente: centro em y = -1.0, borda em y = -0.55, tampo em z = 0.78.
          Copo em (-0.65, -0.70), prato em (-0.40, -0.72).
  CAMA atrás da âncora, comprida no eixo x: y de 0.10 a 1.10, colchão em z = 0.50,
          travesseiro do lado +x.
Eventos (segundos, usados pelo jogo para mexer os objetos em sincronia): ver EVENTS.
"""
import math
import os
import sys

from mathutils import Quaternion, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from survivor_anims import X, Y, Z, arm_pendulum, finish, mouth_pos, new_action, q, smooth  # noqa: E402

FPS = 30
SEAT_X = -0.45
CUP = Vector((-0.65, -0.70, 0.79))
PLATE = Vector((-0.40, -0.72, 0.79))
TABLE_Z = 0.78
SEATED_PEL = Vector((SEAT_X, -0.14, 0.55))
# instantes (s) em que o jogo mexe nos objetos — copiados em scripts/world/seat.gd
EVENTS = {
    "sit_down": {"chair_grab": 20 / FPS, "chair_release": 34 / FPS, "chair_scoot": 64 / FPS},
    "stand_up": {"chair_push": 8 / FPS, "chair_grab": 48 / FPS, "chair_tuck": 52 / FPS},
    "sit_drink": {"grab": 18 / FPS, "release": 72 / FPS},
    "sit_eat": {"grab": 12 / FPS, "bite1": 26 / FPS, "bite2": 60 / FPS, "release": 88 / FPS},
}


def V(*a):
    return Vector(a)


def D(*a):
    return Vector(a).normalized()


def _lerp(a, b, t):
    if a is None or b is None or isinstance(a, str) or isinstance(b, str):
        return b if t > 0.5 else a
    if isinstance(a, Vector):
        return a.lerp(b, t)
    if isinstance(a, tuple):
        return tuple(x + (y - x) * t for x, y in zip(a, b))
    return a + (b - a) * t


class Keys:
    """Quadros-chave: cada chave herda os valores da anterior. Interpolação suave."""

    def __init__(self, base, keys):
        self.keys = []
        cur = dict(base)
        for f, ch in keys:
            cur = dict(cur)
            cur.update(ch)
            self.keys.append((f, cur))
        self.frames = self.keys[-1][0]

    def at(self, f):
        ks = self.keys
        if f <= ks[0][0]:
            return dict(ks[0][1])
        for (f0, p0), (f1, p1) in zip(ks, ks[1:]):
            if f <= f1:
                t = smooth((f - f0) / max(f1 - f0, 1e-6))
                return {n: _lerp(p0.get(n), p1.get(n), t) for n in set(p0) | set(p1)}
        return dict(ks[-1][1])


# ---------------------------------------------------------------- montagem da pose

def standing(rig):
    ga = rig.ground_ankle
    return {"pel": rig.rest_head["root"] + V(0, 0, -0.025), "pyaw": 0.0, "proll": 0.0, "ppitch": 0.0,
            "lean": 2.0, "tyaw": 0.0, "troll": 0.0, "hp": 1.0, "hy": 0.0, "hr": 0.0,
            "lf": V(0.12, -0.04, ga), "rf": V(-0.12, 0.05, ga), "lfp": 0.0, "rfp": 0.0, "fyaw": 0.0,
            "lh": None, "rh": None, "lfist": 0.22, "rfist": 0.22, "jaw": 0.0, "shl": 0.0, "shr": 0.0,
            "lswing": 3.0, "rswing": 3.0, "lelbow": 14.0, "relbow": 14.0}


def seated(rig):
    s = standing(rig)
    ga = rig.ground_ankle
    s.update({"pel": SEATED_PEL.copy(), "ppitch": -6.0, "lean": 7.0, "hp": 4.0,
              "lf": V(SEAT_X + 0.12, -0.50, ga), "rf": V(SEAT_X - 0.12, -0.48, ga), "lfp": 8.0, "rfp": 8.0,
              "lh": V(SEAT_X + 0.17, -0.63, TABLE_Z + 0.03), "rh": V(SEAT_X - 0.15, -0.61, TABLE_Z + 0.03),
              "lfist": 0.3, "rfist": 0.3})
    return s


def lying(rig):
    s = standing(rig)
    s.update({"pel": V(0.0, 0.62, 0.535), "pyaw": -90.0, "ppitch": -90.0, "lean": -90.0, "tyaw": -90.0,
              "hp": -70.0, "hy": -90.0, "lf": V(-0.88, 0.55, 0.565), "rf": V(-0.88, 0.70, 0.565),
              "lfp": 75.0, "rfp": 75.0, "fyaw": -90.0,
              "lh": V(0.10, 0.48, 0.66), "rh": V(0.05, 0.76, 0.65), "lfist": 0.35, "rfist": 0.35})
    return s


def apply(rig, s, hand_dirs=None):
    """hand_dirs: {"L"/"R": (fwd, thumb)} para orientar a mão (segurar copo, prato...)."""
    rig.begin()
    rest = rig.rest_head["root"]
    pel = s["pel"]
    if s["ppitch"] <= -60.0:
        # deitado: rotação montada direto (girar e deitar de costas)
        rq = q(Z, s["pyaw"]) @ q(X, s["ppitch"])
        rig.root_off = pel - rest
        rig.set("root", rq)
        tq = q(Z, s["tyaw"]) @ q(X, s["lean"])
        for i, n in enumerate(("spine05", "spine04", "spine03", "spine02", "spine01")):
            rig.set(n, rq.slerp(tq, (i + 1) / 5.0))
    else:
        rig.pelvis(pel - rest, yaw=s["pyaw"], roll=s["proll"], pitch=s["ppitch"])
        rig.torso(lean=s["lean"], yaw=s["tyaw"], roll=s["troll"])
    rig.head(pitch=s["hp"], yaw=s["hy"], roll=s["hr"])
    rig.foot("L", s["lf"], pitch=s["lfp"], yaw=s["fyaw"] + 8.0)
    rig.foot("R", s["rf"], pitch=s["rfp"], yaw=s["fyaw"] - 10.0)
    hd = hand_dirs or {}
    for side in ("L", "R"):
        target = s[side.lower() + "h"]
        fist = s[side.lower() + "fist"]
        if target is None:
            arm_pendulum(rig, side, s[side.lower() + "swing"], s[side.lower() + "elbow"], out=0.08, fist=fist)
        elif side in hd:
            fwd, thumb = hd[side]
            sx = 1.0 if side == "L" else -1.0
            rig.hand(side, target, fwd=fwd, thumb=thumb, fist=fist, pole=rig.chest_vec(V(sx * 0.6, 0.55, -0.6)))
        else:
            sx = 1.0 if side == "L" else -1.0
            rig.hand(side, target, fist=fist, pole=rig.chest_vec(V(sx * 0.6, 0.55, -0.6)))
    rig.shoulders(raise_l=s["shl"], raise_r=s["shr"])
    if abs(s["jaw"]) > 0.01:
        rig.set("jaw", rig.world("head") @ q(X, s["jaw"]))


def bake(rig, name, track, cyclic=False, step=2, dirs=None, extra=None):
    act = new_action(rig, name, track.frames)
    for f in list(range(0, track.frames, step)) + [track.frames]:
        s = track.at(f)
        if extra:
            extra(s, f)
        apply(rig, s, dirs(s, f) if dirs else None)
        rig.key(f)
    finish(rig, act, cyclic=cyclic)


def _breath(f, period=60.0):
    return math.sin(2 * math.pi * f / period)


# ---------------------------------------------------------------- cadeira e mesa

def sit_down(rig):
    """Puxa a cadeira (mão direita no encosto), dá o passo para a direita, senta e chega para a frente."""
    ga = rig.ground_ankle
    base = standing(rig)
    st = rig.rest_head["root"]
    back_tuck = V(SEAT_X + 0.08, -0.05, 0.90)
    back_out = V(SEAT_X + 0.08, 0.20, 0.90)
    front = V(SEAT_X, -0.26, st.z - 0.03)
    t = Keys(base, [
        (0, {}),
        (10, {"tyaw": -14.0, "hy": -22.0, "hp": 14.0, "lean": 7.0, "pel": st + V(-0.04, 0, -0.04)}),
        (20, {"rh": back_tuck, "rfist": 0.9, "tyaw": -24.0, "lean": 12.0, "pel": st + V(-0.08, 0.0, -0.06)}),
        (34, {"rh": back_out, "lean": 6.0, "pel": st + V(-0.06, 0.05, -0.05), "tyaw": -16.0}),
        (37, {"rh": None, "rfist": 0.25, "tyaw": -6.0, "hy": -6.0, "hp": 10.0}),
        # passo para a direita (primeiro o pé direito, depois o esquerdo), já de frente para a mesa
        (42, {"rf": V(SEAT_X - 0.13, -0.28, ga + 0.06), "pel": st + V(-0.2, -0.12, -0.04), "lean": 4.0}),
        (46, {"rf": V(SEAT_X - 0.13, -0.30, ga)}),
        (50, {"lf": V(SEAT_X + 0.13, -0.32, ga + 0.05), "pel": front, "hy": 0.0}),
        (53, {"lf": V(SEAT_X + 0.13, -0.32, ga)}),
        # senta: quadril vai para trás e para baixo, tronco compensa para a frente
        (58, {"pel": V(SEAT_X, -0.12, 0.74), "lean": 30.0, "hp": 18.0, "ppitch": 6.0,
              "lh": V(SEAT_X + 0.2, -0.42, 0.68), "rh": V(SEAT_X - 0.2, -0.42, 0.68), "lfist": 0.3, "rfist": 0.3}),
        (64, {"pel": V(SEAT_X, 0.03, 0.555), "lean": 12.0, "ppitch": -4.0, "hp": 8.0,
              "lh": V(SEAT_X + 0.18, -0.60, TABLE_Z + 0.03), "rh": V(SEAT_X - 0.16, -0.58, TABLE_Z + 0.03),
              "lf": V(SEAT_X + 0.12, -0.36, ga), "rf": V(SEAT_X - 0.12, -0.34, ga), "lfp": 4.0, "rfp": 4.0}),
        # chega a cadeira para a frente junto com o corpo (pés deslizam para baixo da mesa)
        (70, {"pel": SEATED_PEL + V(0, 0.01, 0.01), "lean": 9.0, "lf": V(SEAT_X + 0.12, -0.48, ga + 0.02),
              "rf": V(SEAT_X - 0.12, -0.46, ga + 0.02)}),
        (75, dict((k, v) for k, v in seated(rig).items() if k not in ("lswing", "rswing", "lelbow", "relbow"))),
    ])
    bake(rig, "sit_down", t)


def stand_up(rig):
    ga = rig.ground_ankle
    st = rig.rest_head["root"]
    base = seated(rig)
    t = Keys(base, [
        (0, {}),
        (8, {"lean": 22.0, "hp": 14.0, "lh": V(SEAT_X + 0.18, -0.6, TABLE_Z + 0.03),
             "rh": V(SEAT_X - 0.16, -0.58, TABLE_Z + 0.03), "lfist": 0.15, "rfist": 0.15,
             "lf": V(SEAT_X + 0.12, -0.40, ga), "rf": V(SEAT_X - 0.12, -0.38, ga), "pel": SEATED_PEL + V(0, 0.06, 0.0)}),
        # empurra a mesa e levanta (a cadeira vai para trás com as pernas)
        (18, {"pel": V(SEAT_X, -0.06, 0.78), "lean": 26.0, "ppitch": 4.0, "lfp": 0.0, "rfp": 0.0}),
        (28, {"pel": V(SEAT_X, -0.22, st.z - 0.03), "lean": 5.0, "ppitch": 0.0, "hp": 6.0,
              "lh": None, "rh": None, "lfist": 0.22, "rfist": 0.22,
              "lf": V(SEAT_X + 0.13, -0.32, ga), "rf": V(SEAT_X - 0.13, -0.30, ga)}),
        # passo para a esquerda (volta para a âncora)
        (34, {"lf": V(0.12, -0.10, ga + 0.06), "pel": st + V(-0.22, -0.12, -0.04)}),
        (38, {"lf": V(0.12, -0.06, ga)}),
        (42, {"rf": V(-0.12, 0.02, ga + 0.05), "pel": st + V(-0.05, -0.02, -0.03)}),
        (45, {"rf": V(-0.12, 0.05, ga)}),
        # empurra a cadeira de volta para baixo da mesa
        (48, {"rh": V(SEAT_X + 0.08, 0.20, 0.90), "rfist": 0.9, "tyaw": -20.0, "hy": -20.0, "hp": 14.0,
              "lean": 10.0, "pel": st + V(-0.08, 0.0, -0.05)}),
        (56, {"rh": V(SEAT_X + 0.08, -0.05, 0.90), "lean": 13.0, "pel": st + V(-0.08, -0.03, -0.06)}),
        (60, {"rh": None, "rfist": 0.22, "tyaw": -6.0, "hy": -4.0}),
        (68, dict(standing(rig))),
    ])
    bake(rig, "stand_up", t)


def sit_idle(rig):
    base = seated(rig)
    frames = 150
    t = Keys(base, [(0, {}), (frames, {})])

    def extra(s, f):
        b = _breath(f, 75)
        s["lean"] += 1.3 * b
        s["hy"] = 14.0 * math.sin(2 * math.pi * f / frames) + 6.0 * math.sin(4 * math.pi * f / frames + 1.0)
        s["hp"] = 4.0 + 2.0 * math.sin(2 * math.pi * f / frames + 0.6)
        s["shl"] = s["shr"] = 0.8 * b
        s["rh"] = s["rh"] + V(0.02 * math.sin(2 * math.pi * f / frames), 0, 0)
    bake(rig, "sit_idle", t, cyclic=True, step=5, extra=extra)


def sit_rest(rig):
    """Descansando: recostado, braço direito apoiado na mesa, mão esquerda na coxa."""
    ga = rig.ground_ankle
    base = seated(rig)
    base.update({"ppitch": -14.0, "lean": -10.0, "hp": -2.0, "pel": SEATED_PEL + V(0, 0.04, -0.01),
                 "lh": V(SEAT_X + 0.13, -0.40, 0.62), "rh": V(SEAT_X - 0.22, -0.66, TABLE_Z + 0.03),
                 "lf": V(SEAT_X + 0.16, -0.56, ga), "rf": V(SEAT_X - 0.08, -0.62, ga), "lfist": 0.2, "rfist": 0.25})
    frames = 180
    t = Keys(base, [(0, {}), (frames, {})])

    def extra(s, f):
        b = _breath(f, 90)
        s["lean"] += 1.6 * b
        s["hy"] = 10.0 * math.sin(2 * math.pi * f / frames + 0.4)
        s["hr"] = 4.0 * math.sin(2 * math.pi * f / frames)
    bake(rig, "sit_rest", t, cyclic=True, step=6, extra=extra)


def sit_talk(rig):
    """Conversando à mesa: gestos com as mãos, cabeça que vira para os lados, boca mexendo."""
    base = seated(rig)
    frames = 120
    t = Keys(base, [(0, {}), (frames, {})])

    def extra(s, f):
        p = f / frames
        g = math.sin(2 * math.pi * p * 2)
        s["lean"] = 9.0 + 3.0 * math.sin(2 * math.pi * p)
        s["hy"] = 22.0 * math.sin(2 * math.pi * p)
        s["hp"] = 3.0 + 4.0 * math.sin(2 * math.pi * p * 3)
        s["rh"] = V(SEAT_X - 0.2 + 0.05 * g, -0.58 - 0.04 * g, TABLE_Z + 0.08 + 0.1 * max(g, 0.0))
        s["lh"] = V(SEAT_X + 0.19, -0.6, TABLE_Z + 0.03 + 0.06 * max(-g, 0.0))
        s["jaw"] = 6.0 * max(0.0, math.sin(2 * math.pi * p * 9)) * (0.5 + 0.5 * math.sin(2 * math.pi * p))
    bake(rig, "sit_talk", t, cyclic=True, step=3, extra=extra)


def sit_cards(rig):
    """Jogando cartas: as duas mãos seguram as cartas perto do peito; de vez em quando a direita
    joga uma carta na mesa."""
    base = seated(rig)
    base.update({"lean": 14.0, "hp": 22.0, "lh": V(SEAT_X + 0.07, -0.47, 0.96), "rh": V(SEAT_X - 0.07, -0.47, 0.96),
                 "lfist": 0.6, "rfist": 0.5})
    frames = 150
    t = Keys(base, [(0, {}), (60, {}), (72, {"rh": V(SEAT_X - 0.1, -0.78, TABLE_Z + 0.04), "lean": 20.0, "hp": 28.0}),
                    (84, {"rh": V(SEAT_X - 0.07, -0.47, 0.96), "lean": 14.0, "hp": 18.0}),
                    (120, {"hy": 18.0}), (frames, {"hy": 0.0})])

    def extra(s, f):
        s["lean"] += 1.0 * _breath(f, 75)
    bake(rig, "sit_cards", t, cyclic=True, step=3, extra=extra)


def sit_sleep(rig):
    """Dormindo debruçado na mesa (bebeu demais): braços cruzados no tampo, cabeça em cima."""
    base = seated(rig)
    base.update({"lean": 48.0, "ppitch": 8.0, "hp": 62.0, "hy": -15.0, "hr": 18.0, "pel": SEATED_PEL + V(0, -0.03, 0.0),
                 "lh": V(SEAT_X - 0.04, -0.66, TABLE_Z + 0.06), "rh": V(SEAT_X + 0.02, -0.70, TABLE_Z + 0.05),
                 "lfist": 0.15, "rfist": 0.15})
    frames = 150
    t = Keys(base, [(0, {}), (frames, {})])

    def extra(s, f):
        b = _breath(f, 75)
        s["lean"] += 2.0 * b
        s["shl"] = s["shr"] = 2.0 * b
    bake(rig, "sit_sleep", t, cyclic=True, step=6, extra=extra)


def _cup_dirs(rig, s, f, tilt_at=None):
    """Mão direita segurando o copo como num aperto de mão (polegar para cima, palma virada para
    o copo). Perto da boca os dedos apontam para a boca (a mão fica do lado direito do rosto, o
    cotovelo para baixo e para fora) e o copo inclina com a boca da caneca indo para os lábios."""
    if s["rh"] is None:
        return None
    k = min(max(s.get("tomouth", 0.0) or 0.0, 0.0), 1.0)
    fwd = D(0.15, -1.0, 0.0).lerp(rig.chest_vec(D(1.0, -0.5, 0.12)), k).normalized()
    up = V(0, 0, 1)
    tilt = min(max(s.get("tilt", 0.0) or 0.0, 0.0), 1.0)
    if tilt > 0.0:
        # só um pouco: quem inclina para beber é mais a cabeça (girar demais a mão levanta o cotovelo)
        up = up.lerp(rig.chest_vec(D(0.8, 0.1, 0.6)), tilt * 0.22).normalized()
    return {"R": (fwd, up)}


def sit_drink(rig):
    base = seated(rig)
    cup = CUP + V(-0.055, 0.0, 0.055)
    t = Keys(dict(base, tilt=0.0, tomouth=0.0), [
        (0, {}),
        (14, {"rh": cup + V(-0.02, 0.05, 0.04), "rfist": 0.3, "hp": 16.0, "hy": -8.0, "lean": 11.0}),
        (18, {"rh": cup, "rfist": 0.85}),
        (30, {"rh": "MOUTH", "tomouth": 1.0, "hp": 2.0, "hy": 0.0, "lean": 6.0, "shr": 3.0}),
        (36, {"tilt": 0.9, "hp": -14.0}),
        (52, {"tilt": 1.0, "hp": -20.0, "lean": 3.0}),
        (60, {"tilt": 0.2, "hp": 2.0, "lean": 7.0, "rh": "MOUTH"}),
        (70, {"tilt": 0.0, "tomouth": 0.0, "rh": cup + V(0, 0, 0.01), "hp": 12.0, "shr": 0.0}),
        (72, {"rh": cup}),
        (76, {"rh": cup + V(-0.02, 0.05, 0.05), "rfist": 0.3}),
        (84, {"rh": base["rh"], "hp": base["hp"], "lean": base["lean"]}),
    ])
    _bake_mouth(rig, "sit_drink", t, _cup_dirs, near=0.12)


def _bake_mouth(rig, name, t, dirs, near=0.12, off=V(-0.10, -0.05, -0.05)):
    """Como bake(), mas "MOUTH" na mão direita = junto da boca (calculada pela cabeça do quadro)."""
    act = new_action(rig, name, t.frames)
    for f in list(range(0, t.frames, 2)) + [t.frames]:
        s = t.at(f)
        # interpolação com a boca: resolve as duas pontas e mistura
        ks = t.keys
        prev = next((k for k in reversed(ks) if k[0] <= f), ks[0])
        nxt = next((k for k in ks if k[0] >= f), ks[-1])
        rig.begin()
        apply(rig, dict(s, rh=None))      # pose provisória para achar a boca deste quadro
        # mão do lado direito do rosto, um pouco à frente e abaixo (o objeto fica nos lábios)
        m = mouth_pos(rig, near) + rig.chest_vec(off)

        def resolve(v):
            return m if isinstance(v, str) else v
        a, b = resolve(prev[1]["rh"]), resolve(nxt[1]["rh"])
        if a is None or b is None:
            s["rh"] = b if a is None else a
        else:
            tt = 0.0 if nxt[0] == prev[0] else smooth((f - prev[0]) / (nxt[0] - prev[0]))
            s["rh"] = a.lerp(b, tt)
        apply(rig, s, dirs(rig, s, f))
        rig.key(f)
    finish(rig, act, cyclic=False)


def sit_eat(rig):
    """Duas colheradas do prato: pega, leva à boca, mastiga (queixo), e devolve a colher."""
    base = seated(rig)
    plate = PLATE + V(-0.08, 0.04, 0.06)
    t = Keys(dict(base, tilt=0.0, tomouth=0.0), [
        (0, {}),
        (10, {"rh": plate + V(0, 0.03, 0.06), "hp": 18.0, "lean": 14.0, "rfist": 0.6}),
        (12, {"rh": plate}),
        (22, {"rh": "MOUTH", "tomouth": 1.0, "hp": 6.0, "lean": 10.0, "jaw": 9.0}),
        (26, {"jaw": 2.0}),
        (30, {"jaw": 7.0, "rh": plate + V(0, 0.08, 0.12), "tomouth": 0.3}),
        (34, {"jaw": 1.0}), (38, {"jaw": 7.0}), (42, {"jaw": 1.0}),
        (48, {"rh": plate, "hp": 18.0, "lean": 14.0, "tomouth": 0.0}),
        (56, {"rh": "MOUTH", "tomouth": 1.0, "hp": 6.0, "lean": 10.0, "jaw": 9.0}),
        (60, {"jaw": 2.0}),
        (64, {"jaw": 7.0, "rh": plate + V(0, 0.08, 0.12), "tomouth": 0.3}),
        (68, {"jaw": 1.0}), (72, {"jaw": 6.0}), (76, {"jaw": 1.0}), (80, {"jaw": 5.0}),
        (86, {"rh": plate + V(0, 0, 0.02), "jaw": 0.0, "hp": 14.0, "tomouth": 0.0}),
        (88, {"rh": plate}),
        (100, {"rh": base["rh"], "hp": base["hp"], "lean": base["lean"], "rfist": base["rfist"]}),
    ])

    def dirs(rig, s, f):
        if s["rh"] is None:
            return None
        k = min(max(s.get("tomouth", 0.0) or 0.0, 0.0), 1.0)
        # colher: dedos (= a colher) apontam para o prato embaixo e, na boca, para cima/trás/esquerda
        fwd = D(0.3, -1.0, -0.35).lerp(rig.chest_vec(D(0.5, 0.6, 0.65)), k).normalized()
        thumb = V(0, 0, 1).lerp(rig.chest_vec(D(1.0, 0.0, 0.2)), k).normalized()
        return {"R": (fwd, thumb)}
    _bake_mouth(rig, "sit_eat", t, dirs, near=0.13, off=V(-0.05, -0.13, -0.11))


def sit_wipe_mouth(rig):
    base = seated(rig)
    t = Keys(dict(base, tilt=0.0), [
        (0, {}), (10, {"lh": "LMOUTH_R", "hp": 2.0, "lfist": 0.5}), (16, {"lh": "LMOUTH_L"}),
        (22, {"lh": "LMOUTH_R"}), (34, {"lh": base["lh"], "hp": base["hp"], "lfist": base["lfist"]}), (40, {}),
    ])
    act = new_action(rig, "sit_wipe_mouth", t.frames)
    for f in list(range(0, t.frames, 2)) + [t.frames]:
        ks = t.keys
        prev = next((k for k in reversed(ks) if k[0] <= f), ks[0])
        nxt = next((k for k in ks if k[0] >= f), ks[-1])
        s = t.at(f)
        rig.begin()
        apply(rig, dict(s, lh=None))
        mouth = mouth_pos(rig, 0.12)

        def res(v):
            if v == "LMOUTH_R":
                return mouth + rig.chest_vec(V(-0.05, 0.0, -0.02))
            if v == "LMOUTH_L":
                return mouth + rig.chest_vec(V(0.07, 0.0, -0.02))
            return v
        a, b = res(prev[1]["lh"]), res(nxt[1]["lh"])
        tt = 0.0 if nxt[0] == prev[0] else smooth((f - prev[0]) / (nxt[0] - prev[0]))
        s["lh"] = a.lerp(b, tt)
        apply(rig, s)
        rig.key(f)
    finish(rig, act, cyclic=False)


# ---------------------------------------------------------------- cama

def lie_down(rig):
    """Senta na beira da cama (atrás dele), gira subindo as pernas e deita de costas."""
    ga = rig.ground_ankle
    base = standing(rig)
    sit_edge = {"pel": V(0.0, 0.30, 0.60), "ppitch": -6.0, "lean": 10.0, "hp": 8.0,
                "lf": V(0.13, -0.18, ga), "rf": V(-0.13, -0.16, ga), "lfp": 6.0, "rfp": 6.0,
                "lh": V(0.30, 0.32, 0.56), "rh": V(-0.30, 0.32, 0.56), "lfist": 0.1, "rfist": 0.1}
    t = Keys(base, [
        (0, {}),
        (12, {"pel": V(0.0, 0.12, 0.78), "lean": 26.0, "ppitch": 6.0, "hp": 16.0}),
        (24, sit_edge),
        # gira e sobe as pernas para a cama (fica sentado na cama, de frente para os pés dela)
        (40, {"pel": V(0.0, 0.50, 0.61), "pyaw": -60.0, "tyaw": -60.0, "hy": -60.0,
              "lf": V(-0.42, 0.30, 0.60), "rf": V(-0.44, 0.46, 0.59), "lfp": 25.0, "rfp": 25.0, "fyaw": -60.0,
              "lh": V(0.22, 0.38, 0.56), "rh": V(0.05, 0.78, 0.56), "lean": 8.0}),
        (52, {"pel": V(0.0, 0.62, 0.6), "pyaw": -90.0, "tyaw": -90.0, "hy": -90.0, "hp": 6.0,
              "lf": V(-0.80, 0.55, 0.57), "rf": V(-0.80, 0.70, 0.57), "lfp": 35.0, "rfp": 35.0, "fyaw": -90.0,
              "lh": V(0.22, 0.48, 0.56), "rh": V(0.22, 0.78, 0.56), "lean": 6.0}),
        # deita para trás apoiando nos cotovelos
        (64, {"lean": -45.0, "hp": -30.0, "lh": V(0.40, 0.44, 0.58), "rh": V(0.40, 0.82, 0.58)}),
        (78, dict(lying(rig))),
        (90, {}),
    ])
    bake(rig, "lie_down", t)


def get_up(rig):
    ga = rig.ground_ankle
    base = lying(rig)
    t = Keys(base, [
        (0, {}),
        (12, {"pel": V(0.0, 0.62, 0.56), "ppitch": -60.0, "lean": -45.0, "hp": -30.0,
              "lh": V(0.40, 0.44, 0.58), "rh": V(0.40, 0.82, 0.58)}),
        (26, {"pel": V(0.0, 0.62, 0.6), "ppitch": -6.0, "lean": 8.0, "hp": 6.0, "lh": V(0.22, 0.48, 0.56),
              "rh": V(0.22, 0.78, 0.56), "lf": V(-0.80, 0.55, 0.57), "rf": V(-0.80, 0.70, 0.57), "lfp": 35.0, "rfp": 35.0}),
        (42, {"pel": V(0.0, 0.42, 0.61), "pyaw": -45.0, "tyaw": -45.0, "hy": -45.0, "fyaw": -45.0,
              "lf": V(-0.30, 0.10, ga + 0.12), "rf": V(-0.42, 0.24, ga + 0.1), "lfp": 10.0, "rfp": 10.0,
              "lh": V(0.24, 0.40, 0.56), "rh": V(-0.10, 0.70, 0.56)}),
        (54, {"pel": V(0.0, 0.30, 0.60), "pyaw": 0.0, "tyaw": 0.0, "hy": 0.0, "fyaw": 0.0, "lean": 12.0,
              "lf": V(0.13, -0.18, ga), "rf": V(-0.13, -0.16, ga), "lfp": 0.0, "rfp": 0.0,
              "lh": V(0.30, 0.32, 0.56), "rh": V(-0.30, 0.32, 0.56)}),
        (66, {"pel": V(0.0, 0.10, 0.80), "lean": 28.0, "ppitch": 6.0, "hp": 14.0, "lh": V(0.24, 0.12, 0.62),
              "rh": V(-0.24, 0.12, 0.62)}),
        (80, dict(standing(rig))),
    ])
    bake(rig, "get_up", t)


def lie_idle(rig):
    base = lying(rig)
    frames = 180
    t = Keys(base, [(0, {}), (frames, {})])

    def extra(s, f):
        b = _breath(f, 90)
        s["lean"] = -90.0 + 1.5 * b
        s["hr"] = 6.0 * math.sin(2 * math.pi * f / frames)
        s["lh"] = s["lh"] + V(0, 0, 0.012 * b)
    bake(rig, "lie_idle", t, cyclic=True, step=6, extra=extra)


# ---------------------------------------------------------------- trabalho (garçom, limpeza, cozinha)

def waiter_order(rig):
    """Anota o pedido: tabuinha na mão esquerda, a direita escreve; olha o freguês e acena."""
    base = standing(rig)
    slate = V(0.06, -0.30, 1.13)
    base.update({"lh": slate, "lfist": 0.7, "rh": slate + V(-0.1, -0.02, 0.03), "rfist": 0.8,
                 "lean": 6.0, "hp": 6.0})
    t = Keys(base, [
        (0, {"hp": -4.0, "jaw": 0.0}), (8, {"jaw": 6.0}), (12, {"jaw": 1.0}), (16, {"jaw": 5.0, "hp": -2.0}),
        (22, {"hp": 24.0, "jaw": 0.0}), (40, {"hp": 24.0}), (46, {"hp": -6.0}), (50, {"hp": 6.0}),
        (54, {"hp": -4.0}), (60, {"hp": 2.0}),
    ])

    def extra(s, f):
        if 20 <= f <= 42:
            k = (f - 20) / 22.0
            s["rh"] = slate + V(-0.08 + 0.1 * k, -0.03, 0.04 + 0.015 * math.sin(f * 1.7))
    bake(rig, "waiter_order", t, extra=extra)


def place_on_table(rig):
    """Garçom ao lado da mesa (à frente dele): abaixa a bandeja e põe os pratos/copos no tampo."""
    base = standing(rig)
    tray_l = V(0.04, -0.32, 1.08)
    base.update({"lh": tray_l, "lfist": 0.15, "rh": V(-0.18, -0.30, 1.09), "rfist": 0.4, "lean": 4.0, "hp": 10.0})
    st = rig.rest_head["root"]
    t = Keys(base, [
        (0, {}),
        (16, {"lean": 18.0, "hp": 24.0, "lh": V(0.04, -0.46, 0.95), "rh": V(-0.18, -0.46, 0.96),
              "pel": st + V(0, 0.04, -0.07)}),
        (22, {"rh": V(-0.10, -0.52, 0.92), "rfist": 0.7}),
        (30, {"rh": V(-0.22, -0.64, TABLE_Z + 0.07), "lean": 24.0}),
        (36, {"rh": V(-0.12, -0.50, 0.94)}),
        (42, {"rh": V(-0.18, -0.46, 0.96), "rfist": 0.4}),
        (54, dict(base)),
    ])
    bake(rig, "place_on_table", t)


def wipe_table(rig):
    base = standing(rig)
    st = rig.rest_head["root"]
    base.update({"lean": 30.0, "hp": 30.0, "pel": st + V(0, 0.05, -0.08), "lh": V(0.24, -0.52, TABLE_Z + 0.03),
                 "lfist": 0.1, "rfist": 0.5, "lf": V(0.15, -0.08, rig.ground_ankle), "rf": V(-0.14, 0.10, rig.ground_ankle)})
    frames = 48
    t = Keys(base, [(0, {}), (frames, {})])

    def extra(s, f):
        a = 2 * math.pi * f / frames
        s["rh"] = V(-0.08 + 0.14 * math.cos(a), -0.58 + 0.08 * math.sin(a), TABLE_Z + 0.03)
        s["tyaw"] = 6.0 * math.cos(a)
        s["lean"] = 30.0 + 2.0 * math.sin(a)
    bake(rig, "wipe_table", t, cyclic=True, step=3, extra=extra)


def sweep(rig):
    """Varrendo: vassoura nas duas mãos (direita embaixo), varre de um lado para o outro."""
    base = standing(rig)
    st = rig.rest_head["root"]
    base.update({"lean": 16.0, "hp": 22.0, "pel": st + V(0, 0.03, -0.06), "lfist": 0.9, "rfist": 0.9,
                 "lf": V(0.16, -0.1, rig.ground_ankle), "rf": V(-0.14, 0.14, rig.ground_ankle)})
    frames = 44
    t = Keys(base, [(0, {}), (frames, {})])

    def extra(s, f):
        a = math.sin(2 * math.pi * f / frames)
        s["rh"] = V(-0.10 + 0.20 * a, -0.30, 0.92)
        s["lh"] = V(0.02 + 0.08 * a, -0.14, 1.22)
        s["tyaw"] = -14.0 * a
        s["pel"] = st + V(0.03 * a, 0.03, -0.06)
    bake(rig, "sweep", t, cyclic=True, step=2, extra=extra)


def stir_pot(rig):
    base = standing(rig)
    st = rig.rest_head["root"]
    base.update({"lean": 14.0, "hp": 28.0, "pel": st + V(0, 0.02, -0.04), "rfist": 0.9,
                 "lh": V(0.24, -0.16, 1.0), "lfist": 0.4})
    frames = 60
    t = Keys(base, [(0, {}), (frames, {})])

    def extra(s, f):
        a = 2 * math.pi * f / frames
        s["rh"] = V(-0.04 + 0.09 * math.cos(a), -0.50 + 0.09 * math.sin(a), 1.02)
        s["tyaw"] = 4.0 * math.cos(a)
    bake(rig, "stir_pot", t, cyclic=True, step=3, extra=extra)


def pour_drink(rig):
    """No balcão: caneca na mão esquerda, jarra na direita inclinando sobre ela."""
    base = standing(rig)
    base.update({"lean": 8.0, "hp": 22.0})
    mug = V(0.04, -0.42, 1.14)
    jug_hi = V(-0.10, -0.40, 1.30)
    t = Keys(base, [
        (0, {}),
        (12, {"lh": mug, "lfist": 0.85, "rh": V(-0.18, -0.36, 1.10), "rfist": 0.9}),
        (22, {"rh": jug_hi, "tilt": 0.0}),
        (28, {"tilt": 1.0}), (44, {"tilt": 1.0}), (50, {"tilt": 0.0}),
        (58, {"rh": V(-0.18, -0.36, 1.10)}),
        (66, {"lh": V(0.06, -0.36, 1.08)}),
    ])

    def dirs(s, f):
        d = {}
        if s.get("rh") is not None:
            k = s.get("tilt", 0.0) or 0.0
            d["R"] = (D(-0.2, -1.0, 0.0), V(0, 0, 1).lerp(D(0.9, -0.1, 0.4), k).normalized())
        if s.get("lh") is not None:
            d["L"] = (D(0.2, -1.0, 0.0), V(0, 0, 1))
        return d
    bake(rig, "pour_drink", t, dirs=dirs)


# ---------------------------------------------------------------- clima e corpo

def warm_hands(rig):
    base = standing(rig)
    st = rig.rest_head["root"]
    base.update({"lean": 10.0, "hp": 14.0, "pel": st + V(0, 0.02, -0.06), "shl": 6.0, "shr": 6.0,
                 "lfist": 0.15, "rfist": 0.15})
    frames = 90
    t = Keys(base, [(0, {}), (frames, {})])

    def extra(s, f):
        p = f / frames
        rub = max(0.0, math.sin(2 * math.pi * p * 2 - 1.0))
        k = math.sin(2 * math.pi * p * 12) * rub
        s["lh"] = V(0.10 - 0.05 * rub, -0.44, 1.06 + 0.03 * k)
        s["rh"] = V(-0.10 + 0.05 * rub, -0.44, 1.06 - 0.03 * k)
        s["lean"] = 10.0 + 1.5 * _breath(f, 45)

    def dirs(s, f):
        return {"L": (D(0, -1, -0.6), D(-0.6, 0, 0.8)), "R": (D(0, -1, -0.6), D(0.6, 0, 0.8))}
    bake(rig, "warm_hands", t, cyclic=True, step=2, extra=extra, dirs=dirs)


def rub_hands(rig):
    """Frio: esfrega as mãos na frente da boca e sopra nelas, ombros encolhidos."""
    base = standing(rig)
    t = Keys(base, [(0, {}), (10, {"shl": 10.0, "shr": 10.0, "hp": 10.0, "lean": 6.0}), (60, {}), (70, dict(base))])

    def extra(s, f):
        if 8 <= f <= 62:
            k = math.sin(f * 1.4)
            near = smooth(min((f - 8) / 6.0, 1.0)) * smooth(min((62 - f) / 6.0, 1.0))
            m = V(0.0, -0.22, 1.42)
            s["lh"] = V(0.04, -0.24, 1.2).lerp(m + V(0.03, 0, 0.03 * k), near)
            s["rh"] = V(-0.04, -0.24, 1.2).lerp(m + V(-0.03, 0, -0.03 * k), near)
            s["lfist"] = s["rfist"] = 0.3
            s["jaw"] = 8.0 if 34 <= f <= 46 else 0.0
    bake(rig, "rub_hands", t, step=2, extra=extra)


def wipe_face(rig):
    """Passa a mão na testa (suor ou chuva) e sacode a mão."""
    base = standing(rig)
    t = Keys(base, [
        (0, {}), (8, {"rh": V(-0.10, -0.16, 1.70), "rfist": 0.1, "hp": 8.0}),
        (16, {"rh": V(0.08, -0.15, 1.71), "hr": 6.0}), (20, {"rh": V(0.10, -0.14, 1.64)}),
        (28, {"rh": V(-0.30, -0.18, 1.12), "hp": 4.0, "hr": 0.0}), (32, {"rh": V(-0.34, -0.20, 1.06)}),
        (36, {"rh": V(-0.30, -0.18, 1.12)}), (44, dict(base)),
    ])
    bake(rig, "wipe_face", t)


def shake_off(rig):
    """Sacode a água das mãos e dos braços."""
    base = standing(rig)
    t = Keys(base, [(0, {}), (40, {})])

    def extra(s, f):
        env = smooth(min(f / 6.0, 1.0)) * smooth(min((40 - f) / 8.0, 1.0))
        k = math.sin(f * 2.6) * env
        s["lswing"] = 10.0 + 14.0 * k
        s["rswing"] = 10.0 - 14.0 * k
        s["lelbow"] = s["relbow"] = 30.0
        s["shl"] = s["shr"] = 5.0 * env
        s["hp"] = 12.0 * env
    bake(rig, "shake_off", t, step=1, extra=extra)


def catch_breath(rig):
    """Cansado depois de correr: mãos nos joelhos, respiração pesada, e levanta."""
    base = standing(rig)
    st = rig.rest_head["root"]
    ga = rig.ground_ankle
    bent = {"pel": st + V(0, 0.10, -0.14), "lean": 46.0, "hp": 10.0, "ppitch": 14.0,
            "lf": V(0.16, -0.08, ga), "rf": V(-0.16, 0.0, ga),
            "lh": V(0.15, -0.30, 0.58), "rh": V(-0.15, -0.26, 0.58), "lfist": 0.1, "rfist": 0.1}
    t = Keys(base, [(0, {}), (14, bent), (64, bent), (80, dict(base))])

    def extra(s, f):
        if 10 <= f <= 66:
            b = math.sin(f * 0.75)
            s["lean"] += 3.0 * b
            s["shl"] = s["shr"] = 3.0 * b
            s["jaw"] = 5.0 + 3.0 * b
    bake(rig, "catch_breath", t, step=2, extra=extra)


# ---------------------------------------------------------------- gestos e emoções

def wave(rig):
    base = standing(rig)
    t = Keys(base, [(0, {}), (8, {"rh": V(-0.34, -0.14, 1.66), "rfist": 0.0, "hp": -2.0}), (30, {}), (40, dict(base))])

    def extra(s, f):
        if 8 <= f <= 30:
            s["rh"] = V(-0.34 + 0.07 * math.sin((f - 8) * 0.9), -0.14, 1.66)
    bake(rig, "wave", t, step=2, extra=extra)


def talk_gesture(rig):
    base = standing(rig)
    t = Keys(base, [(0, {}), (60, {})])

    def extra(s, f):
        env = smooth(min(f / 8.0, 1.0)) * smooth(min((60 - f) / 10.0, 1.0))
        g = math.sin(f * 0.21)
        s["rh"] = V(-0.24, -0.30, 1.02).lerp(V(-0.22, -0.38 - 0.04 * g, 1.12 + 0.06 * g), env)
        s["lh"] = V(0.24, -0.28, 1.0).lerp(V(0.20, -0.34, 1.06 - 0.04 * g), env * 0.7)
        s["rfist"] = s["lfist"] = 0.15
        s["hy"] = 8.0 * math.sin(f * 0.11) * env
        s["jaw"] = 7.0 * max(0.0, math.sin(f * 0.95)) * env
    bake(rig, "talk_gesture", t, step=2, extra=extra)


def cheer(rig):
    base = standing(rig)
    t = Keys(base, [(0, {}), (8, {"rh": V(-0.22, -0.08, 1.90), "rfist": 0.95, "hp": -12.0, "jaw": 12.0}),
                    (22, {"rh": V(-0.24, -0.10, 1.84)}), (28, {"rh": V(-0.22, -0.08, 1.92), "jaw": 8.0}),
                    (40, dict(base))])
    bake(rig, "cheer", t)


def laugh(rig):
    base = standing(rig)
    t = Keys(base, [(0, {}), (8, {"lean": -6.0, "hp": -18.0, "lh": V(0.06, -0.20, 1.02), "lfist": 0.2}),
                    (30, {"lean": 14.0, "hp": 10.0}), (42, {"lean": 4.0, "hp": 0.0}), (52, dict(base))])

    def extra(s, f):
        if 4 <= f <= 44:
            k = math.sin(f * 1.6)
            s["shl"] = s["shr"] = 4.0 * k
            s["jaw"] = 10.0 + 4.0 * k
    bake(rig, "laugh", t, step=1, extra=extra)


def startle(rig):
    base = standing(rig)
    st = rig.rest_head["root"]
    ga = rig.ground_ankle
    t = Keys(base, [(0, {}),
                    (6, {"pel": st + V(0, 0.10, -0.06), "lean": -8.0, "hp": -10.0, "jaw": 10.0,
                         "lh": V(0.16, -0.30, 1.38), "rh": V(-0.16, -0.30, 1.38), "lfist": 0.0, "rfist": 0.0,
                         "rf": V(-0.12, 0.25, ga)}),
                    (20, {}), (36, dict(base))])
    bake(rig, "startle", t)


def sad_idle(rig):
    base = standing(rig)
    base.update({"lean": 9.0, "hp": 26.0, "shl": -4.0, "shr": -4.0, "lswing": 1.0, "rswing": 1.0})
    frames = 120
    t = Keys(base, [(0, {}), (frames, {})])

    def extra(s, f):
        b = _breath(f, 80)
        s["lean"] += 1.2 * b
        s["hy"] = 8.0 * math.sin(2 * math.pi * f / frames)
    bake(rig, "sad_idle", t, cyclic=True, step=6, extra=extra)


def play_lute(rig):
    base = standing(rig)
    base.update({"lean": 4.0, "hp": 16.0, "hy": 10.0, "lh": V(0.34, -0.26, 1.26), "lfist": 0.7, "rfist": 0.4})
    frames = 40
    t = Keys(base, [(0, {}), (frames, {})])

    def extra(s, f):
        a = math.sin(2 * math.pi * f / frames * 2)
        s["rh"] = V(-0.06, -0.24, 1.02 + 0.04 * a)
        s["lh"] = V(0.34, -0.26, 1.26 + 0.01 * math.sin(2 * math.pi * f / frames))
        s["hr"] = 4.0 * math.sin(2 * math.pi * f / frames)
    bake(rig, "play_lute", t, cyclic=True, step=2, extra=extra)


def hang_laundry(rig):
    """Pendura roupa no varal: abaixa até o cesto, sobe com o pano e prende no varal."""
    base = standing(rig)
    st = rig.rest_head["root"]
    t = Keys(base, [
        (0, {"lh": V(0.14, -0.32, 1.74), "rh": V(-0.14, -0.32, 1.74), "hp": -24.0, "lfist": 0.7, "rfist": 0.7}),
        (20, {"lh": V(0.10, -0.30, 1.76), "rh": V(-0.10, -0.30, 1.76)}),
        (40, {"lh": V(0.10, -0.40, 0.62), "rh": V(-0.10, -0.40, 0.62), "lean": 38.0, "hp": 30.0,
              "pel": st + V(0, 0.08, -0.12)}),
        (52, {}),
        (72, {"lh": V(0.14, -0.32, 1.74), "rh": V(-0.14, -0.32, 1.74), "lean": 2.0, "hp": -24.0, "pel": base["pel"]}),
        (90, {}),
    ])
    bake(rig, "hang_laundry", t, cyclic=True)


# ---------------------------------------------------------------- carregar (camada do tronco)

def hold_tray(rig):
    base = standing(rig)
    base.update({"lh": V(0.04, -0.32, 1.08), "rh": V(-0.20, -0.30, 1.09), "lfist": 0.12, "rfist": 0.4,
                 "lean": 2.0, "hp": 4.0})

    def dirs(s, f):
        return {"L": (D(0.0, -1.0, 0.0), D(-1.0, 0.0, 0.2))}
    bake(rig, "hold_tray", Keys(base, [(0, {}), (30, {}), (60, {})]), cyclic=True, dirs=dirs)


def carry_crate(rig):
    base = standing(rig)
    base.update({"lh": V(0.21, -0.30, 0.98), "rh": V(-0.21, -0.30, 0.98), "lfist": 0.5, "rfist": 0.5,
                 "lean": -4.0, "hp": -2.0, "shl": 4.0, "shr": 4.0})
    bake(rig, "carry_crate", Keys(base, [(0, {}), (30, {}), (60, {})]), cyclic=True)


def shield_head(rig):
    """Chuva: as duas mãos seguram a capa/pano por cima da cabeça, ombros encolhidos."""
    base = standing(rig)
    base.update({"lh": V(0.13, -0.06, 1.86), "rh": V(-0.13, -0.06, 1.86), "lfist": 0.8, "rfist": 0.8,
                 "lean": 9.0, "hp": 14.0, "shl": 6.0, "shr": 6.0})
    bake(rig, "shield_head", Keys(base, [(0, {}), (30, {}), (60, {})]), cyclic=True)


def create_all(rig):
    for fn in (sit_down, stand_up, sit_idle, sit_rest, sit_talk, sit_cards, sit_sleep, sit_drink, sit_eat,
               sit_wipe_mouth, lie_down, get_up, lie_idle, waiter_order, place_on_table, wipe_table, sweep,
               stir_pot, pour_drink, warm_hands, rub_hands, wipe_face, shake_off, catch_breath, wave,
               talk_gesture, cheer, laugh, startle, sad_idle, play_lute, hang_laundry, hold_tray, carry_crate,
               shield_head):
        fn(rig)

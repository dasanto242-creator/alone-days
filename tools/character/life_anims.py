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


class At:
    """Alvo da mão PRESO AO CORPO (resolvido depois de montar tronco e cabeça daquele quadro):
    kind = "mouth" (frente da boca), "face" (osso da cabeça), "chest" (meio dos ombros),
    "shL"/"shR" (ombro), "hang" (mão solta ao lado do corpo). off no referencial do osso
    (x esquerda, y trás, z cima). Assim a mão vai à boca/testa de verdade mesmo com o tronco
    inclinado ou a cabeça baixa, em vez de um ponto fixo no espaço que acabava dentro do peito."""

    def __init__(self, kind, off=(0.0, 0.0, 0.0)):
        self.kind = kind
        self.off = Vector(off)

    def resolve(self, rig, side, s):
        k, o = self.kind, self.off
        if k == "mouth":
            return mouth_pos(rig, 0.1) + rig.world("head") @ o
        if k == "face":
            return rig.pos("head") + rig.world("head") @ o
        if k == "chest":
            return (rig.shoulder_pos("L") + rig.shoulder_pos("R")) * 0.5 + rig.chest_vec(o)
        if k in ("shL", "shR"):
            return rig.shoulder_pos(k[2]) + rig.chest_vec(o)
        return hang_grip(rig, side, s) + rig.chest_vec(o)


class Mix:
    """Mistura de dois alvos (At, Vector ou None = mão solta), resolvida no quadro."""

    def __init__(self, a, b, t):
        self.a, self.b, self.t = a, b, t

    def resolve(self, rig, side, s):
        return _res(self.a, rig, side, s).lerp(_res(self.b, rig, side, s), self.t)


def _res(x, rig, side, s):
    if x is None:
        return hang_grip(rig, side, s)
    if isinstance(x, (At, Mix)):
        return x.resolve(rig, side, s)
    return x


def hang_grip(rig, side, s):
    """Onde a mão fica pendurada (mesma conta do arm_pendulum), para sair/voltar dela suave."""
    a = rig.arm_rest[side]
    sx = 1.0 if side == "L" else -1.0
    sh = rig.shoulder_pos(side)
    sw = s.get(side.lower() + "swing", 3.0)
    el = s.get(side.lower() + "elbow", 14.0)

    def dir_at(deg):
        r = math.radians(deg)
        return rig.chest_vec(Vector((0.0, -math.sin(r), -math.cos(r))))
    lateral = rig.chest_vec(Vector((sx, 0, 0)))
    upper = (dir_at(sw) + lateral * 0.08).normalized()
    elbow = sh + upper * a["l1"]
    fore = (dir_at(sw + el) + lateral * 0.04).normalized()
    return elbow + fore * (a["l2"] + 0.07)


def _lerp_hand(a, b, t):
    """Alvos de mão: None (solta) <-> ponto vira mistura suave, sem estalo no meio do caminho."""
    if (a is None) != (b is None) or isinstance(a, (At, Mix)) or isinstance(b, (At, Mix)):
        if t <= 0.0:
            return a
        if t >= 1.0:
            return b
        return Mix(a, b, t)
    return _lerp(a, b, t)


def _lerp(a, b, t):
    if isinstance(a, (At, Mix)) or isinstance(b, (At, Mix)):
        if t <= 0.0:
            return a
        if t >= 1.0:
            return b
        return Mix(a, b, t)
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
                return {n: (_lerp_hand if n in ("lh", "rh") else _lerp)(p0.get(n), p1.get(n), t)
                        for n in set(p0) | set(p1)}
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
    hd = dict(hand_dirs or {})
    for side in ("L", "R"):
        target = s[side.lower() + "h"]
        fist = s[side.lower() + "fist"]
        sx = 1.0 if side == "L" else -1.0
        # orientação da mão no referencial do peito (opcional): s["ldir"] = (dedos, polegar)
        cd = s.get(side.lower() + "dir")
        if cd is not None and side not in hd:
            hd[side] = (rig.chest_vec(Vector(cd[0])).normalized(), rig.chest_vec(Vector(cd[1])).normalized())
        pole_v = s.get(side.lower() + "pole")
        pole = rig.chest_vec(Vector(pole_v) if pole_v is not None else V(sx * 0.6, 0.55, -0.6))
        if target is None:
            arm_pendulum(rig, side, s[side.lower() + "swing"], s[side.lower() + "elbow"], out=0.08, fist=fist)
            continue
        target = _res(target, rig, side, s)
        if side in hd:
            fwd, thumb = hd[side]
            rig.hand(side, target, fwd=fwd, thumb=thumb, fist=fist, pole=pole)
        else:
            rig.hand(side, target, fist=fist, pole=pole)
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
    """Frio: leva as mãos juntas à frente da boca (cotovelos para baixo), esfrega uma na outra,
    sopra dentro delas duas vezes e baixa os braços. A fumaça do bafo sai da boca entre as mãos."""
    base = standing(rig)
    up = {"shl": 9.0, "shr": 9.0, "hp": 12.0, "lean": 7.0, "lfist": 0.25, "rfist": 0.25,
          "lpole": V(0.35, -0.1, -1.0), "rpole": V(-0.35, -0.1, -1.0),
          # palmas uma de frente para a outra, dedos para cima
          "ldir": (V(0.0, -0.25, 1.0), V(0.0, 1.0, 0.0)), "rdir": (V(0.0, -0.25, 1.0), V(0.0, 1.0, 0.0))}
    at_l = At("mouth", (0.03, -0.05, -0.14))
    at_r = At("mouth", (-0.03, -0.05, -0.14))
    t = Keys(base, [
        (0, {}),
        (12, dict(up, lh=at_l, rh=at_r)),
        (64, {}),
        (78, {"lh": None, "rh": None, "shl": 0.0, "shr": 0.0, "hp": 1.0, "lean": 2.0,
              "lfist": 0.22, "rfist": 0.22}),
    ])

    def extra(s, f):
        if 12 <= f <= 64:
            k = math.sin((f - 12) * 0.95)
            blow = 30 <= f <= 38 or 48 <= f <= 56
            if blow:   # sopra: mãos em concha um pouco abertas, junto da boca
                s["lh"] = At("mouth", (0.035, -0.03, -0.13))
                s["rh"] = At("mouth", (-0.035, -0.03, -0.13))
                s["hp"] = 16.0
            else:      # esfrega: uma sobe enquanto a outra desce
                s["lh"] = At("mouth", (0.028, -0.05, -0.15 + 0.03 * k))
                s["rh"] = At("mouth", (-0.028, -0.05, -0.15 - 0.03 * k))
    bake(rig, "rub_hands", t, step=1, extra=extra)


def wipe_face(rig):
    """Passa a palma na testa (chuva ou suor) da esquerda para a direita e sacode a água da mão."""
    base = standing(rig)
    palm = {"rdir": (V(1.0, 0.0, 0.15), V(0.0, -0.3, 1.0)), "rpole": V(-0.6, -0.5, -0.6), "rfist": 0.05}
    t = Keys(base, [
        (0, {}),
        (10, dict(palm, rh=At("face", (0.06, -0.125, 0.065)), hp=4.0, hy=-4.0)),
        (22, {"rh": At("face", (-0.05, -0.12, 0.065)), "hp": -4.0, "hy": 6.0, "hr": -3.0}),
        (26, {"rh": At("face", (-0.10, -0.09, 0.05)), "hr": 0.0}),
        # mão desce para o lado e sacode a água (punho solto)
        (32, {"rh": At("shR", (-0.10, -0.30, -0.48)), "rdir": (V(-0.2, -0.6, -0.8), V(0.0, -1.0, 0.0)),
              "rpole": V(-0.5, 0.3, -1.0),
              "rfist": 0.1, "hp": 6.0, "hy": -8.0}),
        (44, {}),
        (54, {"rh": None, "hp": 1.0, "hy": 0.0, "rfist": 0.22}),
    ])

    def extra(s, f):
        if 32 <= f <= 44:
            k = math.sin((f - 32) * 2.4)
            s["rh"] = At("shR", (-0.10, -0.30 + 0.02 * k, -0.48 + 0.035 * k))
    bake(rig, "wipe_face", t, step=1, extra=extra)


def shake_off(rig):
    """Saiu da chuva: sacode a água dos braços e das mãos (antebraços à frente, punhos soltos)."""
    base = standing(rig)
    hold = {"lh": At("shL", (0.12, -0.32, -0.40)), "rh": At("shR", (-0.12, -0.32, -0.40)),
            "ldir": (V(0.1, -1.0, -0.5), V(-0.6, 0.0, 0.8)), "rdir": (V(-0.1, -1.0, -0.5), V(0.6, 0.0, 0.8)),
            "lfist": 0.08, "rfist": 0.08, "hp": 14.0, "lean": 6.0,
            "lpole": V(0.6, 0.6, -0.5), "rpole": V(-0.6, 0.6, -0.5)}
    t = Keys(base, [(0, {}), (8, hold), (38, {}), (48, {"lh": None, "rh": None, "lfist": 0.22, "rfist": 0.22,
                                                         "hp": 1.0, "lean": 2.0})])

    def extra(s, f):
        if 8 <= f <= 38:
            env = smooth(min((f - 8) / 4.0, 1.0)) * smooth(min((38 - f) / 4.0, 1.0))
            k = math.sin(f * 2.5) * env
            s["lh"] = At("shL", (0.12, -0.32, -0.40 + 0.05 * k))
            s["rh"] = At("shR", (-0.12, -0.32, -0.40 - 0.05 * k))
            s["shl"] = 4.0 + 2.0 * k
            s["shr"] = 4.0 - 2.0 * k
    bake(rig, "shake_off", t, step=1, extra=extra)


# ---------------------------------------------------------------- parado conforme o clima (laços)

def idle_cold(rig):
    """Parado no frio: braços cruzados se abraçando, ombros encolhidos, cabeça baixa, tremendo,
    esfregando os braços de vez em quando e batendo um pé. Bafo pela boca (fumaça no jogo)."""
    ga = rig.ground_ankle
    st = rig.rest_head["root"]
    base = standing(rig)
    base.update({"pel": st + V(0, 0.0, -0.04), "lean": 8.0, "hp": 14.0, "shl": 12.0, "shr": 12.0,
                 "lf": V(0.09, -0.04, ga), "rf": V(-0.09, 0.04, ga),
                 "lfist": 0.45, "rfist": 0.45,
                 "lpole": V(0.5, -0.5, -1.0), "rpole": V(-0.5, -0.5, -1.0),
                 "rdir": (V(1.0, -0.3, -0.1), V(0.0, -0.2, 1.0)), "ldir": (V(-1.0, -0.3, -0.1), V(0.0, -0.2, 1.0))})
    frames = 180
    t = Keys(base, [(0, {}), (frames, {})])

    def extra(s, f):
        p = f / frames
        # esfrega os braços (sobe/desce) em dois trechos do laço
        rub = max(0.0, math.sin(2 * math.pi * p * 2 - 0.6)) ** 2
        k = math.sin(f * 0.55) * rub
        s["rh"] = At("shL", (0.02, -0.12, -0.16 + 0.05 * k))
        s["lh"] = At("shR", (-0.02, -0.15, -0.24 - 0.05 * k))
        # tremedeira fina (mais forte fora da esfregação)
        sh = math.sin(f * 1.3) * (1.0 - 0.6 * rub)
        s["troll"] = 0.9 * sh
        s["shl"] = 12.0 + 1.4 * sh
        s["shr"] = 12.0 - 1.4 * sh
        s["lean"] = 8.0 + 1.2 * _breath(f, 60)
        s["hy"] = 10.0 * math.sin(2 * math.pi * p + 0.8)
        # bate o pé esquerdo no chão para esquentar (uma vez por laço)
        tap = max(0.0, math.sin(2 * math.pi * (p - 0.62) * 4.0)) if 0.62 <= p <= 0.87 else 0.0
        s["lf"] = V(0.09, -0.04, ga + 0.05 * tap)
        s["lfp"] = -12.0 * tap
    bake(rig, "idle_cold", t, cyclic=True, step=1, extra=extra)


def idle_rain(rig):
    """Parado na chuva: encolhido, cabeça baixa, braços dobrados junto ao corpo segurando os
    cotovelos; de vez em quando levanta o rosto para o céu e volta."""
    st = rig.rest_head["root"]
    base = standing(rig)
    base.update({"pel": st + V(0, 0.0, -0.035), "lean": 9.0, "hp": 18.0, "shl": 9.0, "shr": 9.0,
                 "lfist": 0.4, "rfist": 0.4,
                 "lpole": V(0.5, -0.5, -1.0), "rpole": V(-0.5, -0.5, -1.0),
                 "rdir": (V(1.0, -0.3, -0.2), V(0.0, -0.2, 1.0)), "ldir": (V(-1.0, -0.3, -0.2), V(0.0, -0.2, 1.0)),
                 "rh": At("shL", (0.03, -0.14, -0.23)), "lh": At("shR", (-0.03, -0.17, -0.29))})
    frames = 210
    t = Keys(base, [(0, {}), (110, {}), (128, {"hp": -14.0, "hy": 8.0, "shl": 6.0, "shr": 6.0}),
                    (146, {"hp": -12.0, "hy": -4.0}), (166, {"hp": 18.0, "hy": 0.0, "shl": 9.0, "shr": 9.0}),
                    (frames, {})])

    def extra(s, f):
        b = _breath(f, 70)
        s["lean"] = s["lean"] + 1.0 * b
        s["shl"] += 0.8 * b
        s["shr"] += 0.8 * b
        s["troll"] = 0.4 * math.sin(f * 1.1)
    bake(rig, "idle_rain", t, cyclic=True, step=1, extra=extra)


def idle_hot(rig):
    """Parado no calor: ombros soltos, se abanando com a mão perto do rosto, respiração funda."""
    base = standing(rig)
    base.update({"lean": 1.0, "hp": -2.0, "lfist": 0.15, "rfist": 0.05})
    frames = 180
    fan = {"rh": At("face", (-0.07, -0.30, 0.0)), "rpole": V(-0.8, 0.2, -0.5),
           "rdir": (V(0.2, -0.3, 1.0), V(0.0, 1.0, 0.0))}
    t = Keys(base, [(0, {}), (40, {}), (52, fan), (120, {}), (134, {"rh": None}), (frames, {})])

    def extra(s, f):
        b = _breath(f, 90)
        s["lean"] = s["lean"] + 2.0 * b
        s["shl"] = s["shr"] = 1.6 * b
        if 52 <= f <= 120:
            k = math.sin((f - 52) * 0.9)
            s["rh"] = At("face", (-0.07 + 0.04 * k, -0.30, 0.0))
            s["rdir"] = (V(0.2 + 0.5 * k, -0.3, 1.0), V(0.0, 1.0, 0.0))
    bake(rig, "idle_hot", t, cyclic=True, step=1, extra=extra)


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



# ================================================================ trabalho no chão, mecanismos, objetos

def kneeling(rig):
    """Ajoelhado na perna direita (joelho no chão, pé apoiado nos dedos atrás), pé esquerdo
    plano à frente, tronco inclinado para o chão. Âncora = onde estava em pé."""
    s = standing(rig)
    ga = rig.ground_ankle
    s.update({"pel": V(0.0, 0.08, 0.48), "ppitch": 14.0, "lean": 44.0, "hp": 22.0,
              "lf": V(0.15, -0.30, ga), "lfp": 0.0,
              "rf": V(-0.13, 0.42, ga + 0.05), "rfp": -50.0})
    return s


def kneel_work(rig):
    """Ajoelhado trabalhando com as mãos no chão à frente: esfolar, armar laço, mexer na terra.
    A mão esquerda segura, a direita puxa/corta em passadas curtas."""
    base = kneeling(rig)
    base.update({"lfist": 0.6, "rfist": 0.75})
    frames = 72
    t = Keys(base, [(0, {}), (frames, {})])

    def extra(s, f):
        a = 2 * math.pi * f / frames
        s["lh"] = V(0.10 + 0.02 * math.sin(a), -0.66, 0.12 + 0.02 * math.cos(a))
        k = (math.sin(a * 3) + 1.0) * 0.5
        s["rh"] = V(-0.16 + 0.14 * k, -0.62 - 0.05 * k, 0.12 + 0.06 * (1.0 - k))
        s["tyaw"] = 4.0 * math.sin(a * 3)
        s["hp"] = 24.0 + 3.0 * math.sin(a)

    def dirs(s, f):
        return {"L": (D(0.1, -1.0, -0.8), D(-0.8, 0.0, 0.4)), "R": (D(-0.1, -1.0, -0.8), D(0.8, 0.0, 0.4))}
    bake(rig, "kneel_work", t, cyclic=True, step=2, extra=extra, dirs=dirs)


def kneel_inspect(rig):
    """Rastro: ajoelha, toca a pegada com dois dedos, esfrega a terra, levanta a cabeça olhando
    para onde o rastro segue. Termina ainda ajoelhado (o jogo levanta com a transição)."""
    base = kneeling(rig)
    touch = V(-0.12, -0.62, 0.06)
    t = Keys(base, [
        (0, {"rh": None, "hp": 12.0}),
        (16, {"rh": touch, "rfist": 0.35, "hp": 30.0, "lh": V(0.17, -0.34, 0.42), "lfist": 0.4}),
        (40, {"rh": touch + V(0.03, 0.02, 0.0)}),
        (52, {"rh": V(-0.10, -0.42, 0.42), "hp": 26.0}),
        (70, {"hp": -14.0, "lean": 30.0, "hy": -12.0, "rh": V(-0.08, -0.40, 0.40)}),
        (96, {"hy": 14.0}),
        (110, {"hy": 0.0, "hp": 0.0}),
    ])

    def extra(s, f):
        if 16 <= f <= 40:
            s["rh"] = touch + V(0.02 * math.sin(f * 0.8), 0.0, 0.0)

    def dirs(s, f):
        return {"R": (D(-0.1, -1.0, -1.2), D(0.8, 0.0, 0.3))}
    bake(rig, "kneel_inspect", t, step=2, extra=extra, dirs=dirs)


def hammer_stake(rig):
    """Ajoelhado batendo a estaca da barraca: esquerda segura a estaca no chão, direita bate com a
    marreta (sobe devagar, desce rápido)."""
    base = kneeling(rig)
    base.update({"lh": V(0.04, -0.62, 0.16), "lfist": 0.85, "rfist": 0.95, "lean": 42.0, "hp": 24.0})
    frames = 40
    t = Keys(base, [(0, {}), (frames, {})])

    def extra(s, f):
        p = f / frames
        k = p / 0.7 if p < 0.7 else 1.0 - (p - 0.7) / 0.3
        k = smooth(max(0.0, min(1.0, k)))
        s["rh"] = V(-0.10, -0.60 + 0.06 * k, 0.30 + 0.45 * k)
        s["tyaw"] = -6.0 * k
        s["lean"] = 42.0 - 8.0 * k

    def dirs(s, f):
        return {"L": (D(0, -0.3, -1.0), D(-1, 0, 0)), "R": (D(0.3, -1.0, 0.0), D(0, 0, 1))}
    bake(rig, "hammer_stake", t, cyclic=True, step=2, extra=extra, dirs=dirs)


def pull_lever(rig):
    """Em pé: estica os braços, agarra a alavanca no alto com as duas mãos e puxa para baixo
    com o peso do corpo; solta e volta."""
    base = standing(rig)
    hi_l, hi_r = V(0.06, -0.52, 1.42), V(-0.06, -0.52, 1.42)
    lo_l, lo_r = V(0.06, -0.40, 0.98), V(-0.06, -0.40, 0.98)
    grip = {"lfist": 0.9, "rfist": 0.9}
    t = Keys(base, [
        (0, {}),
        (14, dict(grip, lh=hi_l, rh=hi_r, hp=-8.0, lean=0.0)),
        (22, {}),
        (38, {"lh": lo_l, "rh": lo_r, "lean": 22.0, "hp": 12.0, "pel": rig.rest_head["root"] + V(0, 0.06, -0.10)}),
        (46, {}),
        (60, {"lh": None, "rh": None, "lean": 2.0, "hp": 1.0, "pel": rig.rest_head["root"] + V(0, 0, -0.025),
              "lfist": 0.22, "rfist": 0.22}),
    ])

    def dirs(s, f):
        return {"L": (D(0, -1.0, 0.3), D(-1, 0, 0)), "R": (D(0, -1.0, 0.3), D(1, 0, 0))}
    bake(rig, "pull_lever", t, step=2, dirs=dirs)


def examine_object(rig):
    """Pega o objeto com as duas mãos na frente do peito, vira devagar olhando, aproxima do rosto
    e baixa de novo (relíquia, livro, inscrição na mão)."""
    base = standing(rig)
    hold_l, hold_r = V(0.08, -0.34, 1.12), V(-0.08, -0.34, 1.12)
    t = Keys(base, [
        (0, {}),
        (16, {"lh": hold_l, "rh": hold_r, "lfist": 0.55, "rfist": 0.55, "hp": 26.0, "lean": 6.0}),
        (50, {"lh": hold_l + V(0.02, 0.06, 0.12), "rh": hold_r + V(0.0, 0.06, 0.12), "hp": 16.0}),
        (80, {"lh": hold_l, "rh": hold_r, "hp": 24.0}),
        (96, {"lh": None, "rh": None, "hp": 1.0, "lean": 2.0, "lfist": 0.22, "rfist": 0.22}),
    ])

    def extra(s, f):
        if 16 <= f <= 80:
            s["tyaw"] = 5.0 * math.sin((f - 16) * 0.12)
            s["hr"] = 6.0 * math.sin((f - 16) * 0.09)

    def dirs(s, f):
        a = 0.6 * math.sin(f * 0.1)
        return {"L": (D(-0.3, -1.0, 0.2), D(-a, 0, 1)), "R": (D(0.3, -1.0, 0.2), D(a, 0, 1))}
    bake(rig, "examine_object", t, step=2, extra=extra, dirs=dirs)


def brush_horse(rig):
    """Escovando o cavalo (o flanco à frente): a direita passa a escova em passadas longas na
    altura do ombro, a esquerda apoiada no pelo."""
    base = standing(rig)
    base.update({"lh": V(0.24, -0.50, 1.30), "lfist": 0.15, "rfist": 0.8, "lean": 6.0, "hp": 6.0})
    frames = 54
    t = Keys(base, [(0, {}), (frames, {})])

    def extra(s, f):
        p = f / frames
        k = math.sin(2 * math.pi * p)
        s["rh"] = V(-0.05 + 0.22 * k, -0.52 + 0.03 * abs(k), 1.20 - 0.10 * k)
        s["tyaw"] = 6.0 * k
        s["hy"] = 8.0 * k

    def dirs(s, f):
        return {"R": (D(0, -1.0, 0.0), D(0, 0, 1)), "L": (D(0, -0.6, 1.0), D(-1, 0, 0))}
    bake(rig, "brush_horse", t, cyclic=True, step=2, extra=extra, dirs=dirs)


def push_heavy(rig):
    """Empurrando algo pesado (estátua que gira, pedra, mecanismo): mãos espalmadas na altura do
    peito, corpo inclinado, passos curtos no lugar."""
    base = standing(rig)
    ga = rig.ground_ankle
    base.update({"lh": V(0.16, -0.56, 1.22), "rh": V(-0.16, -0.56, 1.22), "lfist": 0.05, "rfist": 0.05,
                 "lean": 24.0, "hp": -4.0, "pel": rig.rest_head["root"] + V(0, 0.12, -0.06)})
    frames = 48
    t = Keys(base, [(0, {}), (frames, {})])

    def extra(s, f):
        p = f / frames
        a = 2 * math.pi * p
        s["lf"] = V(0.12, 0.05 + 0.12 * math.sin(a), ga + 0.04 * max(0.0, math.cos(a)))
        s["rf"] = V(-0.12, 0.25 - 0.12 * math.sin(a), ga + 0.04 * max(0.0, -math.cos(a)))
        s["lean"] = 24.0 + 2.0 * math.sin(a * 2)

    def dirs(s, f):
        return {"L": (D(0, -0.2, 1.0), D(-1, 0, 0)), "R": (D(0, -0.2, 1.0), D(1, 0, 0))}
    bake(rig, "push_heavy", t, cyclic=True, step=2, extra=extra, dirs=dirs)


def sit_ground(rig):
    """Sentado no chão perto da fogueira (pernas cruzadas à frente, braços nos joelhos),
    respirando. Âncora = onde estava em pé."""
    base = standing(rig)
    ga = rig.ground_ankle
    base.update({"pel": V(0.0, 0.18, 0.16), "ppitch": -12.0, "lean": 14.0, "hp": 6.0,
                 "lf": V(0.12, -0.30, ga + 0.02), "rf": V(-0.16, -0.36, ga + 0.02), "lfp": 10.0, "rfp": 10.0,
                 "lpole": V(1.0, -0.6, 0.6), "rpole": V(-1.0, -0.6, 0.6),
                 "lh": V(0.24, -0.26, 0.40), "rh": V(-0.24, -0.28, 0.40), "lfist": 0.35, "rfist": 0.35})
    frames = 120
    t = Keys(base, [(0, {}), (frames, {})])

    def extra(s, f):
        s["lean"] = 14.0 + 1.5 * _breath(f, 60)
        s["hp"] = 6.0 + 4.0 * math.sin(2 * math.pi * f / frames)
    bake(rig, "sit_ground", t, cyclic=True, step=3, extra=extra)


# ================================================================ esfolar e assar

def _knife_dirs(thumb):
    """Faca na direita: dedos fechados em volta do cabo (apontam para a esquerda), a lâmina sai
    pelo lado do polegar (o jogo prende a faca no eixo do polegar)."""
    return (D(0.9, -0.3, -0.2), thumb)


def skin_cut(rig):
    """Ajoelhado ao lado do bicho: a esquerda espalmada firma o couro, a direita passa a faca em
    cortes longos ao longo da barriga (corte rápido, volta erguida)."""
    base = kneeling(rig)
    base.update({"lh": V(0.15, -0.72, 0.17), "lfist": 0.1, "rfist": 0.95, "lean": 46.0, "hp": 26.0})
    frames = 44
    t = Keys(base, [(0, {}), (frames, {})])

    def extra(s, f):
        p = f / frames
        if p < 0.45:
            k = smooth(p / 0.45)
            lift = 0.0
        else:
            k = 1.0 - smooth((p - 0.45) / 0.55)
            lift = math.sin(math.pi * (p - 0.45) / 0.55) * 0.09
        s["rh"] = V(-0.24 + 0.26 * k, -0.56 - 0.22 * k, 0.21 - 0.07 * k + lift)
        s["tyaw"] = -7.0 + 12.0 * k
        s["hy"] = -6.0 + 10.0 * k
        s["lh"] = V(0.15, -0.72 + 0.015 * math.sin(2 * math.pi * p), 0.17)

    def dirs(s, f):
        return {"R": _knife_dirs(D(0.1, -1.0, -1.1)), "L": (D(0.0, -1.0, -0.3), D(-0.6, 0.0, 1.0))}
    bake(rig, "skin_cut", t, cyclic=True, step=2, extra=extra, dirs=dirs)


def skin_pull(rig):
    """Arrancando o couro: agarra a borda solta com as duas mãos, puxa para trás com o peso do
    corpo (tronco sobe e recua), solta um pouco e pega mais adiante."""
    base = kneeling(rig)
    gl, gr = V(0.08, -0.76, 0.15), V(-0.08, -0.76, 0.15)
    pl, pr = V(0.10, -0.44, 0.42), V(-0.10, -0.44, 0.42)
    grip = {"lfist": 0.95, "rfist": 0.95}
    t = Keys(base, [
        (0, dict(grip, lh=gl, rh=gr, lean=48.0, hp=28.0)),
        (28, {"lh": pl, "rh": pr, "lean": 24.0, "hp": 10.0, "pel": V(0.0, 0.14, 0.50)}),
        (38, {"lh": pl + V(0.0, 0.03, 0.02), "rh": pr + V(0.0, 0.03, 0.02)}),
        (52, {"lh": gl + V(0.02, -0.04, 0.02), "rh": gr + V(-0.02, -0.04, 0.02), "lean": 48.0, "hp": 28.0,
              "pel": V(0.0, 0.08, 0.48), "lfist": 0.5, "rfist": 0.5}),
        (60, dict(grip, lh=gl, rh=gr)),
    ])

    def dirs(s, f):
        return {"L": (D(0.0, -0.5, -1.0), D(-1, 0, 0.2)), "R": (D(0.0, -0.5, -1.0), D(1, 0, 0.2))}
    bake(rig, "skin_pull", t, cyclic=True, step=2, dirs=dirs)


def carve_meat(rig):
    """Cortando a carne em pedaços: a esquerda segura a peça, a faca desce rápido e firme, sobe
    devagar (ritmo de açougueiro)."""
    base = kneeling(rig)
    base.update({"lh": V(0.13, -0.66, 0.15), "lfist": 0.55, "rfist": 0.95, "lean": 44.0, "hp": 26.0})
    frames = 34
    t = Keys(base, [(0, {}), (frames, {})])

    def extra(s, f):
        p = f / frames
        if p < 0.62:
            k = smooth(p / 0.62)          # sobe
        elif p < 0.78:
            k = 1.0 - smooth((p - 0.62) / 0.16)   # desce com força
        else:
            k = 0.0
        s["rh"] = V(-0.07, -0.66 + 0.06 * k, 0.15 + 0.30 * k)
        s["lean"] = 44.0 - 6.0 * k
        s["shr"] = 4.0 * k

    def dirs(s, f):
        return {"R": _knife_dirs(D(0.0, -0.4, -1.0)), "L": (D(0.1, -1.0, -0.8), D(-0.8, 0.0, 0.4))}
    bake(rig, "carve_meat", t, cyclic=True, step=2, extra=extra, dirs=dirs)


ROAST_R = V(-0.04, -0.30, 0.66)
ROAST_L = V(0.04, -0.52, 0.58)


def _roast_base(rig):
    base = kneeling(rig)
    base.update({"lean": 20.0, "hp": 22.0, "ppitch": 6.0, "pel": V(0.0, 0.10, 0.50), "lfist": 0.85, "rfist": 0.9})
    return base


def _stick_dirs(a=0.0):
    """Graveto entre as mãos (da direita, atrás, para a esquerda, à frente): os dedos fecham em
    volta dele; a torção 'a' gira o espeto."""
    up_l = D(-math.sin(a), 0.0, math.cos(a))
    up_r = D(math.sin(a), 0.0, math.cos(a))
    return {"L": (D(-1.0, -0.2, -0.3), up_l), "R": (D(-1.0, -0.2, -0.3), up_r)}


def skewer_meat(rig):
    """Espetar a carne: segura o graveto na esquerda, pega a peça crua no chão com a direita,
    enfia na ponta e empurra até o meio; termina segurando o espeto pronto para o fogo."""
    base = _roast_base(rig)
    stick_l = V(0.10, -0.40, 0.62)
    t = Keys(base, [
        (0, {"lh": None, "rh": None, "lean": 30.0}),
        (12, {"lh": stick_l, "lfist": 0.9}),
        (22, {"rh": V(-0.14, -0.64, 0.16), "rfist": 0.6, "lean": 40.0, "hp": 30.0}),
        (30, {"rfist": 0.85}),
        (42, {"rh": V(-0.10, -0.50, 0.64), "lean": 22.0, "hp": 20.0}),
        (58, {"rh": V(0.00, -0.46, 0.63)}),
        (66, {"rh": V(-0.02, -0.47, 0.63)}),
        (80, {"lh": ROAST_L, "rh": ROAST_R, "rfist": 0.9}),
    ])

    def extra(s, f):
        if 42 <= f <= 66:
            s["tyaw"] = 4.0 * math.sin((f - 42) * 0.5)

    def dirs(s, f):
        d = _stick_dirs()
        if f < 42:
            d["R"] = (D(0.1, -1.0, -0.8), D(0.8, 0.0, 0.4))
        return d
    bake(rig, "skewer_meat", t, step=2, extra=extra, dirs=dirs)


def roast_stick(rig):
    """Agachado na beira do fogo segurando o espeto com a carne sobre as chamas, girando devagar
    nos dedos; de vez em quando afasta um pouco do calor e olha a carne."""
    base = _roast_base(rig)
    base.update({"lh": ROAST_L, "rh": ROAST_R})
    frames = 120
    t = Keys(base, [(0, {}), (frames, {})])

    def extra(s, f):
        p = f / frames
        back = max(0.0, math.sin(2 * math.pi * p)) ** 4   # recua do calor uma vez por ciclo
        s["lh"] = ROAST_L + V(0.0, 0.08 * back, 0.05 * back)
        s["rh"] = ROAST_R + V(0.0, 0.05 * back, 0.02 * back)
        s["lean"] = 20.0 - 4.0 * back + 1.2 * _breath(f, 60)
        s["hp"] = 22.0 - 6.0 * back

    def dirs(s, f):
        return _stick_dirs(0.9 * math.sin(2 * math.pi * f / 40.0))
    bake(rig, "roast_stick", t, cyclic=True, step=2, extra=extra, dirs=dirs)


def spit_turn(rig):
    """Ajoelhado no tripé do acampamento girando a manivela do espeto (círculos com a direita,
    esquerda no joelho)."""
    base = kneeling(rig)
    base.update({"lean": 22.0, "hp": 18.0, "pel": V(0.0, 0.10, 0.50), "lh": V(0.20, -0.30, 0.32),
                 "lfist": 0.3, "rfist": 0.9})
    frames = 48
    t = Keys(base, [(0, {}), (frames, {})])

    def extra(s, f):
        a = 2 * math.pi * f / frames
        s["rh"] = V(-0.10, -0.56 + 0.07 * math.cos(a), 0.52 + 0.07 * math.sin(a))
        s["tyaw"] = 3.0 * math.sin(a)

    def dirs(s, f):
        return {"R": (D(0.9, -0.3, 0.0), D(0, -0.3, 1.0))}
    bake(rig, "spit_turn", t, cyclic=True, step=2, extra=extra, dirs=dirs)


# ================================================================ pesca

def _rod_dirs(up=0.65, back=0.0):
    """Vara na direita: dedos fecham em volta do cabo, a vara sai pelo polegar (para a frente e
    para cima; back > 0 joga a ponta para trás, por cima do ombro)."""
    return {"R": (D(1.0, 0.0, -0.15), D(0.0, -1.0 + back * 1.8, up + back * 0.6)),
            "L": (D(1.0, 0.1, -0.2), D(0.0, -1.0, up))}


def fish_idle(rig):
    """Esperando o peixe: em pé, vara para a frente e para cima, a direita no cabo junto do quadril,
    a esquerda mais à frente na vara; balanço leve e respiração."""
    base = standing(rig)
    base.update({"rh": V(-0.12, -0.30, 1.1), "lh": V(-0.03, -0.46, 1.2), "rfist": 0.95, "lfist": 0.85,
                 "lean": 3.0, "hp": 8.0, "tyaw": -8.0})
    frames = 120
    t = Keys(base, [(0, {}), (frames, {})])

    def extra(s, f):
        b = _breath(f, 60)
        s["rh"] = V(-0.12, -0.30, 1.1 + 0.008 * b)
        s["lh"] = V(-0.03, -0.46 + 0.01 * math.sin(2 * math.pi * f / frames), 1.2 + 0.01 * b)
        s["hy"] = 4.0 * math.sin(2 * math.pi * f / frames)

    def dirs(s, f):
        return _rod_dirs(0.62 + 0.04 * math.sin(2 * math.pi * f / frames))
    bake(rig, "fish_idle", t, cyclic=True, step=2, extra=extra, dirs=dirs)


def fish_reel(rig):
    """Puxando o peixe: corpo um pouco para trás, vara erguida, a direita girando a manivela do
    molinete e a esquerda firme lá na frente."""
    base = standing(rig)
    base.update({"lh": V(-0.02, -0.5, 1.34), "rfist": 0.95, "lfist": 0.95, "lean": -6.0, "hp": 4.0,
                 "tyaw": -6.0, "pel": rig.rest_head["root"] + V(0, 0.04, -0.03)})
    frames = 24
    t = Keys(base, [(0, {}), (frames, {})])

    def extra(s, f):
        a = 2 * math.pi * f / frames
        s["rh"] = V(-0.13, -0.33 + 0.05 * math.cos(a), 1.16 + 0.05 * math.sin(a))
        s["lh"] = V(-0.02, -0.5, 1.34 + 0.015 * math.sin(a * 2))

    def dirs(s, f):
        return _rod_dirs(1.15)
    bake(rig, "fish_reel", t, cyclic=True, step=2, extra=extra, dirs=dirs)


def fish_cast(rig):
    """Lançar: leva a vara para trás por cima do ombro direito, espera um instante e chicoteia
    para a frente (o anzol voa); depois volta à posição de espera."""
    base = standing(rig)
    idle = {"rh": V(-0.12, -0.30, 1.1), "lh": V(-0.03, -0.46, 1.2), "lean": 3.0, "hp": 8.0, "tyaw": -8.0}
    t = Keys(base, [
        (0, dict(idle, rfist=0.95, lfist=0.85)),
        (14, {"rh": V(-0.2, -0.06, 1.52), "lh": V(-0.06, -0.2, 1.4), "lean": -6.0, "tyaw": -24.0, "hp": -4.0}),
        (20, {"rh": V(-0.21, -0.03, 1.55)}),
        (27, {"rh": V(-0.1, -0.46, 1.36), "lh": V(0.0, -0.56, 1.3), "lean": 12.0, "tyaw": 10.0, "hp": 10.0}),
        (34, {"rh": V(-0.11, -0.4, 1.24), "lh": V(-0.02, -0.52, 1.24)}),
        (54, dict(idle)),
    ])

    def dirs(s, f):
        if f < 22:
            k = min(f / 14.0, 1.0)
            return _rod_dirs(0.65, back=k)
        if f < 30:
            k = 1.0 - (f - 22) / 8.0
            return _rod_dirs(0.3 + 0.35 * (1 - k), back=max(0.0, k))
        return _rod_dirs(0.65)
    bake(rig, "fish_cast", t, step=1, dirs=dirs)


def fish_catch(rig):
    """Pescou: a esquerda ergue o peixe na frente do rosto para olhar, a direita segura a vara."""
    base = standing(rig)
    base.update({"rh": V(-0.12, -0.30, 1.1), "rfist": 0.95, "lfist": 0.8, "tyaw": -8.0})
    t = Keys(base, [
        (0, {"lh": V(-0.03, -0.46, 1.2), "hp": 8.0}),
        (16, {"lh": V(0.06, -0.38, 1.46), "hp": -6.0, "hy": 10.0}),
        (40, {"lh": V(0.07, -0.36, 1.48), "hy": -6.0}),
        (60, {"lh": V(0.12, -0.2, 1.05), "hp": 6.0, "hy": 0.0}),
    ])

    def dirs(s, f):
        d = _rod_dirs(0.6)
        d["L"] = (D(-0.2, -0.3, -1.0), D(-1.0, 0.0, 0.0))
        return d
    bake(rig, "fish_catch", t, step=1, dirs=dirs)


# ================================================================ cooler (caixa térmica pesada)
# Cooler no chão à frente: centro a 0,62 m da âncora; alças nas pontas (x = ±0,40), a 0,32 m do
# chão. Carregando: alças em (±0,40, -0,34, 0,86) — braços quase esticados, peso puxando os ombros
# para baixo e o corpo para trás. Na caçamba: tampa aberta na frente, alças a 1,18 m.
# O jogo prende o cooler entre as mãos nos instantes de COOLER_EVENTS (scripts/player).
COOLER_GROUND = (0.40, -0.62, 0.34)
COOLER_CARRY = (0.40, -0.34, 0.86)
COOLER_BED = (0.40, -0.58, 1.20)
COOLER_EVENTS = {"cooler_lift": {"grab": 16 / FPS}, "cooler_put": {"release": 22 / FPS},
                 "cooler_load": {"release": 18 / FPS}, "cooler_unload": {"grab": 14 / FPS}}


def _handle_dirs(s, f):
    # dedos fecham em volta da alça (para dentro), polegar para a frente
    return {"L": (D(-1.0, -0.1, -0.35), D(0.0, -1.0, 0.1)), "R": (D(1.0, -0.1, -0.35), D(0.0, -1.0, 0.1))}


def _squat(rig, depth=1.0):
    """Agachado de costas retas (pernas abertas, joelhos para fora) para pegar peso do chão."""
    ga = rig.ground_ankle
    st = rig.rest_head["root"]
    return {"pel": st + V(0.0, 0.16 * depth, -0.40 * depth), "ppitch": 18.0 * depth, "lean": 34.0 * depth,
            "hp": -10.0 * depth, "lf": V(0.19, -0.06, ga), "rf": V(-0.19, -0.02, ga)}


def _carry_state(rig):
    st = rig.rest_head["root"]
    x, y, z = COOLER_CARRY
    return {"lh": V(x, y, z), "rh": V(-x, y, z), "lfist": 0.92, "rfist": 0.92, "lean": -7.0, "hp": 2.0,
            "shl": -5.0, "shr": -5.0, "pel": st + V(0.0, -0.03, -0.035), "ppitch": -3.0,
            "lf": V(0.14, -0.04, rig.ground_ankle), "rf": V(-0.14, 0.05, rig.ground_ankle)}


def cooler_lift(rig):
    base = standing(rig)
    gx, gy, gz = COOLER_GROUND
    sq = _squat(rig)
    t = Keys(base, [
        (0, {}),
        (12, dict(sq, lh=V(gx, gy + 0.06, gz + 0.12), rh=V(-gx, gy + 0.06, gz + 0.12), lfist=0.3, rfist=0.3)),
        (16, {"lh": V(gx, gy, gz), "rh": V(-gx, gy, gz), "lfist": 0.95, "rfist": 0.95}),
        (20, dict(_squat(rig, 1.05), lh=V(gx, gy, gz), rh=V(-gx, gy, gz))),       # firma o peso
        (34, dict(_squat(rig, 0.45), lh=V(gx, -0.46, 0.62), rh=V(-gx, -0.46, 0.62), lean=8.0)),
        (44, _carry_state(rig)),
    ])
    bake(rig, "cooler_lift", t, step=1, dirs=_handle_dirs)


def carry_cooler(rig):
    """Andando/parado com o cooler: camada do tronco (as pernas seguem a locomoção)."""
    base = standing(rig)
    base.update(_carry_state(rig))
    frames = 60
    t = Keys(base, [(0, {}), (frames, {})])
    x, y, z = COOLER_CARRY

    def extra(s, f):
        b = _breath(f, 30)
        s["lh"] = V(x, y, z + 0.012 * b)
        s["rh"] = V(-x, y, z + 0.012 * b)
        s["troll"] = 1.5 * math.sin(2 * math.pi * f / frames)
    bake(rig, "carry_cooler", t, cyclic=True, step=2, extra=extra, dirs=_handle_dirs)


def cooler_put(rig):
    base = standing(rig)
    base.update(_carry_state(rig))
    gx, gy, gz = COOLER_GROUND
    t = Keys(base, [
        (0, {}),
        (10, dict(_squat(rig, 0.5), lh=V(gx, -0.48, 0.6), rh=V(-gx, -0.48, 0.6))),
        (20, dict(_squat(rig), lh=V(gx, gy, gz + 0.01), rh=V(-gx, gy, gz + 0.01))),
        (24, {"lh": V(gx, gy, gz), "rh": V(-gx, gy, gz), "lfist": 0.3, "rfist": 0.3}),
        (30, {"lh": V(gx, gy + 0.08, gz + 0.14), "rh": V(-gx, gy + 0.08, gz + 0.14)}),
        (46, dict(standing(rig), lh=None, rh=None, lfist=0.22, rfist=0.22)),
    ])
    bake(rig, "cooler_put", t, step=1, dirs=_handle_dirs)


def cooler_load(rig):
    """Pôr na caçamba: ergue até a altura da tampa aberta, apoia e empurra para dentro."""
    base = standing(rig)
    base.update(_carry_state(rig))
    bx, by, bz = COOLER_BED
    t = Keys(base, [
        (0, {}),
        (12, {"lh": V(bx, by + 0.08, bz), "rh": V(-bx, by + 0.08, bz), "lean": 4.0, "shl": 4.0, "shr": 4.0}),
        (18, {"lh": V(bx, by, bz - 0.02), "rh": V(-bx, by, bz - 0.02), "lean": 10.0}),
        (24, {"lh": V(0.22, -0.70, bz - 0.02), "rh": V(-0.22, -0.70, bz - 0.02), "lfist": 0.05, "rfist": 0.05,
              "lean": 18.0, "pel": rig.rest_head["root"] + V(0, -0.06, -0.04)}),   # empurra com as palmas
        (40, dict(standing(rig), lh=None, rh=None, lfist=0.22, rfist=0.22)),
    ])

    def dirs(s, f):
        if f < 20:
            return _handle_dirs(s, f)
        return {"L": (D(0, -0.2, 1.0), D(-1, 0, 0)), "R": (D(0, -0.2, 1.0), D(1, 0, 0))}
    bake(rig, "cooler_load", t, step=1, dirs=dirs)


def cooler_unload(rig):
    """Tirar da caçamba: estica os braços até as alças, puxa para fora e desce ao colo."""
    base = standing(rig)
    bx, by, bz = COOLER_BED
    t = Keys(base, [
        (0, {}),
        (10, {"lh": V(bx, by - 0.04, bz + 0.04), "rh": V(-bx, by - 0.04, bz + 0.04), "lean": 16.0,
              "lfist": 0.3, "rfist": 0.3}),
        (14, {"lh": V(bx, by, bz), "rh": V(-bx, by, bz), "lfist": 0.95, "rfist": 0.95}),
        (22, {"lh": V(bx, by + 0.16, bz - 0.04), "rh": V(-bx, by + 0.16, bz - 0.04), "lean": -2.0}),
        (34, _carry_state(rig)),
    ])
    bake(rig, "cooler_unload", t, step=1, dirs=_handle_dirs)


# ================================================================ pesca (mais)

def fish_hookset(rig):
    """Fisgada: puxão seco da vara para cima e para trás, o corpo vai junto."""
    base = standing(rig)
    idle = {"rh": V(-0.12, -0.30, 1.1), "lh": V(-0.03, -0.46, 1.2), "rfist": 0.95, "lfist": 0.9,
            "lean": 3.0, "hp": 8.0, "tyaw": -8.0}
    t = Keys(base, [
        (0, dict(idle)),
        (3, {"rh": V(-0.12, -0.34, 1.05), "lh": V(-0.03, -0.52, 1.12), "lean": 8.0}),     # desce a ponta
        (8, {"rh": V(-0.14, -0.18, 1.32), "lh": V(-0.05, -0.30, 1.62), "lean": -14.0, "hp": -6.0,
             "pel": rig.rest_head["root"] + V(0, 0.06, -0.04)}),
        (22, {"rh": V(-0.13, -0.30, 1.18), "lh": V(-0.02, -0.46, 1.42), "lean": -6.0, "hp": 4.0}),
    ])

    def dirs(s, f):
        return _rod_dirs(0.65 + 0.7 * smooth(min(f, 8) / 8.0) - 0.3 * smooth(max(f - 8, 0) / 14.0))
    bake(rig, "fish_hookset", t, step=1, dirs=dirs)


def fish_fight(rig):
    """Briga: bombeia a vara — inclina para trás erguendo a ponta (traz o peixe) e desce
    inclinando para a frente enquanto recolhe a linha na manivela."""
    base = standing(rig)
    ga = rig.ground_ankle
    base.update({"rfist": 0.95, "lfist": 0.95, "tyaw": -6.0,
                 "lf": V(0.16, -0.16, ga), "rf": V(-0.14, 0.18, ga)})
    frames = 72
    t = Keys(base, [(0, {}), (frames, {})])

    def extra(s, f):
        a = 2 * math.pi * f / frames
        k = 0.5 - 0.5 * math.cos(a)            # 0 = vara baixa, 1 = vara erguida
        s["lean"] = 6.0 - 20.0 * k
        s["hp"] = 6.0 - 8.0 * k
        s["pel"] = rig.rest_head["root"] + V(0, 0.02 + 0.06 * k, -0.03 - 0.02 * k)
        s["lh"] = V(-0.02, -0.50 + 0.12 * k, 1.26 + 0.36 * k)
        # direita: gira a manivela na descida, segura firme na subida
        crank = math.sin(a * 4) * (1.0 - k)
        s["rh"] = V(-0.13, -0.32 + 0.04 * crank, 1.14 + 0.08 * k + 0.04 * math.cos(a * 4) * (1.0 - k))

    def dirs(s, f):
        k = 0.5 - 0.5 * math.cos(2 * math.pi * f / frames)
        return _rod_dirs(0.75 + 0.8 * k)
    bake(rig, "fish_fight", t, cyclic=True, step=2, extra=extra, dirs=dirs)


def fish_hold(rig):
    """Segurando o peixe para olhar/foto: a esquerda por baixo da barriga, a direita no rabo."""
    base = standing(rig)
    base.update({"lh": V(0.16, -0.40, 1.16), "rh": V(-0.20, -0.36, 1.12), "lfist": 0.55, "rfist": 0.85,
                 "lean": 4.0, "hp": 16.0, "tyaw": 0.0})
    frames = 90
    t = Keys(base, [(0, {}), (frames, {})])

    def extra(s, f):
        b = _breath(f, 45)
        sw = math.sin(2 * math.pi * f / frames)
        s["lh"] = V(0.16, -0.40, 1.16 + 0.01 * b + 0.01 * sw)
        s["rh"] = V(-0.20, -0.36, 1.12 + 0.01 * b - 0.01 * sw)
        s["hy"] = 6.0 * sw

    def dirs(s, f):
        return {"L": (D(-0.3, -0.4, 0.8), D(-1.0, 0.0, 0.0)), "R": (D(0.3, -0.6, -0.5), D(0.0, -1.0, 0.2))}
    bake(rig, "fish_hold", t, cyclic=True, step=2, extra=extra, dirs=dirs)


def fish_release(rig):
    """Soltar: agacha na beira, desce o peixe até a água, segura um instante e abre as mãos."""
    base = standing(rig)
    base.update({"lh": V(0.16, -0.40, 1.16), "rh": V(-0.20, -0.36, 1.12), "lfist": 0.55, "rfist": 0.85})
    sq = _squat(rig, 1.1)
    t = Keys(base, [
        (0, {}),
        (18, dict(sq, lh=V(0.14, -0.72, 0.18), rh=V(-0.18, -0.70, 0.16), lean=44.0)),
        (40, {"lh": V(0.14, -0.74, 0.12), "rh": V(-0.18, -0.72, 0.10)}),
        (46, {"lfist": 0.05, "rfist": 0.05, "lh": V(0.16, -0.70, 0.20), "rh": V(-0.20, -0.68, 0.20)}),
        (68, dict(standing(rig), lh=None, rh=None, lfist=0.22, rfist=0.22)),
    ])

    def dirs(s, f):
        return {"L": (D(-0.3, -0.5, -0.8), D(-1.0, 0.0, 0.0)), "R": (D(0.3, -0.6, -0.5), D(0.0, -1.0, 0.2))}
    bake(rig, "fish_release", t, step=1, dirs=dirs)


# ================================================================ mapa em primeira pessoa

def map_open(rig):
    """Tira o mapa dobrado da cintura e abre com as duas mãos na frente do rosto."""
    base = standing(rig)
    t = Keys(base, [
        (0, {"lh": None, "rh": None}),
        (10, {"rh": V(-0.22, -0.02, 0.98), "rfist": 0.8}),
        (22, {"rh": V(-0.06, -0.36, 1.3), "lh": V(0.06, -0.36, 1.3), "lfist": 0.75, "hp": 14.0}),
        (36, {"rh": V(-0.2, -0.38, 1.32), "lh": V(0.2, -0.38, 1.32), "hp": 18.0}),
    ])

    def dirs(s, f):
        return {"R": (D(0.0, -0.3, 1.0), D(0.3, -1.0, 0.0)), "L": (D(0.0, -0.3, 1.0), D(-0.3, -1.0, 0.0))}
    bake(rig, "map_open", t, step=1, dirs=dirs)


def map_read(rig):
    """Lendo o mapa aberto: as duas mãos seguram as bordas na frente do peito, a cabeça olha
    para baixo; respiração e um leve balanço."""
    base = standing(rig)
    base.update({"rh": V(-0.2, -0.38, 1.32), "lh": V(0.2, -0.38, 1.32), "rfist": 0.75, "lfist": 0.75, "hp": 18.0})
    frames = 140
    t = Keys(base, [(0, {}), (frames, {})])

    def extra(s, f):
        b = _breath(f, 70)
        sway = math.sin(2 * math.pi * f / frames)
        s["rh"] = V(-0.2, -0.38 + 0.01 * sway, 1.32 + 0.01 * b)
        s["lh"] = V(0.2, -0.38 - 0.01 * sway, 1.32 + 0.01 * b + 0.006 * sway)
        s["hy"] = 3.0 * sway

    def dirs(s, f):
        return {"R": (D(0.0, -0.3, 1.0), D(0.3, -1.0, 0.0)), "L": (D(0.0, -0.3, 1.0), D(-0.3, -1.0, 0.0))}
    bake(rig, "map_read", t, cyclic=True, step=2, extra=extra, dirs=dirs)


def create_all(rig):
    for fn in (sit_down, stand_up, sit_idle, sit_rest, sit_talk, sit_cards, sit_sleep, sit_drink, sit_eat,
               sit_wipe_mouth, lie_down, get_up, lie_idle, waiter_order, place_on_table, wipe_table, sweep,
               stir_pot, pour_drink, warm_hands, rub_hands, wipe_face, shake_off, catch_breath, idle_cold,
               idle_rain, idle_hot, wave,
               talk_gesture, cheer, laugh, startle, sad_idle, play_lute, hang_laundry, hold_tray, carry_crate,
               shield_head, kneel_work, kneel_inspect, hammer_stake, pull_lever, examine_object, brush_horse,
               push_heavy, sit_ground, skin_cut, skin_pull, carve_meat, skewer_meat, roast_stick, spit_turn,
               fish_idle, fish_reel, fish_cast, fish_catch, map_open, map_read,
               cooler_lift, carry_cooler, cooler_put, cooler_load, cooler_unload,
               fish_hookset, fish_fight, fish_hold, fish_release):
        fn(rig)

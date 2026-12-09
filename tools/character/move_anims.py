"""Animações de MOVIMENTO no mundo (v0.7): escadas, esbarrar em parede/obstáculo e os cuidados
com o cavalo, além de empurrar porta.

Mesmo referencial das outras (frente = -Y, cima = +Z, esquerda = +X, origem = pés).

Escadas (ciclos, no lugar; o jogo move a cápsula e o FootPlanter acerta cada pé no degrau):
  stairs_up           subir no passo normal (um degrau por passo)
  stairs_down         descer no passo normal (ponta do pé primeiro, tronco mais reto)
  stairs_up_slow      subir devagar (passos curtos, mão perto do corrimão)
  stairs_down_slow    descer com cuidado (olhando os degraus, joelhos dobrados, braços abertos)
  stairs_idle         parado no meio da escada (um pé no degrau de cima)
Degrau padrão: espelho RISE (altura) e piso RUN (profundidade) — iguais aos das escadas do jogo.

Obstáculos (uma vez só):
  wall_touch          andando contra a parede: as mãos encostam nela e ele para
  wall_bump           correndo: braços na frente para se proteger, o corpo recua
  wall_bump_hard      em disparada: impacto forte, cabeça se vira, passo para trás

Cavalo e casa:
  pet_horse           afaga o pescoço do cavalo (que fica à frente e à direita)
  feed_horse          oferece comida na palma da mão aberta
  push_door           empurra a porta com a mão
"""
import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from survivor_anims import (FPS, Gait, arm_cycle, arm_pendulum, finish, foot_track, impact_pulse,  # noqa: E402
                            new_action, smooth)
from life_anims import D, Keys, V, bake, standing  # noqa: E402

RISE = 0.18
RUN = 0.28


# ---------------------------------------------------------------- escadas

def stairs_loco(rig, name, g, slope, careful=0.0):
    """Como survivor_anims.locomotion, mas o chão sob os pés é uma rampa de degraus: no apoio o
    pé fica na altura do degrau dele (sobe/desce junto com a distância do quadril); no balanço ele
    passa POR CIMA da quina (sobe antes de avançar ao subir; avança antes de baixar ao descer).
    careful (0..1): olha para os degraus, braços um pouco abertos, joelhos mais dobrados."""
    frames = round(g.cycle * FPS)
    act = new_action(rig, name, frames)
    up = slope > 0.0
    for f in range(0, frames + 1):
        p = f / frames
        rig.begin()
        imp = impact_pulse(p)
        bob = g.bob * math.cos(4 * math.pi * (p - g.duty * 0.5))
        z = -g.drop + bob - g.impact * 0.03 * imp
        s = math.sin(2 * math.pi * p)
        rig.pelvis(Vector((-g.sway * math.cos(2 * math.pi * p), 0, z)),
                   yaw=-g.pelvis_yaw * s, roll=g.pelvis_roll * math.sin(2 * math.pi * p + 0.6))
        rig.torso(lean=g.lean + g.impact * 3 * imp, yaw=g.pelvis_yaw * 1.2 * s, roll=-g.pelvis_roll * 0.4 * s)
        rig.head(pitch=(14.0 if up else 22.0) * (0.4 + careful) + 2.0, yaw=-g.pelvis_yaw * 0.2 * s)
        targets = {}
        for side, off, x in (("R", 0.0, -g.width), ("L", 0.5, g.width)):
            ph = (p + off) % 1.0
            fwd, lift, pitch = foot_track(g, ph)
            # altura do degrau onde esse ponto do pé está (rampa média dos degraus)
            h = slope * fwd
            if ph >= g.duty:
                t = (ph - g.duty) / (1 - g.duty)
                # balanço: na subida o pé sobe cedo (passa a quina); na descida fica alto e só desce
                # no fim (a perna da frente "procura" o degrau de baixo com a ponta)
                if up:
                    h = slope * (-g.reach_b + (g.reach_f + g.reach_b) * smooth(min(1.0, t * 1.6)))
                    lift += 0.05 * math.sin(math.pi * min(1.0, t * 1.3))
                    pitch -= 8.0 * math.sin(math.pi * t)
                else:
                    h = slope * (-g.reach_b + (g.reach_f + g.reach_b) * smooth(max(0.0, (t - 0.35) / 0.65)))
                    pitch = -14.0 * smooth(t) - careful * 6.0     # ponta do pé primeiro
            elif not up:
                # descendo, o pé de apoio pousa pela ponta e baixa o calcanhar
                t = ph / g.duty
                pitch = -10.0 * (1.0 - smooth(min(t / 0.25, 1.0)))
            targets[side] = [Vector((x, 0.0, rig.ground_ankle + lift + h)) + Vector((0.0, -1.0, 0.0)) * fwd, pitch]
        for side in ("R", "L"):
            rig.foot(side, targets[side][0], targets[side][1], yaw=-g.pelvis_yaw * 0.3 * s)
        if careful > 0.0:
            # braços abertos e à frente (equilíbrio), balanço curto; a direita perto do corrimão
            sw = math.sin(2 * math.pi * p)
            arm_pendulum(rig, "L", 16 + 6 * sw, 34, out=0.16 + 0.05 * careful, fist=0.2)
            arm_pendulum(rig, "R", 22 - 6 * sw, 40, out=0.2 + 0.06 * careful, fist=0.25)
        else:
            for side, sign in (("L", 1.0), ("R", -1.0)):
                arm_cycle(rig, side, g, p, sign, imp)
        rig.shoulders(raise_l=1.0 * imp * g.impact, raise_r=1.0 * imp * g.impact, fwd_l=2 * s, fwd_r=-2 * s)
        rig.key(f)
    finish(rig, act)


def stairs_idle(rig):
    """Parado no meio da escada: pé esquerdo no degrau de cima, direito no de baixo; peso no de
    baixo, respiração, olha para cima."""
    base = standing(rig)
    ga = rig.ground_ankle
    st = rig.rest_head["root"]
    base.update({"lf": V(0.11, -RUN * 0.5, ga + RISE * 0.5), "rf": V(-0.11, RUN * 0.5, ga - RISE * 0.5),
                 "lfp": 0.0, "rfp": 0.0, "pel": st + V(0.02, 0.03, -0.06), "proll": 2.0, "lean": 5.0, "hp": -2.0})
    frames = 90
    t = Keys(base, [(0, {}), (frames, {})])

    def extra(s, f):
        b = math.sin(2 * math.pi * f / frames)
        s["lean"] = 5.0 + 1.0 * b
        s["pel"] = st + V(0.02, 0.03, -0.06 + 0.006 * b)
    bake(rig, "stairs_idle", t, cyclic=True, step=6, extra=extra)


# ---------------------------------------------------------------- paredes e obstáculos

def wall_touch(rig):
    """Andando de encontro à parede: o corpo freia, as duas mãos espalmam na parede na altura do
    peito, um instante de apoio e volta a ficar de pé (sem ficar andando no lugar)."""
    base = standing(rig)
    st = rig.rest_head["root"]
    ga = rig.ground_ankle
    t = Keys(base, [
        (0, {}),
        (5, {"lean": 6.0, "lh": V(0.2, -0.34, 1.18), "rh": V(-0.2, -0.34, 1.2), "lfist": 0.05, "rfist": 0.05,
             "pel": st + V(0, -0.02, -0.035)}),
        (9, {"lean": 9.0, "lh": V(0.21, -0.44, 1.25), "rh": V(-0.21, -0.44, 1.27), "hp": -4.0,
             "rf": V(-0.12, -0.08, ga), "pel": st + V(0, -0.05, -0.045)}),
        (18, {"lean": 7.0, "hp": 2.0}),
        (26, {"lean": 4.0, "lh": V(0.22, -0.3, 1.1), "rh": V(-0.22, -0.3, 1.1), "rf": V(-0.12, 0.05, ga),
              "pel": st + V(0, -0.01, -0.025)}),
        (34, dict(base)),
    ])

    def dirs(s, f):
        # palmas viradas para a frente (dedos para cima)
        return {"L": (D(0, -0.25, 1.0), D(-1, 0, 0)), "R": (D(0, -0.25, 1.0), D(1, 0, 0))}
    bake(rig, "wall_touch", t, step=1, dirs=lambda s, f: dirs(s, f) if s["lh"] is not None else None)


def wall_bump(rig):
    """Correndo de encontro à parede/árvore: braços sobem na frente do rosto e do peito, o tronco
    é jogado para trás pelo impacto, um passo curto para trás, e recompõe."""
    base = standing(rig)
    st = rig.rest_head["root"]
    ga = rig.ground_ankle
    t = Keys(base, [
        (0, {"lean": 10.0, "lh": V(0.2, -0.22, 1.05), "rh": V(-0.2, -0.22, 1.05)}),
        (4, {"lean": 12.0, "lh": V(0.16, -0.42, 1.42), "rh": V(-0.16, -0.44, 1.36), "lfist": 0.1, "rfist": 0.1,
             "hp": 6.0, "hy": -12.0, "pel": st + V(0, -0.04, -0.05)}),
        (8, {"lean": -6.0, "lh": V(0.17, -0.34, 1.46), "rh": V(-0.16, -0.36, 1.4), "hp": -8.0, "hy": -20.0,
             "pel": st + V(0.0, 0.08, -0.08), "rf": V(-0.13, 0.26, ga), "rfp": -10.0, "jaw": 8.0}),
        (14, {"lean": -2.0, "pel": st + V(0.0, 0.1, -0.07), "lf": V(0.12, 0.12, ga), "hp": 0.0, "hy": -8.0, "jaw": 0.0}),
        (22, {"lean": 4.0, "lh": V(0.2, -0.24, 1.1), "rh": V(-0.2, -0.24, 1.1), "pel": st + V(0, 0.05, -0.04),
              "hy": 0.0, "rf": V(-0.12, 0.12, ga), "lf": V(0.12, 0.02, ga)}),
        (32, dict(base)),
    ])
    bake(rig, "wall_bump", t, step=1)


def wall_bump_hard(rig):
    """Em disparada: o impacto é forte — braços dobrados na frente, cabeça vira de lado, o corpo
    quica para trás, dois passos curtos de recuo e uma sacudida de cabeça antes de seguir."""
    base = standing(rig)
    st = rig.rest_head["root"]
    ga = rig.ground_ankle
    t = Keys(base, [
        (0, {"lean": 14.0, "lh": V(0.18, -0.26, 1.08), "rh": V(-0.18, -0.26, 1.08)}),
        (3, {"lean": 16.0, "lh": V(0.12, -0.38, 1.4), "rh": V(-0.12, -0.4, 1.34), "lfist": 0.3, "rfist": 0.3,
             "hp": 10.0, "hy": -25.0, "pel": st + V(0, -0.05, -0.07)}),
        (7, {"lean": -12.0, "hp": -14.0, "hy": -30.0, "hr": 10.0, "pel": st + V(0.02, 0.16, -0.1),
             "rf": V(-0.14, 0.36, ga), "jaw": 12.0, "lh": V(0.22, -0.2, 1.4), "rh": V(-0.2, -0.24, 1.3)}),
        (13, {"lean": -6.0, "pel": st + V(0.0, 0.22, -0.09), "lf": V(0.13, 0.3, ga), "hp": -4.0, "hy": -10.0,
              "jaw": 0.0}),
        (20, {"lean": 8.0, "pel": st + V(0.0, 0.2, -0.1), "rf": V(-0.12, 0.34, ga), "hp": 14.0, "hy": 6.0,
              "lh": V(0.22, -0.18, 1.05), "rh": V(-0.12, -0.3, 1.48), "rfist": 0.2}),   # mão na testa
        (28, {"hy": -8.0, "hr": -4.0}),
        (34, {"hy": 6.0, "hr": 3.0, "rh": V(-0.2, -0.22, 1.08)}),
        (44, dict(base)),
    ])
    bake(rig, "wall_bump_hard", t, step=1)


# ---------------------------------------------------------------- cavalo

def pet_horse(rig):
    """Afagando o pescoço do cavalo: ele fica ao lado do pescoço (à frente e à direita); a mão
    direita desliza pelo pescoço duas vezes, a esquerda pousa na crina, cabeça inclinada."""
    base = standing(rig)
    base.update({"lean": 5.0, "hp": 2.0, "hy": -10.0, "tyaw": -8.0})
    frames = 72
    t = Keys(base, [(0, {}), (10, {"rh": V(-0.16, -0.5, 1.46), "rfist": 0.05, "lh": V(0.02, -0.46, 1.52), "lfist": 0.1}),
                    (frames - 10, {}), (frames, {"rh": None, "lh": None})])

    def extra(s, f):
        if 10 <= f <= frames - 10:
            k = (f - 10) / (frames - 20)
            stroke = (math.sin(2 * math.pi * k * 2.0 - math.pi * 0.5) + 1.0) * 0.5
            s["rh"] = V(-0.16 - 0.16 * stroke, -0.5 + 0.04 * stroke, 1.46 - 0.2 * stroke)
            s["hr"] = 6.0 * math.sin(math.pi * k)

    def dirs(s, f):
        d = {}
        if s["rh"] is not None:
            d["R"] = (D(-0.3, -0.7, 0.2), D(0.2, 0.0, 1.0))
        if s["lh"] is not None:
            d["L"] = (D(0.0, -0.6, 0.6), D(-0.6, 0.0, 0.6))
        return d
    bake(rig, "pet_horse", t, step=2, extra=extra, dirs=dirs)


def feed_horse(rig):
    """Dando comida: tira da cintura, estende a mão direita aberta (palma para cima) na altura da
    boca do cavalo, segura enquanto ele come, e recolhe; a esquerda faz carinho no focinho."""
    base = standing(rig)
    t = Keys(base, [
        (0, {}),
        (10, {"rh": V(-0.24, -0.06, 0.98), "rfist": 0.7}),
        (24, {"rh": V(-0.1, -0.56, 1.16), "rfist": 0.0, "lean": 8.0, "hp": 10.0}),
        (40, {"lh": V(0.06, -0.52, 1.36), "lfist": 0.05}),
        (62, {"rh": V(-0.1, -0.54, 1.14), "lh": V(0.04, -0.54, 1.32)}),
        (72, {"rh": V(-0.22, -0.3, 1.0), "lh": None, "lean": 3.0, "hp": 2.0}),
        (82, {"rh": None, "rfist": 0.22}),
    ])

    def dirs(s, f):
        d = {}
        if s["rh"] is not None and 18 <= f <= 66:
            d["R"] = (D(0.0, -1.0, 0.05), D(0.0, 0.0, 1.0))   # palma para cima
        return d
    bake(rig, "feed_horse", t, step=2, dirs=dirs)


def push_door(rig):
    """Empurrando a porta: a mão direita espalma na porta na altura do peito e empurra, com um
    meio passo; a cabeça acompanha."""
    base = standing(rig)
    st = rig.rest_head["root"]
    ga = rig.ground_ankle
    t = Keys(base, [
        (0, {}),
        (6, {"rh": V(-0.12, -0.42, 1.22), "rfist": 0.05, "lean": 5.0}),
        (12, {"rh": V(-0.1, -0.62, 1.2), "lean": 9.0, "pel": st + V(0, -0.08, -0.03), "lf": V(0.12, -0.2, ga)}),
        (18, {"rh": V(-0.16, -0.5, 1.16)}),
        (26, dict(base)),
    ])

    def dirs(s, f):
        return {"R": (D(0, -0.3, 1.0), D(1, 0, 0))} if s["rh"] is not None else {}
    bake(rig, "push_door", t, step=1, dirs=dirs)


#                                ciclo passada               apoio elev. larg. queda bob  fase incl q.yaw q.roll sway imp
def stairs_up(rig):
    stairs_loco(rig, "stairs_up", Gait(1.05, (RUN * 0.55, RUN * 0.55), 0.6, 0.12, 0.1, 0.06, 0.02, 0.0, 10, 4, 3,
                                       0.015, 0.4, "walk", 16, heel=2, toe_off=18), RISE / RUN)


def stairs_down(rig):
    stairs_loco(rig, "stairs_down", Gait(1.0, (RUN * 0.55, RUN * 0.55), 0.62, 0.08, 0.1, 0.07, 0.015, 0.0, 1, 4, 3,
                                         0.015, 0.45, "walk", 12, heel=0, toe_off=10), -RISE / RUN)


def stairs_up_slow(rig):
    stairs_loco(rig, "stairs_up_slow", Gait(1.6, (RUN * 0.5, RUN * 0.5), 0.66, 0.12, 0.11, 0.08, 0.015, 0.0, 13, 3,
                                            4, 0.02, 0.25, "walk", 8, heel=2, toe_off=14), RISE / RUN, careful=0.4)


def stairs_down_slow(rig):
    stairs_loco(rig, "stairs_down_slow", Gait(1.7, (RUN * 0.5, RUN * 0.5), 0.68, 0.07, 0.12, 0.11, 0.01, 0.0, 4, 3,
                                              4, 0.025, 0.2, "walk", 6, heel=0, toe_off=8), -RISE / RUN, careful=1.0)


def create_all(rig):
    for fn in (stairs_up, stairs_down, stairs_up_slow, stairs_down_slow, stairs_idle, wall_touch, wall_bump,
               wall_bump_hard, pet_horse, feed_horse, push_door):
        fn(rig)

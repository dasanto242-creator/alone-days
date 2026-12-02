"""Animações de COMBATE (espada e escudo) e de MONTARIA a cavalo do sobrevivente/bandido.

Tudo por quadros-chave interpolados (com curvas de aceleração: o golpe "explode" e desacelera
no fim), pernas e braços por cinemática inversa:
  - guarda (escudo à frente, espada pronta), defesa (escudo alto), andar com a espada;
  - 4 golpes em sequência (diagonal, revés subindo, vertical por cima, estocada final),
    golpe forte carregado, contra-ataque (empurrão de escudo + estocada) e aparar;
  - impacto na defesa, quebra de guarda, reações a golpe leve e pesado;
  - esquiva rolando e passo para trás;
  - sacar e guardar a espada;
  - cavalo: montar, desmontar, sentado (passo/trote/meio-galope) e galope em pé nos estribos.
Referencial do peito: x = esquerda, y = trás, z = cima (como em survivor_anims.chest_vec).
"""
import math
import os
import sys

from mathutils import Quaternion, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import horse_layout as HL  # noqa: E402
from survivor_anims import FWD, X, Y, Z, chest_center, finish, new_action, q, smooth  # noqa: E402


def V(*a):
    return Vector(a)


def D(*a):
    return Vector(a).normalized()


def ease(kind, t):
    t = min(max(t, 0.0), 1.0)
    if kind == "lin":
        return t
    if kind == "fast":      # golpe: arranca rápido e desacelera
        return 1.0 - (1.0 - t) ** 3
    if kind == "snap":
        return 1.0 - (1.0 - t) ** 5
    if kind == "in":        # preparação: começa devagar
        return t * t
    return smooth(t)


def _lerp(a, b, t):
    if isinstance(a, Vector):
        return a.lerp(b, t)
    if isinstance(a, tuple):
        return tuple(x + (y - x) * t for x, y in zip(a, b))
    return a + (b - a) * t


class Track:
    """Lista de quadros-chave; cada chave herda os valores da anterior e muda só o que indicar."""

    def __init__(self, base, keys):
        self.keys = []
        cur = dict(base)
        for k in keys:
            f, ch = k[0], k[1]
            e = k[2] if len(k) > 2 else "smooth"
            if ch == "BASE":
                cur = dict(base)
            else:
                cur = dict(cur)
                cur.update(ch)
            self.keys.append((f, dict(cur), e))
        self.frames = self.keys[-1][0]

    def at(self, f):
        ks = self.keys
        if f <= ks[0][0]:
            return dict(ks[0][1])
        for (f0, p0, e), (f1, p1, _) in zip(ks, ks[1:]):
            if f <= f1:
                t = ease(e, (f - f0) / max(f1 - f0, 1e-6))
                return {n: _lerp(p0[n], p1[n], t) for n in p0}
        return dict(ks[-1][1])


# ---------------------------------------------------------------- pose de combate

def guard_base(rig):
    ga = rig.ground_ankle
    return {
        "hips": V(0.0, 0.03, -0.07), "yaw": -18.0, "lean": 7.0, "roll": 0.0, "pitch": 0.0,
        "head": (4.0, 0.0),
        "lf": V(0.15, -0.17, ga), "rf": V(-0.15, 0.18, ga), "lfl": 0.0, "rfl": 0.0,
        "lfp": 0.0, "rfp": 0.0,
        "sw": V(-0.17, -0.3, -0.3), "bl": D(0.05, -0.55, 0.83),
        "sh": V(0.03, -0.36, -0.2), "shf": D(-1.0, -0.4, -0.1), "sht": D(0.0, -0.25, 1.0),
        "swing": 0.0,
    }


def block_base(rig):
    b = guard_base(rig)
    # escudo alto e no centro, cobrindo do queixo à cintura; espada recolhida atrás dele
    b.update({"hips": V(0.0, 0.05, -0.12), "lean": 11.0, "yaw": -24.0,
              "sh": V(-0.14, -0.44, 0.1), "shf": D(-1.0, -0.12, 0.1), "sht": D(0.0, -0.2, 1.0),
              "sw": V(-0.26, -0.1, -0.22), "bl": D(0.1, -0.45, 0.88), "head": (8.0, 0.0)})
    return b


def apply_pose(rig, p, prev=None, nxt=None, tuck=None):
    """Monta a pose a partir dos parâmetros. prev/nxt: parâmetros em f-1/f+1 (direção do fio)."""
    rig.begin()
    rig.pelvis(p["hips"], yaw=p["yaw"] * 0.45, roll=p["roll"], pitch=p["pitch"])
    rig.torso(lean=p["lean"], yaw=p["yaw"], roll=p["roll"] * 0.5)
    rig.head(pitch=p["head"][0], yaw=p["head"][1])
    ga = rig.ground_ankle
    for side, key, lift_key, pitch_key in (("L", "lf", "lfl", "lfp"), ("R", "rf", "rfl", "rfp")):
        target = Vector(p[key])
        target.z += p[lift_key]
        if tuck is not None and side in tuck:
            target = target.lerp(tuck[side][0], tuck[side][1])
        yaw = 8.0 if side == "L" else -14.0
        rig.foot(side, target, pitch=p[pitch_key], yaw=yaw + p["yaw"] * 0.4)
    cc = chest_center(rig)
    # espada: mão direita, lâmina no eixo do polegar, fio na direção do movimento da ponta
    grip = cc + rig.chest_vec(p["sw"])
    blade = rig.chest_vec(p["bl"]).normalized()
    natural = grip - rig.shoulder_pos("R")
    edge = natural
    if prev is not None and nxt is not None:
        tip0 = prev["sw"] + prev["bl"] * 0.8
        tip1 = nxt["sw"] + nxt["bl"] * 0.8
        motion = rig.chest_vec(tip1 - tip0)
        k = min(motion.length * 9.0, 0.9)
        if motion.length > 1e-4:
            edge = natural.normalized().lerp(motion.normalized(), k)
    edge = edge - blade * edge.dot(blade)
    if edge.length < 1e-3:
        edge = rig.chest_vec(V(0, -1, 0))
        edge = edge - blade * edge.dot(blade)
    rig.hand("R", grip, fwd=edge.normalized(), thumb=blade, fist=1.0,
             pole=rig.chest_vec(V(-0.5, 0.6, -0.5)))
    # escudo: antebraço esquerdo atravessado na frente do peito, costas da mão para a frente
    sgrip = cc + rig.chest_vec(p["sh"])
    rig.hand("L", sgrip, fwd=rig.chest_vec(p["shf"]).normalized(), thumb=rig.chest_vec(p["sht"]).normalized(),
             fist=1.0, pole=rig.chest_vec(V(0.75, 0.25, -0.5)))


def bake(rig, name, track, cyclic=False, step=1, tuck_fn=None):
    act = new_action(rig, name, track.frames)
    for f in range(0, track.frames + 1, step):
        p = track.at(f)
        tk = tuck_fn(rig, f, p) if tuck_fn else None
        apply_pose(rig, p, track.at(f - 0.5), track.at(f + 0.5), tk)
        rig.key(f)
    if track.frames % step:
        f = track.frames
        apply_pose(rig, track.at(f), track.at(f - 0.5), track.at(f + 0.5))
        rig.key(f)
    finish(rig, act, cyclic=cyclic)


def carry_pose(rig, b):
    """Espada na mão FORA de combate: braço direito solto ao lado do corpo, cotovelo pouco dobrado,
    lâmina para a frente e para baixo (longe da perna); escudo no antebraço esquerdo, braço solto
    com o escudo virado para fora. Só braços — tronco e pernas vêm da locomoção."""
    cc = chest_center(rig)
    grip = cc + rig.chest_vec(V(-0.235, -0.1, -0.56 + b))
    blade = rig.chest_vec(D(-0.14, -0.78, -0.6)).normalized()
    natural = grip - rig.shoulder_pos("R")
    edge = natural - blade * natural.dot(blade)
    rig.hand("R", grip, fwd=edge.normalized(), thumb=blade, fist=1.0,
             pole=rig.chest_vec(V(-0.45, 0.85, -0.2)))
    sgrip = cc + rig.chest_vec(V(0.245, -0.12, -0.53 + b * 0.8))
    rig.hand("L", sgrip, fwd=rig.chest_vec(D(0.05, -1.0, -0.35)).normalized(),
             thumb=rig.chest_vec(D(0.0, -0.3, 1.0)).normalized(), fist=1.0,
             pole=rig.chest_vec(V(0.45, 0.85, -0.2)))


def carry(rig):
    act = new_action(rig, "carry_sword", 60)
    for f in (0, 30, 60):
        rig.begin()
        carry_pose(rig, 0.006 * math.sin(2 * math.pi * f / 60))
        rig.key(f)
    finish(rig, act, cyclic=True)


def holds(rig):
    carry(rig)
    g = guard_base(rig)
    bake(rig, "hold_sword", Track(g, [(0, {}), (30, {"sw": g["sw"] + V(0, 0, 0.008), "sh": g["sh"] + V(0, 0, 0.006)}),
                                       (60, {"sw": g["sw"], "sh": g["sh"]})]), cyclic=True, step=6)
    b = block_base(rig)
    bake(rig, "block", Track(b, [(0, {}), (30, {"sh": b["sh"] + V(0, 0, 0.006)}), (60, {"sh": b["sh"]})]),
         cyclic=True, step=6)


# ---------------------------------------------------------------- golpes

def attacks(rig):
    g = guard_base(rig)
    ga = rig.ground_ankle
    lf_step = lambda d: V(0.16, -0.17 - d, ga)  # noqa: E731
    # 1: diagonal de cima/direita para baixo/esquerda
    bake(rig, "sw_atk1", Track(g, [
        (0, {}),
        (6, {"yaw": -52, "lean": 2, "hips": V(0.02, 0.07, -0.08), "sw": V(-0.33, 0.03, 0.13), "bl": D(0.28, 0.62, 0.73),
             "sh": V(0.1, -0.3, -0.22), "head": (2, -4), "lf": lf_step(0.08), "lfl": 0.06}, "in"),
        (10, {"yaw": 2, "lean": 13, "hips": V(0.0, -0.1, -0.11), "sw": V(-0.02, -0.56, -0.04), "bl": D(0.58, -0.74, 0.3),
              "lf": lf_step(0.3), "lfl": 0.0}, "fast"),
        (13, {"yaw": 28, "lean": 17, "hips": V(0.0, -0.13, -0.13), "sw": V(0.3, -0.33, -0.37), "bl": D(0.76, 0.12, -0.63),
              "sh": V(0.16, -0.24, -0.25)}, "smooth"),
        (17, {"yaw": 18, "lean": 13}),
        (24, {**g, "lf": g["lf"]}),
    ]))
    # 2: revés subindo (baixo/esquerda para cima/direita)
    bake(rig, "sw_atk2", Track(g, [
        (0, {}),
        (6, {"yaw": 18, "lean": 9, "hips": V(0.0, 0.04, -0.1), "sw": V(0.24, -0.16, -0.33), "bl": D(0.55, 0.5, -0.66),
             "sh": V(0.16, -0.2, -0.3), "head": (6, 6)}, "in"),
        (10, {"yaw": -24, "lean": 10, "hips": V(0.0, -0.1, -0.1), "sw": V(-0.04, -0.56, -0.06), "bl": D(-0.62, -0.68, 0.38),
              "lf": lf_step(0.22)}, "fast"),
        (13, {"yaw": -55, "lean": 4, "hips": V(0.0, -0.12, -0.08), "sw": V(-0.36, -0.26, 0.2), "bl": D(-0.5, 0.35, 0.8),
              "sh": V(0.06, -0.36, -0.15)}, "smooth"),
        (17, {"yaw": -45}),
        (24, dict(g)),
    ]))
    # 3: vertical por cima da cabeça
    bake(rig, "sw_atk3", Track(g, [
        (0, {}),
        (7, {"yaw": -26, "lean": -7, "hips": V(0.0, 0.07, -0.04), "sw": V(-0.1, -0.03, 0.4), "bl": D(0.08, 0.86, 0.5),
             "sh": V(0.06, -0.4, -0.06), "head": (-6, 0), "lf": lf_step(0.06), "lfl": 0.07}, "in"),
        (11, {"yaw": -8, "lean": 24, "hips": V(0.0, -0.15, -0.17), "sw": V(-0.04, -0.57, -0.1), "bl": D(0.05, -0.96, 0.0),
              "lf": lf_step(0.32), "lfl": 0.0, "head": (14, 0)}, "fast"),
        (14, {"lean": 31, "hips": V(0.0, -0.17, -0.21), "sw": V(-0.02, -0.42, -0.43), "bl": D(0.05, -0.55, -0.83)}),
        (19, {"lean": 26}),
        (27, dict(g)),
    ]))
    # 4: estocada final (puxa a espada até o quadril e lança o corpo inteiro para a frente)
    bake(rig, "sw_atk4", Track(g, [
        (0, {}),
        (8, {"yaw": -46, "lean": 0, "hips": V(0.0, 0.09, -0.12), "sw": V(-0.3, 0.08, -0.2), "bl": D(0.03, -0.98, 0.12),
             "sh": V(0.05, -0.44, -0.1), "rf": V(-0.15, 0.3, ga)}, "in"),
        (12, {"yaw": -4, "lean": 19, "hips": V(0.0, -0.3, -0.19), "lf": lf_step(0.44), "lfl": 0.0,
              "sw": V(-0.04, -0.76, -0.05), "bl": D(0.0, -1.0, 0.05), "sh": V(0.15, -0.2, -0.25)}, "fast"),
        (17, {"lean": 17}),
        (31, dict(g)),
    ]))
    # golpe forte carregado: prepara alto (segura enquanto carrega) e desce com o corpo todo
    bake(rig, "sw_heavy", Track(g, [
        (0, {}),
        (10, {"yaw": -72, "lean": -5, "hips": V(0.02, 0.11, -0.13), "sw": V(-0.28, 0.13, 0.32), "bl": D(0.36, 0.56, 0.75),
              "sh": V(0.14, -0.27, -0.16), "head": (0, -8), "rf": V(-0.16, 0.3, ga)}, "in"),
        (16, {"sw": V(-0.29, 0.14, 0.33), "lean": -6}, "lin"),
        (20, {"yaw": 12, "lean": 27, "hips": V(0.0, -0.27, -0.23), "lf": lf_step(0.42), "sw": V(0.05, -0.6, -0.14),
              "bl": D(0.6, -0.75, -0.25), "head": (12, 0)}, "snap"),
        (24, {"yaw": 42, "lean": 33, "hips": V(0.0, -0.3, -0.26), "sw": V(0.33, -0.25, -0.45), "bl": D(0.6, 0.3, -0.75),
              "sh": V(0.2, -0.2, -0.3)}),
        (30, {"yaw": 34, "lean": 26}),
        (42, dict(g)),
    ]))
    # contra-ataque depois de aparar: empurrão com o escudo e estocada
    bake(rig, "sw_riposte", Track(g, [
        (0, {}),
        (4, {"sh": V(0.0, -0.64, -0.05), "shf": D(-1.0, -0.6, 0.0), "yaw": 12, "lean": 13, "hips": V(0.0, -0.12, -0.1),
             "sw": V(-0.3, 0.05, -0.16), "bl": D(0.0, -1.0, 0.1), "lf": lf_step(0.2)}, "fast"),
        (8, {"sh": V(0.12, -0.3, -0.22), "yaw": -36, "lean": 6, "sw": V(-0.31, 0.08, -0.2)}),
        (12, {"sw": V(-0.03, -0.8, -0.02), "bl": D(0.0, -1.0, 0.0), "yaw": -2, "lean": 21, "hips": V(0.0, -0.32, -0.19),
              "lf": lf_step(0.46)}, "fast"),
        (17, {"lean": 19}),
        (32, dict(g)),
    ]))
    # aparar: o escudo varre o golpe para fora no último instante
    bake(rig, "sw_parry", Track(g, [
        (0, {}),
        (3, {"sh": V(-0.06, -0.52, 0.02), "shf": D(-1.0, -0.65, 0.25), "yaw": 14, "lean": 5,
             "sw": V(-0.27, -0.08, -0.2)}, "snap"),
        (7, {"sh": V(-0.22, -0.42, -0.06), "shf": D(-0.85, 0.1, 0.0), "yaw": 22}),
        (18, dict(g)),
    ]))


# ---------------------------------------------------------------- defesa e reações

def reactions(rig):
    g = guard_base(rig)
    b = block_base(rig)
    ga = rig.ground_ankle
    # impacto na defesa: o escudo é empurrado contra o corpo, o corpo cede e volta
    bake(rig, "sw_block_hit", Track(b, [
        (0, {}),
        (3, {"hips": V(0.0, 0.14, -0.14), "lean": 3, "sh": V(0.0, -0.3, 0.07), "head": (0, 6), "rf": V(-0.15, 0.3, ga)}, "snap"),
        (13, dict(b)),
    ]))
    # quebra de guarda / foi aparado: braços abertos, tronco para trás, passo para trás
    bake(rig, "sw_stagger", Track(g, [
        (0, {}),
        (5, {"hips": V(0.0, 0.2, -0.05), "lean": -19, "yaw": 26, "sh": V(0.38, -0.12, -0.1), "shf": D(-0.3, -0.6, -0.6),
             "sw": V(-0.46, 0.0, 0.02), "bl": D(-0.6, 0.35, 0.7), "head": (-22, 16), "rf": V(-0.17, 0.42, ga), "rfl": 0.05}, "snap"),
        (14, {"hips": V(0.0, 0.3, -0.12), "lean": -6, "yaw": 10, "lf": V(0.15, 0.05, ga), "rfl": 0.0}),
        (30, dict(g)),
    ]))
    # golpe leve: o corpo torce e a cabeça vai para trás
    bake(rig, "hit_light", Track(g, [
        (0, {}),
        (3, {"yaw": -38, "lean": -9, "head": (-16, -22), "hips": V(0.0, 0.07, -0.08), "sw": V(-0.3, -0.18, -0.25)}, "snap"),
        (15, dict(g)),
    ]))
    # golpe pesado: é jogado para trás, tropeça e se recompõe
    bake(rig, "hit_heavy", Track(g, [
        (0, {}),
        (4, {"lean": -24, "hips": V(0.0, 0.24, -0.03), "head": (-26, 8), "sh": V(0.34, -0.15, -0.05),
             "sw": V(-0.42, 0.02, 0.0), "rf": V(-0.16, 0.42, ga), "rfl": 0.06}, "snap"),
        (12, {"lean": 14, "hips": V(0.0, 0.35, -0.18), "lf": V(0.15, 0.12, ga), "rfl": 0.0, "head": (10, 0)}),
        (32, dict(g)),
    ]))
    # passo para trás (esquiva curta)
    bake(rig, "dodge_back", Track(g, [
        (0, {}),
        (3, {"hips": V(0.0, 0.0, -0.14), "lean": 12}),
        (8, {"hips": V(0.0, 0.16, 0.0), "lean": 4, "lfl": 0.12, "rfl": 0.1, "lf": V(0.15, 0.05, ga), "rf": V(-0.15, 0.35, ga)},
         "fast"),
        (12, {"hips": V(0.0, 0.14, -0.14), "lean": 10, "lfl": 0.0, "rfl": 0.0}),
        (19, dict(g)),
    ]))


def dodge_roll(rig):
    """Rolamento para a frente por cima do ombro: o corpo inteiro gira 360° em volta do quadril."""
    g = guard_base(rig)
    ga = rig.ground_ankle
    frames = 26
    act = new_action(rig, "dodge_roll", frames)
    keys_ang = [(0, 0), (4, 25), (8, 110), (12, 205), (16, 290), (20, 345), (26, 360)]
    keys_z = [(0, -0.07), (4, -0.38), (8, -0.6), (12, -0.66), (16, -0.55), (20, -0.38), (26, -0.07)]
    for f in range(frames + 1):
        ang = _piece(keys_ang, f)
        z = _piece(keys_z, f)
        air = smooth(min(max((f - 5) / 3, 0), 1)) * (1 - smooth(min(max((f - 16) / 4, 0), 1)))
        rig.begin()
        hips = V(0.0, 0.03, z)
        rig.pelvis(hips, yaw=-6, pitch=ang)
        curl = 45 * math.sin(math.pi * min(f / 22, 1.0))
        root_q = rig.world("root")
        rig.torso(lean=ang + curl, yaw=-10)
        rig.head(pitch=ang + curl + 30 * math.sin(math.pi * min(f / 22, 1.0)), yaw=0)
        pelvis = rig.pos("root")
        for side, sx in (("L", 1.0), ("R", -1.0)):
            ground = V(sx * 0.15, -0.17 if side == "L" else 0.18, ga)
            if f > 18:
                ground = V(sx * 0.16, -0.05 if side == "L" else 0.1, ga)
            tuck = pelvis + root_q @ V(sx * 0.14, 0.2, -0.38)
            rig.foot(side, ground.lerp(tuck, air), pitch=0.0)
        cc = chest_center(rig)
        tuck_k = air
        grip = cc + rig.chest_vec(V(-0.25, -0.25, -0.15)).lerp(rig.chest_vec(V(-0.2, -0.15, -0.1)), tuck_k)
        blade = rig.chest_vec(D(-0.2, 0.7, 0.2))
        edge = rig.chest_vec(D(0, -0.3, 1.0))
        edge = (edge - blade * edge.dot(blade)).normalized()
        rig.hand("R", grip, fwd=edge, thumb=blade.normalized(), fist=1.0)
        sgrip = cc + rig.chest_vec(V(0.12, -0.32, -0.05))
        rig.hand("L", sgrip, fwd=rig.chest_vec(D(-1.0, -0.3, 0.0)), thumb=rig.chest_vec(D(0, -0.2, 1)), fist=1.0,
                 pole=rig.chest_vec(V(0.75, 0.25, -0.5)))
        if f >= 22:
            # termina voltando à guarda
            k = smooth((f - 22) / 4)
            p = g
            if k > 0.0:
                apply_pose(rig, {**p, "hips": V(0, 0.03, _lerp(-0.38, -0.07, k)), "lean": _lerp(20, 7, k)})
        rig.key(f)
    finish(rig, act, cyclic=False)


def _piece(keys, f):
    for (f0, v0), (f1, v1) in zip(keys, keys[1:]):
        if f <= f1:
            return v0 + (v1 - v0) * smooth((f - f0) / max(f1 - f0, 1e-6))
    return keys[-1][1]


def draw_sheathe(rig):
    """Sacar a espada da bainha na cintura esquerda (a mão direita cruza o corpo) e guardar."""
    g = guard_base(rig)
    back = {"sw": V(0.13, -0.16, -0.5), "bl": D(0.05, 0.5, -0.86), "yaw": 22, "lean": 12, "head": (18, 12)}
    tr = Track(g, [(0, {"sw": V(-0.22, -0.05, -0.35), "bl": D(0.1, -0.3, -0.95)}), (7, back, "in"), (9, back),
                   (18, dict(g), "fast")])
    bake(rig, "draw_sword", tr)
    tr2 = Track(g, [(0, {}), (9, back, "smooth"), (11, back), (20, {"sw": V(-0.22, -0.05, -0.35), "bl": D(0.1, -0.3, -0.95),
                                                                   "yaw": 0, "lean": 3, "head": (3, 0)})])
    bake(rig, "sheathe_sword", tr2)


# ---------------------------------------------------------------- cavalo

def _horse_to_rider(p):
    """Ponto do cavalo (layout) -> referencial do cavaleiro (origem = assento)."""
    return V(-p[0], -(p[1] - HL.SEAT[1]), p[2] - HL.SEAT[2])


def _horse_hips(rig, up=0.0, fwd=0.0):
    return V(0.0, 0.03 - fwd, 0.1 + up - rig.rest_head["root"].z)


def ride_horse_pose(rig, lean=5.0, up=0.0, fwd=0.0, hands_fwd=0.0, hands_up=0.0, roll=0.0, knee=0.35, head=0.0):
    ga = rig.ground_ankle
    rig.begin()
    rig.pelvis(_horse_hips(rig, up, fwd), roll=roll * 0.4, pitch=4 + lean * 0.25)
    rig.torso(lean=lean, roll=roll)
    rig.head(pitch=-lean * 0.55 + 3 + head, yaw=0)
    sy, sz = HL.STIRRUP
    for side, sx in (("L", 1.0), ("R", -1.0)):
        st = _horse_to_rider((-sx * HL.STIRRUP_X, sy, sz))
        rig.foot(side, V(st.x, st.y, st.z + ga), pitch=14, yaw=sx * 10, knee_out=knee)
    hands = _horse_to_rider((0.0, 0.78 + hands_fwd, 1.98 + hands_up))
    for side, sx in (("L", 1.0), ("R", -1.0)):
        rig.hand(side, hands + V(sx * 0.08, 0, 0), fwd=rig.chest_vec(D(0, -1, -0.3)), thumb=rig.chest_vec(D(-sx * 0.2, -0.3, 1)),
                 fist=0.9, pole=rig.chest_vec(V(sx * 0.5, 0.6, -0.5)))


def horse_riding(rig):
    poses = {
        "horse_ride": dict(lean=4.0),
        "horse_trot": dict(lean=9.0, hands_fwd=0.03),
        "horse_canter": dict(lean=15.0, hands_fwd=0.06, hands_up=-0.03),
        # galope: em pé nos estribos, quadril fora da sela, tronco deitado, mãos à frente no pescoço
        "horse_gallop": dict(lean=38.0, up=0.13, fwd=0.1, hands_fwd=0.2, hands_up=-0.12, knee=0.45, head=-14.0),
        "horse_ride_left": dict(lean=6.0, roll=-12.0),
        "horse_ride_right": dict(lean=6.0, roll=12.0),
    }
    for name, kw in poses.items():
        act = new_action(rig, name, 2)
        for f in (0, 2):
            ride_horse_pose(rig, **kw)
            rig.key(f)
        finish(rig, act)


def horse_mount_pose(rig, f):
    ga = rig.ground_ankle
    spot = _horse_to_rider(HL.MOUNT_SPOT)
    gx, gy, g = spot.x, spot.y, spot.z
    r0 = rig.rest_head["root"].z
    seat = _horse_hips(rig)
    sy, sz = HL.STIRRUP
    stl = _horse_to_rider((-HL.STIRRUP_X, sy, sz))
    str_ = _horse_to_rider((HL.STIRRUP_X, sy, sz))
    stand_on = stl.z               # sola no estribo
    from survivor_anims import keyed
    px, py, pz, yaw, lean = keyed([
        (0, (gx, gy, g, -90, 4)),
        (8, (gx - 0.05, gy, g - 0.08, -90, 14)),
        (16, (stl.x + 0.12, gy, stand_on - 0.02, -88, 22)),
        (26, (0.18, 0.04, stand_on + 0.04, -55, 30)),
        (36, (0.03, seat.y, seat.z + 0.06, -10, 14)),
        (46, (0.0, seat.y, seat.z, 0, 5)),
    ], f)
    rig.begin()
    rig.pelvis(V(px, py, pz), yaw=yaw, pitch=4 * smooth((f - 36) / 8))
    rig.torso(lean=lean, yaw=yaw * 0.2)
    rig.head(pitch=-10 + 14 * smooth((f - 30) / 14))
    # pé esquerdo: chão -> estribo esquerdo (fica nele); pé direito: chão -> passa por cima da garupa -> estribo direito
    lf = keyed([(0, (gx, gy - 0.12, g + ga)), (6, (gx, gy - 0.12, g + ga)), (12, (stl.x, stl.y, stl.z + ga)),
                (46, (stl.x, stl.y, stl.z + ga))], f)
    rf = keyed([(0, (gx, gy + 0.12, g + ga)), (16, (gx - 0.1, gy + 0.12, g + ga)), (24, (0.25, 0.4, stand_on + 0.75)),
                (31, (-0.2, 0.42, stand_on + 0.85)), (38, (str_.x, str_.y + 0.05, str_.z + ga + 0.12)),
                (46, (str_.x, str_.y, str_.z + ga))], f)
    rig.foot("L", V(*lf), pitch=14 * smooth((f - 36) / 8), knee_out=0.35 * smooth((f - 26) / 10))
    rig.foot("R", V(*rf), pitch=14 * smooth((f - 40) / 6), knee_out=0.35 * smooth((f - 30) / 10),
             knee_back=0.35 * math.sin(math.pi * min(max((f - 16) / 22, 0.0), 1.0)))
    horn = _horse_to_rider(HL.HORN)
    cantle = _horse_to_rider((0.0, HL.SADDLE_Y[0] + 0.02, HL.SEAT[2] + 0.08))
    reins = _horse_to_rider((0.0, 0.78, 1.98))
    rest_l = rig.shoulder_pos("L") + rig.chest_vec(V(0.08, -0.05, -0.55))
    rest_r = rig.shoulder_pos("R") + rig.chest_vec(V(-0.08, -0.05, -0.55))
    k_reach = smooth(f / 7)
    k_end = smooth((f - 34) / 10)
    lh = rest_l.lerp(horn + V(0.02, -0.02, 0.02), k_reach).lerp(reins + V(0.08, 0, 0), k_end)
    rh = rest_r.lerp(cantle + V(0.06, 0.0, 0.02), k_reach)
    rh = rh.lerp(horn + V(-0.04, 0.03, 0.03), smooth((f - 24) / 8)).lerp(reins + V(-0.08, 0, 0), k_end)
    rig.hand("L", lh, fist=0.85)
    rig.hand("R", rh, fist=0.85)


def horse_mount(rig):
    frames = 46
    act = new_action(rig, "horse_mount", frames)
    for f in range(0, frames + 1, 2):
        horse_mount_pose(rig, f)
        rig.key(f)
    finish(rig, act, cyclic=False)
    act = new_action(rig, "horse_dismount", frames)
    for f in range(0, frames + 1, 2):
        horse_mount_pose(rig, frames - f)
        rig.key(f)
    finish(rig, act, cyclic=False)


def create_all(rig):
    holds(rig)
    attacks(rig)
    reactions(rig)
    dodge_roll(rig)
    draw_sheathe(rig)
    horse_riding(rig)
    horse_mount(rig)
    bow_anims(rig)
    drink_river(rig)


# ---------------------------------------------------------------- arco e flecha
# Posições do arco (mão esquerda) e da mão direita no referencial do CORPO (relativas ao centro
# do peito, sem girar com o tronco): assim a mira fica sempre para a frente mesmo com o tronco
# de lado (postura de arqueiro: ombro esquerdo para o alvo).

def bow_base(rig):
    ga = rig.ground_ankle
    return {
        "hips": V(0.0, 0.0, -0.03), "yaw": -10.0, "lean": 4.0, "head": (4.0, 0.0),
        "lf": V(0.13, -0.08, ga), "rf": V(-0.13, 0.08, ga),
        "bg": V(0.22, -0.28, -0.38), "bu": D(0.25, -0.35, 1.0),
        "rh": V(-0.24, -0.06, -0.42), "rfist": 0.3, "rpole": V(-0.5, 0.7, -0.4),
    }


def bow_aim(rig):
    b = bow_base(rig)
    ga = rig.ground_ankle
    b.update({"hips": V(0.0, 0.03, -0.05), "yaw": -52.0, "lean": 3.0, "head": (2.0, 0.0),
              "lf": V(0.16, -0.14, ga), "rf": V(-0.16, 0.17, ga),
              "bg": V(0.04, -0.66, 0.06), "bu": D(-0.12, 0.0, 1.0),
              "rh": V(-0.05, -0.09, 0.15), "rfist": 0.55, "rpole": V(-0.55, 0.45, 0.12)})
    return b


def bow_apply(rig, p):
    rig.begin()
    rig.pelvis(p["hips"], yaw=p["yaw"] * 0.45)
    rig.torso(lean=p["lean"], yaw=p["yaw"])
    rig.head(pitch=p["head"][0], yaw=p["head"][1])
    rig.foot("L", Vector(p["lf"]), yaw=8.0 + p["yaw"] * 0.4)
    rig.foot("R", Vector(p["rf"]), yaw=-14.0 + p["yaw"] * 0.4)
    cc = chest_center(rig)
    grip = cc + p["bg"]
    arm_dir = (grip - rig.shoulder_pos("L")).normalized()
    up = Vector(p["bu"]).normalized()
    up = (up - arm_dir * up.dot(arm_dir)).normalized()
    rig.hand("L", grip, fwd=arm_dir, thumb=up, fist=1.0, pole=cc + V(0.55, 0.2, -0.45))
    rig.hand("R", cc + p["rh"], fist=p["rfist"], pole=cc + p["rpole"])


def bow_bake(rig, name, track, cyclic=False, step=1):
    act = new_action(rig, name, track.frames)
    for f in list(range(0, track.frames + 1, step)) + ([track.frames] if track.frames % step else []):
        bow_apply(rig, track.at(f))
        rig.key(f)
    finish(rig, act, cyclic=cyclic)


def bow_anims(rig):
    h = bow_base(rig)
    a = bow_aim(rig)
    bow_bake(rig, "hold_bow", Track(h, [(0, {}), (30, {"bg": h["bg"] + V(0, 0, 0.008)}), (60, {"bg": h["bg"]})]),
             cyclic=True, step=6)
    bow_bake(rig, "aim_bow", Track(a, [(0, {}), (30, {"bg": a["bg"] + V(0, 0, 0.004), "rh": a["rh"] + V(0, 0.004, 0)}),
                                       (60, {"bg": a["bg"], "rh": a["rh"]})]), cyclic=True, step=6)
    quiver = V(-0.27, 0.12, -0.28)
    nock = {"bg": V(0.06, -0.5, -0.06), "bu": D(-0.45, 0.0, 1.0), "rh": V(0.0, -0.4, -0.03), "rfist": 0.7, "yaw": -40.0,
            "head": (8.0, 0.0)}
    # puxar a primeira flecha: mão à aljava, encaixa na corda e puxa até o queixo
    bow_bake(rig, "bow_draw", Track(h, [
        (0, {}),
        (5, {"rh": quiver, "rfist": 0.85, "yaw": -22.0, "head": (10.0, -18.0)}, "in"),
        (10, nock),
        (14, {**a, "rh": V(-0.02, -0.3, 0.1)}),
        (20, dict(a), "smooth"),
    ]))
    # soltar: a mão abre e escapa para trás; pega outra flecha, encaixa e puxa de novo
    bow_bake(rig, "bow_fire", Track(a, [
        (0, {}),
        (2, {"rh": a["rh"] + V(-0.05, 0.1, 0.02), "rfist": 0.05}, "snap"),
        (6, {"rh": a["rh"] + V(-0.06, 0.12, 0.0), "rfist": 0.1}),
        (11, {"rh": quiver + V(0.0, 0.0, 0.06), "rfist": 0.85, "bg": a["bg"] + V(0, 0, -0.06), "head": (6.0, -10.0)}),
        (15, {**nock, "bg": V(0.05, -0.58, 0.02), "rh": V(0.0, -0.46, 0.02), "yaw": -48.0}),
        (24, dict(a)),
    ]))
    # guardar o arco depois de mirar (só abaixa)
    bow_bake(rig, "bow_lower", Track(a, [(0, {}), (10, dict(h))]))


# ---------------------------------------------------------------- beber no rio

def drink_river(rig):
    """Ajoelha na margem, junta as mãos em concha na água, leva à boca (duas vezes) e levanta."""
    ga = rig.ground_ankle
    frames = 78
    act = new_action(rig, "drink_river", frames)
    from survivor_anims import keyed
    # quadro: (queda do quadril, inclinação, mãos: 0 = soltas, 1 = na água, 2 = na boca, cabeça)
    keys = [(0, (0.0, 3, 0.0, 2)), (12, (0.5, 40, 1.0, 30)), (19, (0.52, 44, 1.0, 34)),
            (29, (0.46, 14, 2.0, -6)), (37, (0.46, 10, 2.0, -24)), (45, (0.5, 42, 1.0, 32)),
            (51, (0.52, 44, 1.0, 34)), (60, (0.46, 13, 2.0, -20)), (66, (0.46, 12, 1.6, -4)),
            (78, (0.0, 3, 0.0, 2))]
    for f in range(0, frames + 1, 2):
        drop, lean, reach, head = keyed(keys, f)
        rig.begin()
        k = drop / 0.52
        rig.pelvis(V(0.0, 0.06 * k, -drop), pitch=lean * 0.25)
        rig.torso(lean=lean)
        rig.head(pitch=head)
        # pé esquerdo à frente, joelho direito no chão
        rig.foot("L", V(0.15, -0.2 * k - 0.04, ga), yaw=10)
        rig.foot("R", V(-0.15, 0.06 + 0.3 * k, ga + 0.06 * k), pitch=-70 * k, yaw=-12)
        mouth = rig.pos("head") + rig.chest_vec(V(0.0, -0.13, -0.04))
        water = V(0.0, -0.62, 0.06)
        for side, sx in (("L", 1.0), ("R", -1.0)):
            rest = rig.shoulder_pos(side) + rig.chest_vec(V(sx * 0.08, -0.05, -0.55))
            w = water + V(sx * 0.05, 0, 0)
            m = mouth + rig.chest_vec(V(sx * 0.04, 0.0, -0.04))
            if reach <= 1.0:
                p = rest.lerp(w, smooth(reach))
            else:
                p = w.lerp(m, smooth(reach - 1.0))
            rig.hand(side, p, fist=0.45, pole=rig.chest_vec(V(sx * 0.6, 0.5, -0.5)))
        rig.key(f)
    finish(rig, act, cyclic=False)

"""Animações de REALISMO (v0.9): o corpo reagindo ao chão, à velocidade e ao perigo.

Mesmo referencial das outras (frente = -Y, cima = +Z, esquerda = +X, origem = pés).

Movimento (uma vez só, o jogo controla a velocidade da cápsula junto):
  run_stop        parada brusca correndo: planta o pé da frente, o quadril desce e vai para trás,
                  braços à frente para equilibrar, um passo curto de ajuste
  pivot_turn      virada rápida correndo: abaixa, planta o pé de fora e empurra para o outro lado
  slip_recover    escorrega (lama, pedra molhada): um pé desliza, braços abrem, recupera
  slip_fall       escorrega e cai sentado: apoia as mãos atrás, sacode, levanta
  stumble         tropeça (pé engancha): tronco cai para frente, mãos à frente, passo largo de
                  recuperação
  balance         pisou em pedra solta: os braços abrem, o tronco oscila e estabiliza
  ledge_drop      desce de uma borda andando: agacha na beirada e salta para baixo
  step_up         sobe um degrau alto/pedra: joelho alto, empurra e põe o peso em cima
  duck_under      passa por baixo de galho: abaixa a cabeça e o tronco, mão protege o rosto

Medo e coragem (inimigos e moradores):
  surrender       larga a arma, cai de joelhos com as mãos para cima
  surrender_idle  (laço) ajoelhado, mãos para cima, tremendo, olhando para o chão e para o jogador
  call_help       grita chamando os outros: mão na boca, o outro braço acena por cima da cabeça
  cower           (laço) agachado com os braços sobre a cabeça, encolhido
  relief          alívio: solta o ar, ombros caem, mão no peito
  taunt_desperate encurralado: abre os braços, bate no peito e volta à guarda (raiva)
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from life_anims import D, Keys, V, bake, kneeling, standing  # noqa: E402


def _st(rig):
    return standing(rig), rig.rest_head["root"], rig.ground_ankle


# ---------------------------------------------------------------- movimento

def run_stop(rig):
    """No lugar (a cápsula vai freando para a frente): o pé que planta à frente fica parado no
    mundo, então no corpo ele vem para trás enquanto o corpo desliza por cima dele."""
    base, st, ga = _st(rig)
    t = Keys(base, [
        (0, {"lean": 14.0, "pel": st + V(0, 0, -0.06), "lf": V(0.11, 0.25, ga + 0.08), "rf": V(-0.12, -0.3, ga),
             "lh": V(0.24, 0.12, 0.98), "rh": V(-0.2, -0.3, 1.05), "lfist": 0.5, "rfist": 0.5}),
        # planta o pé direito bem à frente, calcanhar primeiro; quadril desce e fica para trás
        (4, {"lean": 2.0, "pel": st + V(0, 0.08, -0.15), "rf": V(-0.13, -0.48, ga), "rfp": 18.0,
             "lf": V(0.12, 0.3, ga + 0.04), "lfp": -20.0, "ppitch": -6.0,
             "lh": V(0.3, -0.22, 1.12), "rh": V(-0.3, -0.26, 1.1), "lfist": 0.2, "rfist": 0.2, "hp": -6.0}),
        (8, {"lean": -7.0, "pel": st + V(0, 0.06, -0.17), "rf": V(-0.13, -0.3, ga), "rfp": 6.0, "lf": V(0.13, 0.32, ga),
             "lfp": -6.0, "lh": V(0.34, -0.3, 1.2), "rh": V(-0.33, -0.3, 1.18), "hp": -10.0, "jaw": 4.0}),
        # o tronco volta para a frente (inércia) e o pé de trás vem para baixo do corpo
        (13, {"lean": 9.0, "pel": st + V(0, 0.0, -0.1), "rf": V(-0.13, -0.12, ga), "rfp": 0.0, "lf": V(0.12, 0.0, ga + 0.08),
              "lfp": 0.0, "hp": 4.0, "lh": V(0.26, -0.24, 1.08), "rh": V(-0.25, -0.24, 1.06), "jaw": 0.0, "ppitch": 0.0}),
        (18, {"lean": 4.0, "pel": st + V(0, 0.0, -0.05), "lf": V(0.12, -0.06, ga), "rf": V(-0.12, 0.02, ga),
              "lh": None, "rh": None}),
        (24, dict(base)),
    ])
    bake(rig, "run_stop", t, step=1)


def pivot_turn(rig):
    base, st, ga = _st(rig)
    t = Keys(base, [
        (0, {"lean": 12.0, "pel": st + V(0, 0, -0.05)}),
        (3, {"lean": 8.0, "troll": -14.0, "proll": -8.0, "pel": st + V(0.06, 0.02, -0.16), "rf": V(-0.24, -0.2, ga),
             "rfp": 10.0, "lf": V(0.08, 0.12, ga + 0.06), "lh": V(0.42, -0.1, 1.2), "rh": V(-0.16, -0.3, 0.95),
             "hy": 22.0, "tyaw": 14.0}),
        (7, {"lean": 16.0, "troll": 6.0, "proll": 4.0, "pel": st + V(-0.04, -0.06, -0.12), "rf": V(-0.14, 0.08, ga + 0.05),
             "lf": V(0.14, -0.3, ga), "lh": V(0.22, 0.1, 1.0), "rh": V(-0.26, -0.28, 1.08), "hy": 6.0, "tyaw": 0.0}),
        (12, dict(base, lean=10.0, pel=st + V(0, 0, -0.05))),
    ])
    bake(rig, "pivot_turn", t, step=1)


def slip_recover(rig):
    base, st, ga = _st(rig)
    t = Keys(base, [
        (0, {"lean": 8.0}),
        # o pé esquerdo escorrega para a frente, o corpo cai para trás e de lado
        (5, {"lean": -12.0, "proll": 6.0, "troll": -8.0, "pel": st + V(0.04, 0.12, -0.16), "lf": V(0.14, -0.5, ga + 0.06),
             "lfp": 22.0, "rf": V(-0.14, 0.14, ga), "lh": V(0.6, -0.05, 1.38), "rh": V(-0.58, 0.05, 1.5),
             "lfist": 0.0, "rfist": 0.0, "hp": -16.0, "jaw": 12.0}),
        # braços rodam (equilíbrio), o pé de trás corre para debaixo do corpo
        (10, {"lean": -4.0, "proll": -4.0, "troll": 10.0, "pel": st + V(-0.02, 0.06, -0.2), "lf": V(0.16, -0.36, ga + 0.02),
              "rf": V(-0.16, -0.1, ga + 0.08), "lh": V(0.55, -0.25, 1.62), "rh": V(-0.62, -0.2, 1.3), "hp": -6.0}),
        (15, {"lean": 14.0, "proll": 2.0, "troll": -4.0, "pel": st + V(0, -0.02, -0.14), "rf": V(-0.15, -0.24, ga),
              "lh": V(0.46, -0.32, 1.2), "rh": V(-0.44, -0.3, 1.24), "hp": 10.0, "jaw": 4.0}),
        (22, {"lean": 8.0, "proll": 0.0, "troll": 0.0, "pel": st + V(0, -0.06, -0.08), "lf": V(0.13, -0.26, ga),
              "lh": V(0.28, -0.24, 1.05), "rh": V(-0.28, -0.22, 1.05), "hp": 6.0, "jaw": 0.0}),
        (32, dict(base, lf=V(0.12, -0.24, ga), rf=V(-0.12, -0.2, ga), pel=st + V(0, -0.06, -0.025))),
    ])
    bake(rig, "slip_recover", t, step=1)


def slip_fall(rig):
    base, st, ga = _st(rig)
    sit = {"pel": V(0.0, 0.26, 0.17), "ppitch": -24.0, "lean": -6.0, "hp": -4.0,
           "lf": V(0.16, -0.42, ga + 0.02), "rf": V(-0.14, -0.5, ga + 0.04), "lfp": 26.0, "rfp": 30.0,
           "lh": V(0.3, 0.42, 0.1), "rh": V(-0.3, 0.44, 0.1), "lfist": 0.0, "rfist": 0.0}
    kneel = kneeling(rig)
    t = Keys(base, [
        (0, {"lean": 8.0}),
        (5, {"lean": -14.0, "pel": st + V(0.0, 0.12, -0.18), "lf": V(0.13, -0.55, ga + 0.14), "lfp": 30.0,
             "rf": V(-0.14, -0.2, ga + 0.1), "lh": V(0.58, 0.05, 1.3), "rh": V(-0.56, 0.08, 1.36), "lfist": 0.0,
             "rfist": 0.0, "hp": -22.0, "jaw": 14.0}),
        # caiu sentado: as mãos batem atrás, cabeça balança
        (11, dict(sit, hp=-14.0, jaw=10.0, lean=-14.0, pel=V(0.0, 0.3, 0.13))),
        (16, dict(sit, hp=6.0, jaw=0.0)),
        (40, dict(sit, hp=8.0, hy=-12.0)),
        # rola para a frente, apoia um joelho e levanta
        (52, dict(kneel, lh=V(0.2, -0.36, 0.55), lfist=0.1, hp=10.0)),
        (62, {"pel": st + V(0, 0.0, -0.18), "lean": 20.0, "ppitch": 6.0, "lf": V(0.13, -0.18, ga), "rf": V(-0.12, 0.12, ga),
              "lfp": 0.0, "rfp": 0.0, "lh": V(0.16, -0.24, 0.72), "rh": V(-0.16, -0.12, 0.9), "hp": 4.0}),
        (70, {"lean": 6.0, "pel": st + V(0, 0.0, -0.04), "rh": V(-0.22, 0.12, 0.92), "lh": None, "ppitch": 0.0, "hy": 10.0}),
        (76, {"rh": V(-0.24, 0.18, 0.96), "hy": -6.0}),     # sacode a lama da roupa
        (82, {"rh": V(-0.24, 0.1, 0.9)}),
        (92, dict(base)),
    ])
    bake(rig, "slip_fall", t, step=1)


def stumble(rig):
    """No lugar (a cápsula segue para a frente devagar): o pé de trás engancha, o tronco despenca,
    as mãos vão à frente e um passo largo recupera."""
    base, st, ga = _st(rig)
    t = Keys(base, [
        (0, {"lean": 12.0, "rf": V(-0.12, 0.22, ga + 0.06), "lf": V(0.12, -0.2, ga)}),
        (4, {"lean": 30.0, "pel": st + V(0, -0.04, -0.1), "rf": V(-0.12, 0.42, ga + 0.14), "rfp": -30.0,
             "lf": V(0.12, -0.05, ga), "lh": V(0.24, -0.48, 1.0), "rh": V(-0.24, -0.46, 0.98), "lfist": 0.0,
             "rfist": 0.0, "hp": 14.0, "jaw": 8.0}),
        (9, {"lean": 26.0, "pel": st + V(0, -0.06, -0.17), "rf": V(-0.13, -0.42, ga + 0.05), "rfp": 10.0,
             "lf": V(0.12, 0.2, ga), "lh": V(0.3, -0.52, 0.86), "rh": V(-0.3, -0.5, 0.86), "hp": 6.0}),
        (14, {"lean": 12.0, "pel": st + V(0, -0.02, -0.09), "rf": V(-0.12, -0.18, ga), "rfp": 0.0,
              "lf": V(0.12, 0.08, ga + 0.07), "lh": V(0.3, -0.3, 1.0), "rh": V(-0.28, -0.3, 1.0), "jaw": 0.0}),
        (20, {"lean": 5.0, "pel": st + V(0, 0.0, -0.04), "lf": V(0.12, -0.1, ga), "lh": None, "rh": None, "hp": -2.0}),
        (28, dict(base)),
    ])
    bake(rig, "stumble", t, step=1)


def balance(rig):
    base, st, ga = _st(rig)
    t = Keys(base, [
        (0, {}),
        (4, {"proll": 7.0, "troll": -9.0, "pel": st + V(0.05, 0, -0.06), "lh": V(0.5, -0.06, 1.3), "rh": V(-0.46, -0.04, 1.18),
             "lfist": 0.0, "rfist": 0.0, "rf": V(-0.2, 0.04, ga + 0.06), "hp": 8.0}),
        (9, {"proll": -6.0, "troll": 7.0, "pel": st + V(-0.04, 0, -0.06), "lh": V(0.48, -0.1, 1.16), "rh": V(-0.5, -0.06, 1.32),
             "rf": V(-0.14, 0.04, ga), "lf": V(0.18, -0.06, ga + 0.05)}),
        (14, {"proll": 2.0, "troll": -2.0, "pel": st + V(0.01, 0, -0.04), "lh": V(0.36, -0.14, 1.1), "rh": V(-0.36, -0.14, 1.1),
              "lf": V(0.13, -0.04, ga)}),
        (22, dict(base)),
    ])
    bake(rig, "balance", t, step=1)


def ledge_drop(rig):
    base, st, ga = _st(rig)
    t = Keys(base, [
        (0, {}),
        # agacha na beirada, mãos à frente, olha para baixo
        (6, {"pel": st + V(0, 0.08, -0.34), "lean": 34.0, "ppitch": 10.0, "lf": V(0.15, -0.12, ga), "rf": V(-0.15, -0.06, ga),
             "lh": V(0.24, -0.4, 0.78), "rh": V(-0.24, -0.4, 0.78), "lfist": 0.1, "rfist": 0.1, "hp": 30.0}),
        # salta: estica, pernas encolhem no ar
        (11, {"pel": st + V(0, -0.1, -0.06), "lean": 10.0, "ppitch": 0.0, "lf": V(0.14, -0.2, ga + 0.24),
              "rf": V(-0.14, -0.08, ga + 0.3), "lh": V(0.36, -0.2, 1.18), "rh": V(-0.36, -0.2, 1.16), "hp": 16.0}),
        (16, {"pel": st + V(0, -0.12, -0.02), "lean": 6.0, "lf": V(0.13, -0.16, ga + 0.12), "rf": V(-0.13, -0.1, ga + 0.14),
              "hp": 10.0}),
        (20, {"pel": st + V(0, -0.12, -0.03), "lf": V(0.13, -0.14, ga + 0.06), "rf": V(-0.13, -0.08, ga + 0.08)}),
    ])
    bake(rig, "ledge_drop", t, step=1)


def step_up(rig):
    """No lugar (o jogo sobe a cápsula entre os quadros 5 e 15): o pé da frente vai para cima do
    degrau, o de trás fica embaixo e depois sobe."""
    base, st, ga = _st(rig)
    h = 0.34
    t = Keys(base, [
        (0, {"lean": 6.0}),
        (5, {"lean": 14.0, "pel": st + V(0, 0.02, -0.06), "rf": V(-0.12, -0.3, ga + h), "rfp": 6.0,
             "lh": V(0.2, -0.16, 0.98), "rh": V(-0.24, 0.12, 0.96), "hp": 16.0}),
        (10, {"lean": 18.0, "pel": st + V(0, -0.1, -0.08), "lf": V(0.12, 0.1, ga - h * 0.45), "lfp": -24.0,
              "rf": V(-0.12, -0.16, ga + h * 0.5), "rfp": 0.0, "lh": V(0.22, 0.1, 1.04), "rh": V(-0.2, -0.24, 1.02)}),
        (15, {"lean": 6.0, "pel": st + V(0, -0.02, -0.04), "lf": V(0.12, -0.1, ga + 0.06), "lfp": 0.0,
              "rf": V(-0.12, 0.0, ga), "lh": None, "rh": None, "hp": 2.0}),
        (18, dict(base)),
    ])
    bake(rig, "step_up", t, step=1)


def duck_under(rig):
    """No lugar: abaixa cabeça e tronco (a mão direita protege o rosto) enquanto passa."""
    base, st, ga = _st(rig)
    t = Keys(base, [
        (0, {}),
        (6, {"lean": 30.0, "pel": st + V(0, 0.06, -0.24), "ppitch": 6.0, "hp": 22.0, "rh": V(-0.12, -0.3, 1.36),
             "rfist": 0.1, "lf": V(0.12, -0.2, ga), "rf": V(-0.12, 0.14, ga)}),
        (16, {"lean": 32.0, "pel": st + V(0, 0.04, -0.26), "rf": V(-0.12, -0.2, ga), "lf": V(0.12, 0.16, ga)}),
        (24, {"lean": 14.0, "pel": st + V(0, 0.0, -0.12), "lf": V(0.12, -0.1, ga), "rh": None, "hp": 6.0}),
        (30, dict(base)),
    ])
    bake(rig, "duck_under", t, step=1)


# ---------------------------------------------------------------- medo e coragem

def _hands_up(lean=10.0):
    return {"lh": V(0.24, -0.06, 1.62), "rh": V(-0.24, -0.06, 1.62), "lfist": 0.0, "rfist": 0.0, "lean": lean}


def surrender(rig):
    base, st, ga = _st(rig)
    kneel = kneeling(rig)
    kneel.update({"lean": 8.0, "hp": 10.0, "ppitch": 0.0, "pel": V(0.0, 0.12, 0.5)})
    kneel.update(_hands_up(8.0))
    kneel["lh"] = V(0.24, 0.02, 1.15)
    kneel["rh"] = V(-0.24, 0.02, 1.15)
    t = Keys(base, [
        (0, {"rh": V(-0.24, -0.3, 1.0)}),
        # larga a arma: abre a mão direita para baixo e para o lado
        (6, {"rh": V(-0.34, -0.1, 0.72), "rfist": 0.0, "lean": 6.0, "hp": 16.0}),
        (12, dict(_hands_up(4.0), hp=-4.0, jaw=6.0, pel=st + V(0, 0.04, -0.04))),
        (20, dict(kneel, lh=V(0.26, 0.0, 1.3), rh=V(-0.26, 0.0, 1.3), lean=14.0, hp=18.0)),
        (30, dict(kneel)),
    ])
    bake(rig, "surrender", t, step=1)


def surrender_idle(rig):
    kneel = kneeling(rig)
    kneel.update({"lean": 8.0, "hp": 10.0, "ppitch": 0.0, "pel": V(0.0, 0.12, 0.5)})
    kneel.update(_hands_up(8.0))
    kneel["lh"] = V(0.24, 0.02, 1.15)
    kneel["rh"] = V(-0.24, 0.02, 1.15)
    frames = 96
    t = Keys(kneel, [(0, {}), (frames, {})])

    def extra(s, f):
        a = 2 * math.pi * f / frames
        tr = math.sin(f * 2.1) * 0.006         # tremendo
        s["lh"] = V(0.24 + tr, 0.02, 1.15 + 0.01 * math.sin(a))
        s["rh"] = V(-0.24 - tr, 0.02, 1.15 + 0.01 * math.sin(a + 0.5))
        s["hp"] = 10.0 + 12.0 * max(0.0, math.sin(a))          # olha o chão, levanta os olhos
        s["hy"] = 6.0 * math.sin(a * 0.5)
        s["lean"] = 8.0 + 1.5 * math.sin(a * 2.0)
    bake(rig, "surrender_idle", t, cyclic=True, step=3, extra=extra)


def call_help(rig):
    base, st, ga = _st(rig)
    t = Keys(base, [
        (0, {}),
        (6, {"lh": V(0.08, -0.16, 1.58), "lfist": 0.3, "rh": V(-0.42, -0.06, 1.85), "rfist": 0.0, "hp": -10.0,
             "hy": 30.0, "jaw": 16.0, "lean": -4.0, "tyaw": 14.0}),
        (12, {"rh": V(-0.2, -0.1, 1.92), "jaw": 18.0}),
        (18, {"rh": V(-0.46, -0.04, 1.82)}),
        (24, {"rh": V(-0.2, -0.1, 1.92), "hy": 20.0, "jaw": 12.0}),
        (30, {"rh": V(-0.44, -0.04, 1.84), "jaw": 16.0}),
        (40, dict(base)),
    ])
    bake(rig, "call_help", t, step=1)


def cower(rig):
    base, st, ga = _st(rig)
    pose = dict(base)
    pose.update({"pel": st + V(0, 0.12, -0.42), "lean": 40.0, "ppitch": 16.0, "hp": 30.0,
                 "lf": V(0.16, -0.14, ga), "rf": V(-0.16, -0.06, ga),
                 "lh": V(0.1, -0.22, 1.26), "rh": V(-0.1, -0.2, 1.3), "lfist": 0.3, "rfist": 0.3,
                 "lelbow": 70.0, "relbow": 70.0})
    frames = 60
    t = Keys(pose, [(0, {}), (frames, {})])

    def extra(s, f):
        tr = math.sin(f * 2.4) * 0.008
        s["lean"] = 40.0 + 2.0 * math.sin(2 * math.pi * f / frames)
        s["lh"] = V(0.1 + tr, -0.22, 1.26)
        s["rh"] = V(-0.1 - tr, -0.2, 1.3)
    bake(rig, "cower", t, cyclic=True, step=2, extra=extra)


def relief(rig):
    base, st, ga = _st(rig)
    t = Keys(base, [
        (0, {}),
        (10, {"lean": -4.0, "hp": -12.0, "shl": 4.0, "shr": 4.0, "jaw": 6.0, "rh": V(-0.06, -0.2, 1.3), "rfist": 0.0}),
        (24, {"lean": 10.0, "hp": 14.0, "shl": -5.0, "shr": -5.0, "jaw": 2.0, "pel": st + V(0, 0.02, -0.05)}),
        (36, {"lean": 6.0, "hp": 6.0, "shl": -2.0, "shr": -2.0}),
        (46, dict(base)),
    ])
    bake(rig, "relief", t, step=1)


def taunt_desperate(rig):
    base, st, ga = _st(rig)
    t = Keys(base, [
        (0, {"lh": V(0.22, -0.3, 1.1), "rh": V(-0.22, -0.32, 1.05)}),
        (7, {"lh": V(0.56, -0.12, 1.3), "rh": V(-0.56, -0.1, 1.32), "lfist": 0.8, "rfist": 0.9, "lean": -6.0,
             "hp": -12.0, "jaw": 16.0, "pel": st + V(0, 0.04, -0.03)}),
        (13, {"lh": V(0.08, -0.24, 1.3), "lfist": 1.0, "lean": 4.0, "jaw": 10.0}),     # bate no peito
        (17, {"lh": V(0.3, -0.2, 1.3)}),
        (21, {"lh": V(0.08, -0.24, 1.3), "jaw": 14.0}),
        (30, dict(base, lh=V(0.22, -0.3, 1.1), rh=V(-0.22, -0.32, 1.05), lean=10.0, pel=st + V(0, 0, -0.08))),
    ])
    bake(rig, "taunt_desperate", t, step=1)


def create_all(rig):
    for fn in (run_stop, pivot_turn, slip_recover, slip_fall, stumble, balance, ledge_drop, step_up, duck_under,
               surrender, surrender_idle, call_help, cower, relief, taunt_desperate):
        fn(rig)

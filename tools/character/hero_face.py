"""Expressões do rosto (formas / blend shapes) feitas dos alvos anatômicos do MakeHuman (CC0).

O jogo mistura estas formas em tempo real (scripts/player/face_expressions.gd):
  blink        piscar (as pálpebras fecham sobre o olho)
  smile        sorriso (cantos da boca sobem, bochechas sobem, olhos apertam um pouco)
  frown        cara fechada / raiva (sobrancelhas descem e se juntam, boca desce)
  pain         dor (sobrancelhas sobem no meio, olhos apertam, lábio de cima sobe, boca estica)
  effort       esforço (golpe, correr, levantar peso: olhos apertados, sobrancelha baixa, lábios esticados)
  cold         frio (ombros já encolhem na animação; aqui o rosto franze e a boca aperta)
  brows_up     surpresa / atenção (sobrancelhas sobem)
Tudo simétrico (pares esquerda/direita com o mesmo peso), menos as piscadas de um olho só.
"""
import numpy as np

EXPRESSIONS = {
    "blink": [("eyes/l-eye-height1-decr.target", 1.5), ("eyes/r-eye-height1-decr.target", 1.5),
              ("eyes/l-eye-height2-decr.target", 1.6), ("eyes/r-eye-height2-decr.target", 1.6),
              ("eyes/l-eye-height3-decr.target", 1.2), ("eyes/r-eye-height3-decr.target", 1.2),
              ("eyes/l-eye-eyefold-down.target", 0.8), ("eyes/r-eye-eyefold-down.target", 0.8)],
    "smile": [("mouth/mouth-angles-up.target", 1.0), ("mouth/mouth-scale-horiz-incr.target", 0.35),
              ("mouth/mouth-laugh-lines-in.target", 0.7), ("mouth/mouth-dimples-in.target", 0.4),
              ("cheek/l-cheek-trans-up.target", 0.5), ("cheek/r-cheek-trans-up.target", 0.5),
              ("cheek/l-cheek-volume-incr.target", 0.25), ("cheek/r-cheek-volume-incr.target", 0.25),
              ("eyes/l-eye-height2-decr.target", 0.35), ("eyes/r-eye-height2-decr.target", 0.35),
              ("eyes/l-eye-bag-height-incr.target", 0.4), ("eyes/r-eye-bag-height-incr.target", 0.4)],
    "frown": [("eyebrows/eyebrows-trans-down.target", 0.9), ("eyebrows/eyebrows-angle-down.target", 0.9),
              ("eyebrows/eyebrows-trans-forward.target", 0.4), ("mouth/mouth-angles-down.target", 0.7),
              ("eyes/l-eye-height2-decr.target", 0.3), ("eyes/r-eye-height2-decr.target", 0.3),
              ("mouth/mouth-lowerlip-middle-up.target", 0.4)],
    "pain": [("eyebrows/eyebrows-angle-up.target", 1.0), ("eyebrows/eyebrows-trans-down.target", 0.3),
             ("eyes/l-eye-height1-decr.target", 0.6), ("eyes/r-eye-height1-decr.target", 0.6),
             ("eyes/l-eye-height2-decr.target", 0.7), ("eyes/r-eye-height2-decr.target", 0.7),
             ("mouth/mouth-angles-down.target", 0.6), ("mouth/mouth-scale-horiz-incr.target", 0.5),
             ("mouth/mouth-upperlip-middle-up.target", 0.7), ("mouth/mouth-lowerlip-middle-down.target", 0.5),
             ("mouth/mouth-laugh-lines-in.target", 0.6)],
    "effort": [("eyebrows/eyebrows-trans-down.target", 0.7), ("eyebrows/eyebrows-angle-down.target", 0.5),
               ("eyes/l-eye-height2-decr.target", 0.6), ("eyes/r-eye-height2-decr.target", 0.6),
               ("eyes/l-eye-height1-decr.target", 0.4), ("eyes/r-eye-height1-decr.target", 0.4),
               ("mouth/mouth-scale-horiz-incr.target", 0.6), ("mouth/mouth-upperlip-volume-decr.target", 0.5),
               ("mouth/mouth-lowerlip-volume-decr.target", 0.5), ("mouth/mouth-laugh-lines-in.target", 0.5)],
    "cold": [("eyebrows/eyebrows-angle-up.target", 0.4), ("eyebrows/eyebrows-trans-down.target", 0.3),
             ("eyes/l-eye-height2-decr.target", 0.45), ("eyes/r-eye-height2-decr.target", 0.45),
             ("mouth/mouth-scale-horiz-decr.target", 0.4), ("mouth/mouth-upperlip-volume-decr.target", 0.4),
             ("mouth/mouth-lowerlip-volume-decr.target", 0.4)],
    "brows_up": [("eyebrows/eyebrows-trans-up.target", 0.9), ("eyebrows/eyebrows-angle-up.target", 0.3),
                 ("eyes/l-eye-height2-incr.target", 0.3), ("eyes/r-eye-height2-incr.target", 0.3)],
}


def expression_fields(base, target_deltas):
    """Campos de deslocamento (por vértice da malha base) de cada expressão."""
    return {k: target_deltas(base, spec) for k, spec in EXPRESSIONS.items()}


def add_expressions(meshes, transfer, base, target_deltas, add_keys, only=None):
    """Põe as expressões nas malhas que ficam no rosto (corpo, gorro, cabelo, barba)."""
    fields = expression_fields(base, target_deltas)
    total = 0
    for ob in meshes:
        if only and ob.name not in only:
            continue
        total += add_keys(ob, transfer, fields)
    return total

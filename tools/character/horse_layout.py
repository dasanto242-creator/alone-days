"""Medidas do CAVALO (metros, eixos do Blender: +Y frente, +Z cima, +X direita).

Cavalo de sela de porte médio (~1,60 m na cernelha, ~2,4 m do focinho à garupa).
Usado por build_horse.py (modelo + animações), pelas animações do cavaleiro
(survivor_anims.py / combat_anims.py) e por scripts/mounts/horse.gd.
"""

# Linha central do corpo: (y, z, meia-largura, meia-altura, expoente da seção, fator da barriga)
# da raiz da cauda até a ponta do focinho
CENTER = [
    (-0.92, 1.4, 0.06, 0.07, 2.0, 1.0),
    (-0.86, 1.42, 0.2, 0.22, 2.3, 1.0),
    (-0.7, 1.43, 0.28, 0.33, 2.4, 1.05),
    (-0.45, 1.4, 0.31, 0.37, 2.4, 1.08),
    (-0.15, 1.34, 0.33, 0.41, 2.3, 1.16),
    (0.15, 1.32, 0.34, 0.42, 2.3, 1.17),
    (0.45, 1.34, 0.31, 0.41, 2.3, 1.12),
    (0.68, 1.38, 0.25, 0.37, 2.2, 1.04),
    (0.86, 1.43, 0.2, 0.31, 2.1, 1.0),
    (0.99, 1.55, 0.155, 0.25, 2.1, 1.0),
    (1.1, 1.72, 0.12, 0.2, 2.1, 1.0),
    (1.2, 1.88, 0.095, 0.155, 2.1, 1.0),
    (1.28, 2.0, 0.085, 0.12, 2.2, 1.0),
    (1.36, 2.05, 0.1, 0.12, 2.4, 1.0),
    (1.43, 1.96, 0.105, 0.115, 2.5, 1.0),
    (1.5, 1.83, 0.085, 0.095, 2.4, 1.0),
    (1.57, 1.71, 0.068, 0.075, 2.3, 1.0),
    (1.62, 1.62, 0.06, 0.06, 2.2, 1.0),
    (1.645, 1.58, 0.045, 0.045, 2.1, 1.0),
    (1.655, 1.565, 0.01, 0.01, 2.0, 1.0),
]

# Esqueleto (lado direito; espelhar X para o esquerdo)
ROOT = (0.0, -0.5, 1.42)           # quadril
SPINE = [(0.0, -0.5, 1.42), (0.0, 0.0, 1.43), (0.0, 0.5, 1.5)]          # spine1, spine2 (sela)
CHEST = (0.0, 0.86, 1.48)
NECK = [(0.0, 0.86, 1.48), (0.0, 1.03, 1.68), (0.0, 1.17, 1.88), (0.0, 1.3, 2.02)]
HEAD_TAIL = (0.0, 1.62, 1.58)
EAR = (0.06, 1.33, 2.12)
TAIL = [(0.0, -0.9, 1.42), (0.0, -1.0, 1.3), (0.0, -1.07, 1.12), (0.0, -1.1, 0.92), (0.0, -1.1, 0.72)]
# Perna da frente: escápula (topo), ombro, cotovelo, joelho (carpo), boleto, casco (chão)
FRONT = [(0.12, 0.72, 1.6), (0.19, 0.92, 1.24), (0.18, 0.74, 0.98), (0.17, 0.78, 0.52), (0.17, 0.78, 0.2),
         (0.17, 0.84, 0.0)]
# Perna de trás: quadril, joelho (soldra), jarrete, boleto, casco
HIND = [(0.21, -0.6, 1.3), (0.23, -0.36, 0.9), (0.2, -0.72, 0.56), (0.19, -0.7, 0.2), (0.19, -0.65, 0.0)]

# Sela e montaria
SADDLE_Y = (0.12, 0.62)
SEAT = (0.0, 0.33, 1.78)            # assento do cavaleiro (superfície da sela)
STIRRUP_X = 0.34
STIRRUP = (0.42, 0.98)              # (y, z) do estribo
HORN = (0.0, 0.6, 1.9)              # pito da sela
SEAT_BONE = "spine2"
MOUNT_SPOT = (-0.9, 0.32, 0.0)      # onde o jogador fica para montar (lado esquerdo)

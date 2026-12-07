"""Medidas do CERVO em tamanho real (metros, eixos do Blender: +Y frente, +Z cima, +X direita).

Cervo-vermelho jovem / gamo: ~1,0 m na cernelha, pernas longas e finas, pescoço comprido que
sobe inclinado, cabeça pequena em cunha com orelhas grandes abertas para os lados, rabinho curto.
Mesmos nomes de horse_layout.py (o esqueleto e as animações são os mesmos), mais as medidas
próprias da espécie (raio das pernas, olho, orelha, galhada, cores).
"""

# (y, z, meia-largura, meia-altura, expoente da seção, fator da barriga) da cauda ao focinho
CENTER = [
    (-0.62, 0.97, 0.035, 0.04, 2.0, 1.0),
    (-0.58, 0.96, 0.11, 0.13, 2.3, 1.0),
    (-0.48, 0.93, 0.15, 0.19, 2.4, 1.0),
    (-0.32, 0.88, 0.165, 0.215, 2.4, 1.03),
    (-0.12, 0.85, 0.17, 0.225, 2.3, 1.08),
    (0.08, 0.85, 0.17, 0.235, 2.3, 1.08),
    (0.26, 0.87, 0.16, 0.235, 2.3, 1.04),
    (0.4, 0.92, 0.13, 0.21, 2.2, 1.0),
    (0.5, 0.99, 0.1, 0.16, 2.1, 1.0),
    (0.58, 1.1, 0.074, 0.105, 2.1, 1.0),
    (0.65, 1.22, 0.062, 0.084, 2.1, 1.0),
    (0.71, 1.32, 0.058, 0.074, 2.1, 1.0),
    (0.77, 1.41, 0.062, 0.072, 2.2, 1.0),
    (0.83, 1.445, 0.068, 0.072, 2.3, 1.0),
    (0.89, 1.425, 0.058, 0.06, 2.3, 1.0),
    (0.96, 1.375, 0.044, 0.046, 2.2, 1.0),
    (1.02, 1.325, 0.032, 0.034, 2.1, 1.0),
    (1.06, 1.295, 0.025, 0.026, 2.1, 1.0),
    (1.08, 1.285, 0.008, 0.008, 2.0, 1.0),
]

ROOT = (0.0, -0.36, 0.9)
SPINE = [(0.0, -0.36, 0.9), (0.0, 0.0, 0.88), (0.0, 0.3, 0.91)]
CHEST = (0.0, 0.48, 0.97)
NECK = [(0.0, 0.48, 0.97), (0.0, 0.58, 1.12), (0.0, 0.67, 1.27), (0.0, 0.76, 1.4)]
HEAD_TAIL = (0.0, 1.08, 1.285)
EAR = (0.05, 0.79, 1.49)
TAIL = [(0.0, -0.6, 0.97), (0.0, -0.65, 0.94), (0.0, -0.69, 0.89), (0.0, -0.71, 0.84), (0.0, -0.72, 0.79)]
FRONT = [(0.075, 0.38, 1.0), (0.11, 0.48, 0.76), (0.11, 0.38, 0.6), (0.1, 0.42, 0.3), (0.1, 0.42, 0.085),
         (0.1, 0.45, 0.0)]
HIND = [(0.12, -0.42, 0.86), (0.13, -0.27, 0.6), (0.11, -0.52, 0.37), (0.11, -0.5, 0.085), (0.11, -0.47, 0.0)]

# próprias da espécie
S = 0.63                                   # escala das passadas em relação ao cavalo
FRONT_R = (0.06, 0.07, 0.05, 0.034, 0.022, 0.019, 0.018)
HIND_R = (0.1, 0.1, 0.068, 0.042, 0.026, 0.02, 0.018)
THIGH = [(0.07, -0.5, 0.92), (0.12, -0.4, 0.78), (0.13, -0.3, 0.62)]
THIGH_R = (0.09, 0.09, 0.05)
HOOF_R = (0.022, 0.03)
HOOF_H = 0.05
PAW = False
EYE = (0.06, 0.875, 1.452)
EYE_R = 0.017
EAR_SIZE = (0.16, 0.05, 0.62)              # comprimento, largura, abertura para o lado
NECK_PITCH = 0.0
HEAD_PITCH = 0.0
GRAZE_PITCH = -112.0
ANTLER_BASE = (0.04, 0.81, 1.5)
ANTLER_K = 0.85
TAIL_LEN = 0.17
COAT = {"muzzle_y": 1.055, "ear_z": 1.6, "leg_z": -1.0, "rump_y": -0.5}

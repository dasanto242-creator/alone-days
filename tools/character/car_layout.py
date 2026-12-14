"""Medidas da CAMINHONETE (picape cabine simples com caçamba) compartilhadas entre o modelo
(build_truck.py), as animações do motorista e do cooler (survivor_anims.py) e o jogo
(scripts/vehicles/truck.gd lê os marcadores do modelo). Tudo em metros, no referencial do
VEÍCULO no Blender: +Y = frente, +Z = cima, -X = lado esquerdo (motorista). Origem no chão, no
centro entre os eixos.

O personagem sentado tem a origem em SEAT. Nas animações (referencial da armadura: -Y frente,
+X esquerda do personagem) um ponto do veículo vira:  anim = (-(cx - sx), -(cy - sy), cz - sz).
"""

LENGTH, WIDTH, HEIGHT = 5.1, 1.86, 1.84
WHEELBASE, TRACK = 3.05, 1.58
WHEEL_RADIUS, WHEEL_WIDTH = 0.39, 0.27
AXLE_FRONT, AXLE_REAR = 1.55, -1.5

FLOOR = 0.74                             # assoalho da cabine
STEP_Z = 0.42                            # estribo lateral (degrau para subir na cabine)
SEAT = (-0.42, -0.12, 0.57)              # origem do personagem sentado (abaixo do quadril)
STEER_CENTER = (-0.42, 0.3, 1.42)        # centro do volante
STEER_RADIUS = 0.19
STEER_TILT_DEG = 58.0                    # coluna inclinada
DOOR_HINGE = (-0.93, 0.86)               # (x, y) da dobradiça da porta do motorista
DOOR_REAR_Y = -0.6
DOOR_Z = (0.66, 1.8)
DOOR_OPEN_DEG = 66.0
HANDLE_OUT = (-0.96, -0.46, 1.2)         # maçaneta externa (porta fechada)
EXIT = (-1.32, -0.5, 0.0)                # onde o personagem fica em pé ao lado da porta
ROOF_GRAB = (-0.76, 1.78)                # (x, z) onde a mão esquerda apoia ao entrar (alça do teto)

# Caçamba
BED_Y = (-2.5, -0.8)                     # de trás para frente
BED_FLOOR = 0.86
BED_TOP = 1.32
BED_HALF_W = 0.74                        # meia-largura por dentro
TAILGATE_HINGE = (-2.53, 0.84)           # (y, z) da dobradiça da tampa (embaixo, eixo X)
TAILGATE_H = 0.46
TAILGATE_OPEN_DEG = 92.0
COOLER_SLOT = (0.34, -2.02)              # (x, y) onde o cooler fica na caçamba (sobre o assoalho)
REAR_STAND = (0.0, -3.05, 0.0)           # onde o personagem fica atrás da caçamba (pôr/tirar)

# Capô
HOOD_HINGE = (0.98, 1.2)                 # (y, z) da dobradiça (perto do para-brisa)
HOOD_OPEN_DEG = 60.0

# Quadros (30 fps) da animação de entrar: porta abre e fecha nestes intervalos.
# A de sair é a mesma tocada de trás para frente.
ENTER_FRAMES = 60
DOOR_OPEN_F = (3, 12)
DOOR_CLOSE_F = (44, 52)

# Compatibilidade (nomes antigos do carro)
TRUNK_HINGE = (TAILGATE_HINGE[0], TAILGATE_HINGE[1])


def to_anim(p):
    sx, sy, sz = SEAT
    return (-(p[0] - sx), -(p[1] - sy), p[2] - sz)


def door_angle(frame):
    """Ângulo de abertura da porta (graus) em cada quadro da animação de entrar."""
    a0, a1 = DOOR_OPEN_F
    c0, c1 = DOOR_CLOSE_F

    def s(t):
        t = min(max(t, 0.0), 1.0)
        return t * t * (3 - 2 * t)
    if frame <= a1:
        return DOOR_OPEN_DEG * s((frame - a0) / (a1 - a0))
    return DOOR_OPEN_DEG * (1 - s((frame - c0) / (c1 - c0)))

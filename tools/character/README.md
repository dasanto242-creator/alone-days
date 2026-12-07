# Personagens 3D (Blender)

O sobrevivente é **gerado por código no Blender** a partir da malha humana base do
[MakeHuman](https://github.com/makehumancommunity/makehuman) (pasta `makehuman/data`),
liberada como **CC0 (domínio público)**. Roupas, mochila, texturas e animações são
criadas pelos scripts desta pasta — todo o resultado pertence ao projeto.

## Gerar de novo
```bash
# 1. Blender como módulo Python (precisa de Python 3.11)
python3.11 -m venv ~/blender-venv && ~/blender-venv/bin/pip install bpy numpy pillow
# 2. Dados base do MakeHuman (CC0)
git clone --depth 1 https://github.com/makehumancommunity/makehuman /tmp/mh
# 3. Gerar
~/blender-venv/bin/python tools/character/build_survivor.py /tmp/mh/makehuman/data assets/models/survivor/survivor.glb
```

## Arquivos
- `mh_base.py` — lê malha, alvos de forma, esqueleto e pesos do MakeHuman.
- `build_survivor.py` — corpo, esqueleto de jogo (67 ossos), roupas geradas sobre o corpo, botas, gorro, mochila, olhos, otimização (~22 mil triângulos) e exportação GLB.
- `hero_detail.py` — só do protagonista: mechas de cabelo em cartões (textura de fios), faixas
  (cinto, tiras das botas), fivelas, bolsa, braçadeiras; pesos copiados do corpo.
- `hero_face.py` — expressões do rosto (piscar, sorriso, cenho, dor, esforço, frio, sobrancelhas)
  como formas (blend shapes) a partir dos alvos do MakeHuman; usado no protagonista e nos moradores.
- `preview_anims.py` — prévia rápida de animações em imagens (sem exportar).
- `survivor_materials.py` — pele, sobrancelhas, lábios, barba e tecidos procedurais, "assados" em texturas.
- `survivor_anims.py` — animações por código com cinemática inversa nas pernas:
  idle, walk, run, sprint, crouch_idle, crouch_walk, jump, death.

- `build_weapons.py` — taco, chave grifo, pistola e munição (GLB em `assets/models/weapons/`) e seus ícones:
  `~/blender-venv/bin/python tools/character/build_weapons.py assets/models/weapons assets/icons/items`

Para mudar a aparência: ajuste `BODY_TARGETS` (forma do corpo) e as cores em `GARMENTS`/`SKIN`.

- `life_anims.py` — gestos do dia a dia (sentar, beber, comer, cama, frio...) e os do acampamento,
  caça e masmorras: `kneel_work`, `kneel_inspect`, `hammer_stake`, `pull_lever`, `examine_object`,
  `brush_horse`, `push_heavy`, `sit_ground`, e os de esfolar e assar: `skin_cut`, `skin_pull`,
  `carve_meat`, `skewer_meat`, `roast_stick`, `spit_turn`.
- `build_horse.py` — cavalo; `VARIANT=boar` gera o javali (presas, crina eriçada, pelo escuro,
  cabeça baixa) no mesmo esqueleto:
  `VARIANT=boar ~/blender-venv/bin/python tools/character/build_horse.py assets/models/boar/boar.glb`

- `deer_layout.py`, `wolf_layout.py`, `boar_layout.py` — anatomia de cada bicho em tamanho real
  (mesmos ossos do cavalo, passadas na escala `S`); `build_horse.py` usa o layout da variante.
- `preview_animal.py` — prévia de um bicho (perfil e 3/4, parado e correndo):
  `~/blender-venv/bin/python tools/character/preview_animal.py assets/models/deer/deer.glb /tmp/cervo.png idle,gallop`
- Pesca e mapa: `fish_idle`, `fish_reel`, `fish_cast`, `fish_catch`, `map_open`, `map_read` (life_anims.py).

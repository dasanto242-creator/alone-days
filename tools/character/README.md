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

## Monstros das masmorras (`build_monster.py`)

Monta o monstro peça por peça sobre o esqueleto de um modelo-base, com texturas próprias pintadas
por código (numpy/PIL, embutidas no .glb). Cada vértice fica preso a um osso (peso 1), então o
monstro herda todas as animações do modelo-base.

```bash
cd /tmp
VARIANT=skeleton ~/blender-venv/bin/python ~/alone-days/tools/character/build_monster.py \
    ~/alone-days/assets/models/bandit/bandit.glb ~/alone-days/assets/models/monsters/skeleton.glb
VARIANT=golem    ~/blender-venv/bin/python ~/alone-days/tools/character/build_monster.py \
    ~/alone-days/assets/models/bandit/bandit.glb ~/alone-days/assets/models/monsters/golem.glb
VARIANT=crawler  ~/blender-venv/bin/python ~/alone-days/tools/character/build_monster.py \
    ~/alone-days/assets/models/wolf/wolf.glb ~/alone-days/assets/models/monsters/crawler.glb
```

- `skeleton`: guerreiro morto-vivo (crânio com órbitas e brasas azuis, costelas, vértebras,
  rádio/ulna, falanges; elmo e ombreira enferrujados, cinto e trapo). Usa os 123 golpes do bandido.
- `golem`: guardião de pedra (superelipsoides tortos com musgo, veios de runa laranja na textura
  de emissão, cristais acesos nos ombros e costas, olhos em fenda).
- `crawler`: fera das profundezas sobre o esqueleto do lobo (carapaça de placas de quitina,
  espinhos, cauda com ferrão, mandíbulas, seis olhos vermelhos).

Depois de gerar: `~/godot/godot --headless --path . --import` e `python3 tools/fix_texture_imports.py`.
Sons dos monstros: `python3 tools/audio/make_monster_sounds.py`.

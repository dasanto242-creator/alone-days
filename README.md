# ALONE DAYS

Jogo de ação e sobrevivência medieval em mundo aberto para Android, em terceira pessoa, feito no Godot 4
(mapa de 2 km com vilas, cidade murada, lojas, cavernas e baús; espada, escudo, arco e flecha, bandidos, cavalos, rio e dragão;
reputação e crimes, acampamento de viagem, caça com rastros e lendários, cinco masmorras com enigmas e chefes).

## Abrir e jogar no PC
1. Baixe o **Godot 4.7.2 (versão padrão, não a .NET)** em godotengine.org. Não precisa instalar: é só descompactar e abrir.
2. No Godot: **Importar** → escolha o arquivo `project.godot` desta pasta.
3. Aperte **F5** (ou o botão ▶) para jogar.

Controles no PC (o mouse imita o dedo):
- **Arrastar no lado esquerdo** da tela: joystick · **arrastar no lado direito**: câmera
- Clicar nos botões redondos: Pular, Agachar, Correr, Interagir
- Teclado: **W A S D** mover · **Shift** correr rápido · **C** agachar · **Espaço** pular / pular obstáculo / escalar · **E** interagir (Pegar, Beber, Comer, Montar, Comprar, Conversar, Abrir baú, Entrar/Sair da caverna) · **G** Guardar · **Tab/I** inventário · **Q** sacar/guardar a espada · **1–4** barra de armas · **F** atacar (segure: golpe forte) · **V** defender (no tempo certo: aparar) · **Alt** esquivar · **T** travar alvo · **Z** mirar com o arco · **H** chamar o cavalo · Cavalo: **WASD** guia, **Shift** galopar, **Espaço** empinar · Dragão: **E** montar/desmontar, **Espaço** voar/bater asas, **C** pousar, **R** rugir, **WASD** guiar

## APK automático (GitHub)
Cada envio para o GitHub roda os testes e gera o APK sozinho:
https://github.com/dasanto242-creator/alone-days/releases/download/latest-apk/AloneDays.apk

## Gerar o APK no próprio PC (opcional)
Só precisa fazer a preparação uma vez:
1. Instale o **Android Studio** (developer.android.com/studio) e abra-o uma vez para baixar o Android SDK.
2. No Godot: **Editor → Configurações do Editor → Exportar → Android**: aponte "Android SDK Path" para a pasta do SDK
   (normalmente `C:\Users\<você>\AppData\Local\Android\Sdk`). O Java (JDK 17) vem junto com o Android Studio
   (`C:\Program Files\Android\Android Studio\jbr`).
3. No Godot: **Editor → Gerenciar Modelos de Exportação → Baixar e Instalar**.
4. **Projeto → Exportar → Android → Exportar Projeto** → salve `AloneDays.apk`.
5. Copie o APK para o celular e instale (permita "instalar apps de fontes desconhecidas").

Atalho: com o celular ligado no cabo USB e a **Depuração USB** ativada, aparece um ícone de Android no canto superior direito do Godot que instala e abre o jogo direto no celular.

## Arquitetura
- `scripts/core/` — autoloads globais: **Events** (barramento de sinais), **GameSettings** (qualidade, FPS, sensibilidade, vibração).
- `scripts/input/` — controles touch. Joystick e botões acionam as **mesmas ações** do teclado (InputMap), então o personagem não sabe de onde vem a entrada. **TouchInput** acumula a rotação da câmera.
- `scripts/player/` — **PlayerController** (movimento), **CameraRig** (câmera TPS com SpringArm3D, colisão e modo interior), **PlaceholderAnimator** (animação provisória).
- `scripts/survival/` — **SurvivalStats**: vida, fome, sede, stamina e como se afetam.
- `scripts/items/` — **ItemData** (definição, em `data/items/*.tres`), **Inventory** e **ItemStack** (classes puras, serializáveis).
- `scripts/ui/` — HUD de sobrevivência, inventário, avisos e tela de morte.
- `scripts/world/` — objetos do mundo. Objetos interativos implementam `get_interaction_prompt()`, `get_interaction_name()` e `interact(actor)`.

Para criar um item novo: duplique um arquivo em `data/items/`, mude os valores e adicione-o em `data/item_catalog.tres`.
- `scenes/` — cenas do jogo. `tools/` — ferramentas de desenvolvimento (não vão para o APK).

Camadas de física: 1 world · 2 player · 3 interactable · 4 trigger · 5 inimigos · 6 montarias · 7 moradores.
- `scripts/combat/` — **MeleeCombat** (golpes, defesa, aparar, esquiva, travar alvo). `scripts/ai/` — **Bandit**, **BanditCamp**. `scripts/mounts/` — **Horse**.

## Ferramentas (desenvolvimento)
```
godot --headless --path . res://tools/smoke_test.tscn    # testes automáticos
godot --path . res://tools/map_shots.tscn    # capturas das vilas, cidade, caverna, loja e mapa
godot --path . res://tools/water_shots.tscn  # capturas da água (ondas, flecha na água, margens)
godot --path . res://tools/world_shots.tscn  # capturas dos biomas, clima, noite, lugares escondidos e caravana
godot --path . res://tools/perf_probe.tscn -- 0  # perfil: anda pelo mapa e lista os quadros lentos e a causa
godot --path . res://tools/face_shots.tscn  # fileira de moradores para conferir a variedade de rostos
godot --path . res://tools/anim_shots.tscn -- [ik=0] [sword=calm|guard]  # andar/correr de lado e de frente, várias fases do passo
godot --path . res://tools/light_probe.tscn -- <qualidade> [configs]  # mede o brilho com a câmera do jogo olhando do céu ao chão
godot --path . res://tools/life_shots.tscn  # sentar à mesa, beber, comer, levantar, deitar na cama (fotos de cada fase)
godot --path . res://tools/snow_shots.tscn -- 1  # Alvaneve na neve e o jogador parado no frio/chuva/calor
godot --path . res://tools/hero_shots.tscn -- 1  # protagonista: expressões do rosto, cabelo, cinto, botas, animações, noite
ANIMS=rub_hands,idle_cold ~/blender-venv/bin/python tools/character/preview_anims.py /tmp/prev  # prévia de animação
godot --path . res://tools/interior_probe.tscn -- 0 rua_dia,taverna_dia,taverna_noite ae,lights  # luz, chuva e custo dentro da taverna
godot --path . res://tools/tavern_shots.tscn -- 1  # taverna de Valdoria: garçom atendendo, cardápio, servir, comer, quartos, casa de família
godot --headless --path . res://tools/menu_flow_test.tscn   # menu → novo jogo → salvar → menu → continuar
godot --path . --rendering-driver vulkan --resolution 1920x1080 res://tools/menu_shot.tscn   # arte do menu (assets/ui/menu_bg.jpg)
godot --path . res://tools/systems_shots.tscn -- 1  # javalis, rastros, lendário, acampamento de dia e de noite, salas das masmorras e chefe (ONLY=x: só masmorras; ONLY=esfolar: esfolar e assar)
python3 tools/audio/make_hunt_sounds.py   # faca, couro rasgando, carne caindo, gordura chiando
python3 tools/audio/make_life_sounds.py   # sons da taverna, casa e corpo (moedas, servir, cadeira, latido, ronco...)
godot --path . res://tools/build_scenes.tscn  # regera as cenas (mundo em tools/world_gen.gd, vilas/cavernas em tools/world_places.gd) (sobrescreve edições manuais!). Rodar COM tela/GPU
                                             # (sem --headless): no modo headless o Godot não salva as posições da grama e das árvores
```

Status e pendências: ver `STATUS.md`.

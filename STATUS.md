# ALONE DAYS — Status do desenvolvimento

**Engine:** Godot 4.7.2 (versão padrão, GDScript) · Renderizador Mobile (Vulkan, com fallback OpenGL) · Android ARM64 · Terceira pessoa

## Etapa 1 — Protótipo jogável

| # | Tarefa | Status |
|---|---|---|
| 1.1 | Projeto Godot + configurações Android (paisagem, ARM64, vibração, imersivo) | ✅ Concluído |
| 1.2 | Estrutura de pastas e arquitetura (autoloads Events / GameSettings / TouchInput) | ✅ Concluído |
| 1.3 | Primeiro APK rodando no celular | ✅ Build automático no GitHub (Releases) |
| 1.4 | Perfis gráficos Baixo/Médio/Alto + limite 30/45/60 FPS (salvos) | ✅ Concluído |
| 1.5 | Cenário de teste: casa com interior, porta, escada, caixotes, carro, árvores | ✅ Concluído |
| 1.6 | Personagem 3D + animações | ✅ Sobrevivente realista próprio (Blender, base CC0), 8 animações |
| 1.7 | Movimento: andar, correr, sprint, agachar, pular, girar | ✅ Concluído (testado) |
| 1.8 | Câmera TPS: órbita, limites, colisão com parede, ajuste em interiores | ✅ Concluído (testado) |
| 1.9 | Joystick flutuante + câmera por toque, multitoque | ✅ Concluído (testado) |
| 1.10 | Botões Pular / Agachar / Correr / Interagir + feedback visual e vibração | ✅ Concluído (vibração só testável no celular) |
| 1.11 | Interação: porta abre/fecha, botão aparece só perto | ✅ Concluído (testado) |
| 1.12 | APK da Etapa 1 + desempenho no aparelho | ✅ 40 FPS estáveis no celular do usuário |

## Etapa 2 — Sobrevivência

| # | Tarefa | Status |
|---|---|---|
| 2.1 | Vida, fome, sede, stamina (0–100) com interação entre eles | ✅ Concluído (testado) |
| 2.2 | Correr gasta mais comida/água; sprint e pulo gastam stamina; exaustão | ✅ Concluído (testado) |
| 2.3 | Fome/sede zeradas tiram vida; só recupera vida bem alimentado; com fome a stamina recupera devagar | ✅ Concluído (testado) |
| 2.4 | Itens como dados (`data/items/*.tres`): nome, descrição, ícone, categoria, peso, pilha, durabilidade, efeito | ✅ 7 itens |
| 2.5 | Inventário por peso, empilhamento, equipar mochila/jaqueta (aparecem no personagem) | ✅ Concluído (testado) |
| 2.6 | Coleta de itens no mundo + largar no chão | ✅ 10 itens espalhados no cenário |
| 2.7 | Tela de inventário por toque com ações contextuais (Comer, Beber, Usar, Equipar, Largar) | ✅ Concluído (testado) |
| 2.8 | HUD discreta (vida, fome, sede, stamina), avisos na tela, tela de morte | ✅ Concluído |

**Testes automáticos:** `tools/smoke_test.tscn` — 227 verificações, 227 aprovadas (rodam também no GitHub a cada build).

## Com problemas / limitações conhecidas
- Rosto ainda sem textura fotográfica (pele procedural); cabelo raspado pintado sob o gorro.
- Escadas usam rampa invisível de colisão (técnica comum; sobe sem travar). Escalar obstáculos fica para depois.
- Temperatura, sangramento e doenças ficam para uma etapa seguinte (a estrutura de atributos já comporta).
- Ainda sem salvamento: fechar o jogo reinicia a partida.

## Armas (antecipado da Etapa 6)
| Item | Status |
|---|---|
| Modelos 3D próprios: taco de beisebol, chave grifo, pistola 9 mm, caixa de munição, coldre | ✅ |
| Ao pegar: arma branca vai para as costas (sobre a mochila se houver), pistola para o coldre da coxa | ✅ |
| Botão "Arma" alterna mãos livres → arma branca → pistola | ✅ |
| Golpe com as duas mãos: gasta stamina, desgasta a arma, acerta o que estiver à frente | ✅ |
| Pistola: mira no centro da tela, coice, clarão, marca de tiro, carregador de 15, recarga com munição da mochila | ✅ |
| Alvos de treino: placa de tiro e boneco de pancada | ✅ |
| Dano em infectados | ⏳ Etapa 3 (as armas já usam `apply_damage`) |
| Sons de disparo/golpe | ⏳ Etapa 5 |

## Ajustes de 25/11
- Casa: a porta abria para fora e a colisão dela não acompanhava o giro — corrigido (entra andando).
- Personagem sobe degraus de até 30 cm sozinho (calçadas, soleiras); calçadas adicionadas na estrada.
- Animações direcionais: andar/correr de lado e de costas (com arma em mãos o corpo encara a câmera;
  de lado é 72% e de costas ~60% da velocidade). No sprint a arma abaixa e o corpo vira para onde corre.
- Empunhadura da arma branca: duas mãos no cabo com punhos fechados (direção da arma prioritária,
  torção do antebraço sem deslocar o punho, dedos dobrando para a palma).
- Otimização: FPS automático (60 se o aparelho sustenta, senão 30 com ritmo regular), árvores em
  MultiMesh, materiais compartilhados, clarão/marcas de tiro reaproveitados, sombras desligadas em
  peças pequenas, camiseta não é desenhada sob a jaqueta.

## Ajustes de 25/11 (2) — braços, ações, física e primeiro zumbi
- Braços na caminhada viraram pêndulos com atraso: o braço é arrastado pelo ombro, o cotovelo dobra
  mais no avanço e a mão relaxada cruza um pouco à frente. Agachado: braços à frente para equilíbrio.
- Novas animações de corpo inteiro: beber (leva a garrafa à boca e inclina a cabeça), comer (mordidas)
  e pegar do chão (agacha, alcança, levanta). O item aparece na mão; o personagem não anda durante a
  ação e a arma volta para a mão no fim. Ao pegar, ele dá um passo curto até o item.
- Colisão: cápsula do corpo mais justa (raio 0,28 m), não atravessa zumbis.
- Itens no chão agora têm física (RigidBody): caem, repousam em cima do que estiver embaixo, não
  atravessam paredes ao serem largados e são empurrados de leve ao esbarrar.
- **Zumbi** (Etapa 3 adiantada): modelo próprio (corpo magro, pele pálida, roupa rasgada e suja,
  sangue na boca e na roupa, olhos opacos), andar lento mancando e torto, idle balançando, ataque,
  reação a golpe e morte.
  - IA: Idle, Patrol, Suspicious, Investigate, Alert, Chase, Attack, Search (+ Stagger, Dead).
  - Sentidos: visão em cone com linha de visada (agachado é visto mais tarde e de mais perto) e
    audição (passos: agachado 1,5 m, andando 4 m, correndo 9 m, sprint 16 m; tiro 45 m).
  - Combate nos dois sentidos: armas causam dano (tiro na cabeça = triplo), zumbi agarra e morde
    (14 de dano, tela pisca vermelho, vibração, empurrão).
  - Desempenho: decisões em intervalos que crescem com a distância; longe (>85 m) fica congelado e
    invisível. Máximo de 3 vivos no cenário de teste; corpos somem e novos nascem longe do jogador.

## Ajustes de 25/11 (3) — parkour, machado, barra de armas, sons
- Parkour com o botão Pular de frente para um obstáculo: muro baixo e fino (0,4–1,3 m) = salto
  apoiando a mão; borda alta ou bloco (0,9–2,1 m) com espaço em cima = escalada (agarra, empurra,
  sobe o joelho). O corpo segue a trajetória das animações, ajustada à altura e espessura reais.
- Marca de tiro não fica mais flutuando: zumbi só sangra; objetos que se movem levam a marca junto.
- Machado (modelo e ícone próprios): arma branca forte que vai nas costas e corta árvores.
- Bosque com 6 árvores cortáveis: cada machadada treme a árvore, solta lascas e aprofunda o corte;
  no 5º golpe ela estala, tomba acelerando, quica, afunda e some (fica o toco). Cresce de novo em 5 min.
  Taco e grifo só batem (aviso "Precisa de um machado").
- Barra de armas no centro, embaixo: até 4 armas (corpo + mochila), toque empunha/guarda e troca a
  arma da mochila com a do corpo; mostra munição e estado. Substitui o botão "Arma".
- Consumíveis no chão: **Pegar** (fica na mão) ou **Guardar** (direto na mochila). Com o item na
  mão: **Beber/Comer/Usar** ou **Guardar**.
- Sons próprios gerados por síntese (sem licença de terceiros): passos (grama e piso duro), tiro,
  recarga, sem munição, golpe no ar, impacto, machadada, árvore estalando e caindo, gemidos,
  ataque, dor e morte do zumbi, dor e esforço do jogador, aterrissagem, comer, beber, pegar,
  mochila, porta e vento ambiente em loop. Gerador: `tools/audio/make_sounds.py`.

## Ajustes de 25/11 (4) — movimentação realista
- Comer/beber: o braço agora sobe por fora com o cotovelo para baixo (não cruza mais o corpo) e o
  gargalo/alimento aponta para a boca; segurar item usa a mesma pose natural.
- Agachado em todas as direções (frente, trás, lados) com mistura suave e pés sem deslizar.
- Andar mirando (arma em mãos): joelhos dobrados, passos curtos e "rolados", quase sem sobe-e-desce,
  20% mais lento; trotar mirando é contido. Atirar andando/correndo/pulando é menos preciso e a mira
  abre na tela; parado e agachado é o mais firme.
- Pulo: parado agacha antes do impulso; correndo impulsiona numa perna só; no ar, queda longa usa
  pose de queda (braços abertos); aterrissagem leve dobra os joelhos; acima de 2,2 m é pesada
  (agacha e apoia a mão, perde o embalo); acima de 3,2 m machuca.
- Corpo inclina para dentro das curvas e para frente/trás ao acelerar e frear.
- Escaladas por altura (Pular de frente):
  - 0,4–1,3 m fino: salto apoiando a mão;
  - 0,5–1,0 m largo: sobe apoiando as mãos e um pé;
  - 1,0–1,7 m: agarra a borda, empurra e sobe o joelho;
  - 1,7–2,5 m: pula, agarra com os braços esticados, fica pendurado se esforçando (pés raspando
    na parede, ombros tremendo), puxa, passa os cotovelos, engancha a perna e sobe — 2,6 s e 30 de
    fôlego (sem fôlego não sobe).
- Área de treino no cenário: bloco de 0,8 m e muro de 2,2 m perto da plataforma.

## Ajustes de 26/11 — escalada sem atravessar parede e carro
- Escaladas e saltos não entram mais nas paredes: pés apoiados 12 cm antes da face (só a ponta
  toca), joelhos para o lado quando o pé está na parede, perna de trás arrastada com o joelho
  para trás no salto, pé sobe acima da quina antes de pisar em cima. Começar colado na parede
  também funciona (a distância é ajustada aos poucos até o contato). Teste automático mede cada
  junta do esqueleto contra a colisão (`tools/clip_check.gd` e smoke test).
- Carro (hatch próprio, modelado por código: carroceria, vidros, porta do motorista que abre,
  volante, bancos, painel, rodas):
  - Física própria por roda (mola, amortecedor, barra estabilizadora, aderência com círculo de
    atrito: derrapa no limite), tração dianteira, curva de torque, câmbio automático de 5 marchas,
    ré segurando o freio parado, freio de mão travando a traseira, direção suave e menos sensível
    em alta, sobe meio-fio sem "decolar", atropela zumbis, sons de motor (rotação), pneu e batida.
  - Entrar: vai até a porta, abre, entra de lado e fecha; sentado com as mãos no volante, que
    acompanham o giro. Sair: só parado (abre, sai e fecha). Câmera segue atrás do carro.
  - Controles: Acelerar, Freio/Ré e Freio de mão; o joystick vira o volante (e também
    acelera/freia). Teclado: setas/WASD, Espaço = freio de mão, E = entrar/sair.

## Ajustes de 26/11 (2) — corrida, mira, porta-malas, lenha e fogueira
- Corrida e sprint refeitas: pé sobe por trás numa curva suave (calcanhar perto do glúteo no
  sprint), joelho vem à frente, pisa sob o corpo; braços dobrados ~90°, punhos semifechados,
  balançam de trás para frente perto do tronco (cruzam só um pouco a linha do peito), cotovelo
  abre e fecha com o balanço; ombros e tronco contra-giram com as pernas.
- Mirar com a pistola (botão **Mirar** / tecla **Z**): arma nas duas mãos na linha dos olhos,
  câmera aproxima por cima do ombro (zoom), sensibilidade menor, anda devagar, tiro bem mais
  preciso e disparo próprio mirando. Sai sozinho ao correr, recarregar, guardar a arma ou
  entrar no carro.
- Porta-malas: atrás do carro aparece **Abrir porta-malas**; o personagem abre a tampa (anima a
  tampa até 82°), e abre a tela Mochila ⇄ Porta-malas (30 kg): toque num item para passar de um
  lado para o outro (ou 1 por vez). **Fechar** baixa a tampa.
- Árvore derrubada solta 3 lenhas no chão. Com 3 lenhas, no inventário: **Fazer fogueira** — o
  personagem se ajoelha, monta as toras em pirâmide dentro de um círculo de pedras e acende.
- Fogo: chamas animadas (textura própria quadro a quadro, aditiva), núcleo brilhante, faíscas
  com turbulência, fumaça que sobe e se espalha, brasas pulsando, luz laranja que tremula e
  mexe as sombras, distorção de calor no ar (gráfico Médio/Alto), som de fogo crepitando.
  Perto (3 m) recupera stamina e mostra "Calor da fogueira"; encostar no fogo queima
  (jogador e zumbis). Lenha dura ~2,5 min cada (máx. 10 min): **Adicionar lenha** / **Apagar**.

## Ajustes de 27/11 — gráficos realistas e dragão de montaria
- Cenário novo (tudo gerado por código, sem fotos nem modelos de terceiros):
  - terreno de 1 km x 1 km: a área de antes continua plana no meio; em volta, colinas e
    montanhas com rocha nas encostas e neve nos picos (colisão por mapa de altura);
  - floresta com ~800 pinheiros 3D (tronco com casca, galhos de agulhas que balançam no vento);
    de longe viram 2 cartões com a imagem do pinheiro (leve para o celular); ~400 pedras;
  - grama alta que balança (22 mil tufos, só desenhada perto do jogador);
  - texturas com relevo: grama, terra, rocha, neve, asfalto (com rachaduras e faixa
    amarela), concreto, reboco (descascado mostrando tijolo), madeira, telhas, casca;
  - céu com nuvens, sol com halo, névoa que azula as montanhas ao longe, curva de cor de
    cinema (AgX), sombras mais suaves;
  - casa com telhado de duas águas (telhas), empenas, janelas com moldura e vidro, batente,
    rodapé; o carro abandonado agora usa o modelo 3D do carro.
  - Qualidade gráfica: Baixo = sem grama e pinheiros 3D só até 40 m; Médio = metade da grama
    até 40 m, pinheiros 3D até 65 m; Alto = tudo, até 60 m / 100 m.
- Dragão (serpe de ~14 m, 16,6 m de envergadura; as asas são os braços, como morcegos):
  - modelo próprio no Blender: escamas no dorso, placas na barriga, membrana das asas com
    veias, chifres, espinhos, dentes, olhos âmbar, sela de couro com pito e cinta;
  - animações: deitado respirando, levantar/deitar, parado, andar em quatro apoios (pulsos
    das asas no chão), rugir (abre a boca), decolar (agacha, salta e bate forte), bater asas
    (descida rápida com tudo aberto, subida dobrando cotovelo e pulso), pairar, planar,
    curvas (cabeça e cauda acompanham), mergulho (asas meio fechadas) e pousar (freia com as
    asas, estica as patas, amortece e recolhe as asas);
  - voo físico: ganha velocidade mergulhando e perde subindo, arrasto, batidas de asa dão
    empuxo, abaixo da velocidade mínima perde sustentação, curva coordenada pela inclinação;
  - montar: chegue perto do ombro esquerdo do dragão deitado e toque **Montar** — o
    personagem pisa na asa dobrada, sobe, passa a perna e senta; o dragão se levanta.
    No chão: joystick anda/vira, **Voar** decola, **Rugir**, **Desmontar** (ele deita e você
    desce). No ar: joystick guia (cima sobe, baixo mergulha, lados fazem curva inclinando),
    segure **Bater asas** para ganhar velocidade/altura, **Pousar** (paira e pousa);
  - sons: batida de asa, vento que aumenta com a velocidade, rugido, passos pesados.

## Ajustes de 29/11 — conceito medieval de ação (estilo Crimson Desert)
O jogo virou fantasia medieval: sem carro, sem pistola e sem zumbis. Tudo o que já existia
(cenário, casa, parkour, fogueira, machado, sobrevivência, dragão) continua.
- **Espada e escudo** (modelos próprios): a espada fica na bainha, no quadril esquerdo, e o
  escudo redondo pintado nas costas. Ao empunhar, a mão direita cruza o corpo e saca a espada
  (a lâmina só sai da bainha quando a mão chega no cabo) e o escudo vai para o antebraço.
- **Combate corpo a corpo** (`scripts/combat/melee_combat.gd`):
  - Atacar: sequência de 4 golpes (diagonal, revés, vertical, estocada) no ritmo certo;
    segurar Atacar = golpe forte carregado (quebra a defesa).
  - Defender (segurar): escudo alto, anda de lado sem virar. Apertar Defender no instante do
    golpe inimigo = **aparar**: faíscas, o inimigo cambaleia e o próximo ataque vira
    contra-ataque (empurrão de escudo + estocada, dano triplo). Defesa gasta fôlego; sem
    fôlego a guarda quebra.
  - Esquivar: rolamento para o lado do joystick (invencível no meio) ou passo atrás.
  - Travar: corpo e câmera presos no inimigo, andar vira rodear.
  - O acerto segue o caminho real da lâmina a cada quadro (não uma esfera fixa); pausa curtinha
    no impacto, tremor de câmera, sangue, faíscas e sons próprios (espada, escudo, aparar).
  - 17 animações novas: guarda, defesa, 4 golpes, golpe forte, contra-ataque, aparar, defesa
    atingida, cambalear, levar golpe leve/forte, rolamento, passo atrás, sacar e guardar.
- **Bandidos** (`scripts/ai/bandit.gd`) no lugar dos zumbis: modelo próprio (gibão vermelho,
  capuz), mesmo esqueleto e golpes do jogador. Ficam no acampamento (fogueira, barracas),
  ouvem e veem, gritam e chamam os outros, sacam a espada, rodeiam a ~3 m, atacam em
  sequências de 1 a 3 golpes (o golpe forte tem brilho vermelho de aviso), defendem, às vezes
  aparam, recuam com passo atrás, cambaleiam quando você apara. Só dois atacam por vez.
  Golpe pelas costas sem ser visto = dano dobrado. Às vezes deixam comida/atadura.
- **Cavalos** (`scripts/mounts/horse.gd`, modelo próprio com sela, estribos, rédeas, crina e
  cauda): 3 soltos no campo (baio, negro e alazão), pastam e andam sozinhos.
  - Montar pelo lado esquerdo: pé no estribo, impulso, perna por cima da garupa, senta.
  - Joystick aponta para onde ir; leve = passo, todo = trote; **Galopar** = meio-galope,
    de novo = galope (gasta o fôlego do cavalo). Soltar freia (do galope ele derrapa).
  - Patas na velocidade certa (sem patinar), som dos cascos em cada batida do andamento, corpo
    acompanha a rampa e inclina na curva; o cavaleiro "posta" no trote, fica de pé nos estribos
    no galope e inclina junto. **Empinar** parado. **Cavalo** (assobio) chama o mais próximo.
- Itens viraram medievais (pão, carne seca, odre, maçã, atadura de linho, bolsa de viagem,
  gibão acolchoado); estrada de terra; carroça quebrada no lugar do carro; muros de pedra.
- Botões novos: Defender, Esquivar, Travar, Cavalo; a cavalo Correr vira Galopar e Pular vira
  Empinar.

## Ajustes de 29/11 (2) — desempenho, arco, rio, grama, mapa, vento do dragão
- **Desempenho no celular** (estava em ~10 FPS):
  - texturas de bandido, cavalo e dragão estavam SEM compressão (2048 px, ~20 MB cada na
    memória de vídeo): agora tudo comprimido (ETC2/ASTC) e limitado a 1024 px
    (`tools/fix_texture_imports.py`);
  - grama refeita em lâminas de verdade, sem transparência (a transparência por recorte era o
    que mais pesava na placa de vídeo), em pedaços de 12 m que só desenham perto;
  - terreno com versão leve no Baixo (3 leituras de textura, sem relevo);
  - sombras: árvores só projetam sombra no Alto; Baixo = sombra só bem perto (16 m);
  - brilho (glow), ajuste de cor e distorção de calor da fogueira só no Alto/Médio;
  - resolução 3D automática: se o FPS cai abaixo de 26, a imagem 3D é desenhada um pouco
    menor (a interface continua nítida);
  - física a 30 passos/s no celular (interpolada), cavalos/bandidos/dragão longe da câmera
    param de calcular animação; no celular o jogo começa no gráfico Baixo.
- **Arco e flecha**: arco longo e aljava próprios. Guardado, o arco fica nas costas (na
  diagonal, por fora do escudo) e a aljava no quadril. **Mirar**: câmera sobre o ombro, a mão
  pega a flecha na aljava, encaixa e puxa a corda até o queixo (a corda estica de verdade);
  **Atirar** solta, a flecha voa com queda e crava na madeira/no inimigo (cabeça = dano dobrado,
  o escudo do bandido defende); a mão já busca a próxima. Mira em círculo no centro da tela.
- **Rio** que atravessa o mapa (passa ao sul do início, vira um remanso a leste): leito escavado
  no terreno, água com correnteza, espuma nas margens e som; **ponte de madeira** na estrada.
  Na margem aparece **Beber água**: o personagem ajoelha, pega água com as mãos em concha e
  leva à boca (dois goles). Dá para atravessar a pé (mais devagar, com som de água).
- **Grama nova** (lâminas curvadas, base escura e ponta clara, ondas de vento, afasta quando
  você passa), flores coloridas, arbustos, pássaros voando em bando, borboletas e cantos.
- **Minimapa** no canto superior esquerdo (gira com a câmera; mostra cavalos, dragão,
  acampamento e inimigos que viram você). Tocar abre o **mapa inteiro**.
- **Dragão**: ao decolar, pousar ou bater asas baixo, levanta poeira e a grama e as árvores em
  volta se curvam com o vento das asas. Encostando nas árvores elas envergam e voltam
  balançando; batida forte quebra o tronco e a árvore tomba com física (estalo e folhas).

## Ajustes de 30/11 — mapa de 2 km, vilas, cidade, lojas, cavernas e saque
- **Mapa 4x maior** (2 km x 2 km). O vale plano do começo continua no meio; em volta, colinas,
  **quatro maciços de montanha** com cristas e neve no alto e uma **cordilheira** fechando a
  borda. Florestas espalhadas pelo mapa todo (~6 300 pinheiros), arbustos e pedras. O rio agora
  corta o mapa inteiro. Câmera enxerga até 700 m (montanhas ao longe com névoa).
- **Estradas de terra** ligando o início às vilas e à cidade (acompanham o relevo); onde cruzam o
  rio, **ponte de madeira**.
- **Vilas** (Vila do Moinho, Pedra Funda) e a aldeia **Recanto**: praça de pedra com poço, casas
  enxaimel (reboco, vigas escuras, janelas com venezianas, telhado de telha ou palha, chaminé),
  ruas, **moinho de vento** com pás girando, campos de trigo cercados, carroças, barris, feno e
  placa com o nome na entrada.
- **Valdoria**, a cidade: **muralha** com ameias, quatro portões com torres, torres redondas nos
  cantos, ruas de pedra em cruz, praça com chafariz e feira, **igreja** com torre, **castelo**,
  ~60 casas de dois andares e **guardas** armados nos portões.
- **Moradores**: andam pela vila, param, olham para quem chega e **conversam** (dicas e boatos:
  baús nas cavernas, bandidos na estrada...). Cada um com roupa de uma cor. Só existem com o
  jogador perto (nascem a ~170 m) e não fazem sombra — custo baixo no celular.
- **Lojas** (bancas da feira com vendedor e placa): **Mercearia** (pão, carne seca, maçã, queijo,
  torta de carne, odre, atadura), **Alfaiate** (gibão, armadura de couro, cota de malha, bolsa) e
  **Armeiro** (espada, machado, escudo, arco, flechas em feixe de 10). Itens melhores só na cidade:
  **espada de aço**, **arco de guerra**, **escudo de ferro**, **cota de malha** (cidade cobra 15% a
  mais). Toque para comprar; toque no que é seu para **vender por 40%**.
- **Moedas**: começa com 25. Bandidos deixam bolsas de moedas; baús também têm.
- **Armadura**: couro segura 25% do dano dos golpes/flechas, cota de malha 42% (o gibão muda de
  cor/brilho no corpo). Escudo de ferro gasta menos fôlego ao defender.
- **Cavernas** (Gruta do Lobo, Caverna dos Cristais, Mina Abandonada, Toca do Urso), uma em cada
  maciço: boca de pedra na encosta com tochas. **Entrar na caverna** leva a um túnel escavado e
  sinuoso com três salões (estalagmites, tochas, um salão de **cristais azuis**), escuridão de
  verdade (o personagem acende uma luz), bandidos morando em duas delas e o **baú do tesouro** no
  fundo. O mundo lá de cima fica escondido enquanto você está dentro (não pesa).
- **Saque espalhado e difícil**: 33 baús com conteúdo sorteado (sempre o mesmo por baú) — comuns
  nas vilas e na mata, raros nas ruínas e acampamentos, **épicos** no fundo das cavernas (aço, cota
  de malha, arco de guerra, muitas moedas). 16 baús **escondidos na mata**, longe das estradas.
- **Ruínas** (Torre Velha, Ruínas do Vigia, Capela Esquecida, Forte Partido, Altar de Pedra) com
  baú e achados; dois **acampamentos de bandidos** novos com baú do que roubaram.
- **Mapa** redesenhado (1024 px): estradas, pontes, telhados das casas, muralha, campos e os
  **nomes** das vilas, cidade, ruínas e cavernas no mapa inteiro.

## Ajustes de 30/11 (2) — água realista
- **Superfície nova do rio**: ondulação de verdade (textura de normais gerada por código, duas
  escalas) que desce o rio com a velocidade de cada ponto — rápida no meio do canal, mansa nas
  beiradas e no remanso — sem esticar (duas fases que se revezam). Cor pela profundidade: no raso
  é transparente e mostra o leito; no fundo fica verde-escuro. De lado vira espelho (Fresnel), com
  brilho do sol nas cristas.
- **Margem natural** (não é só textura): a margem agora é irregular (enseadas e prainhas); a água
  encontra o terreno de verdade e ali aparece **espuma que vai e volta** (marolas lambendo a
  beira). O barranco tem faixa de **cascalho e lama**, **molhado** perto da água (escuro e
  brilhante) e o **leito** fica esverdeado com **luz dançando no fundo** (cáusticas).
- **Juncos e taboas** em manchas (alguns com o pé na água, balançam com o vento e abrem quando você
  passa), **seixos** nas prainhas, **pedras grandes** na margem e dentro d'água com **espuma** em
  volta e rastro rio abaixo, **vitórias-régias** (algumas com flor) no remanso.
- **Ondas de impacto**: andar no rio abre **círculos em volta das pernas** (mais fortes correndo,
  marolinhas parado), cada passo **espirra** gotas (correndo, um leque para a frente). Cavalos,
  bandidos e o dragão também fazem ondas; cavalo a galope espirra.
- **Flecha na água**: coluna d'água, gotas, **anel de espuma** que abre, "ploc" com bolha; a água
  freia a flecha, que **afunda devagar e crava no leito** (dá para ver pela água rasa).
- **Pular/cair no rio**: coroa d'água, névoa, ondas fortes e som de mergulho.
- **Saindo do rio**, o personagem fica **pingando** por alguns segundos.
- **Dragão voando baixo** sobre o rio arrepia a água e levanta borrifo.
- Tudo leve para o celular: a água não lê a tela nem a profundidade (a profundidade vem da
  malha), até 16 ondas ao mesmo tempo (8 no gráfico Baixo), partículas curtas.

## Ajustes de 04/12 (tarde) — bafo pela boca, posturas por clima, mapa maior e Alvaneve
- **Bafo no frio**: saía da testa e às vezes aparecia um quadrado preto (partículas ligando e
  desligando a cada respiração). Agora são nuvenzinhas macias feitas à mão (`BreathPuffs`), presas
  ao osso da cabeça na altura dos lábios (medido no modelo: 12 cm à frente, 2,5 cm abaixo da base
  do crânio), saindo na expiração, crescendo, subindo e indo com o vento. Moradores também (de perto).
- **Gestos refeitos** (`life_anims.py`, alvos presos ao corpo: boca, testa, ombros — antes eram
  pontos fixos que caíam dentro do peito): esfregar e soprar as mãos na frente da boca com os
  cotovelos para baixo; passar a palma na testa e sacudir a água; sacudir os braços.
- **Parado por clima** (camada de pose): tempo bom = só respiração natural (~14 por minuto, troca de
  peso lenta); frio = braços cruzados se abraçando, ombros encolhidos, tremendo, batendo o pé, de vez
  em quando esfrega e sopra as mãos; chuva = encolhido, cabeça baixa, olha para o céu às vezes;
  calor = protege os olhos do sol / se abana. Com arma na mão não entra.
- Nova prévia rápida de animação: `tools/character/preview_anims.py` (1 min, sem refazer o modelo).
- **Mapa maior**: 2048 → 2304 m de lado (cordilheira da borda mais para fora, rio e mar esticados).
- **Alvaneve, a vila da neve** (norte, planalto a ~46 m cercado de picos; estrada sobe da Torre
  Velha): neva quase sempre (nevasca às vezes), abaixo de zero de dia; chão e pinheiros com neve
  (global `snowland` nos shaders), pedras geladas, montes de neve, troncos caídos. Casas de pedra e
  enxaimel com base de pedra, neve grossa nos telhados e pingentes de gelo, neve encostada nas
  paredes, lenha empilhada; ruas de neve pisada com a neve tirada amontoada dos lados; poço
  congelado, braseiros na praça (esquentam), bonecos de neve, varais de peles, trenós, pinheiros.
  Taverna-hospedaria e casas de família como nas outras vilas. Moradores de capa de lã e gorro,
  ficam na rua com neve (só a nevasca recolhe), parados se abraçam de frio e soltam bafo.
- Testes: 354 ok (novos: Alvaneve, neve, moradores agasalhados, postura de frio, bafo na boca).

## Ajustes de 04/12 — chuva dentro de casa, luz do dia e FPS dentro das construções
Medido com a nova ferramenta `tools/interior_probe.tscn` (câmera do jogo dentro da taverna de
Valdoria, gráfico Baixo como no celular: foto, brilho médio, tempo de quadro, draw calls,
triângulos; e liga/desliga cidade, luzes, sombra, moradores, partículas, terreno).
- **Chuva atravessando o telhado**: as gotas nascem em volta da câmera. Agora param dentro de
  casa/taverna (zona interna, com contador para a escada entre os andares não "abrir o céu") e
  quando jogador e câmera estão debaixo de telhado. O som da chuva fica abafado lá dentro e o véu
  de neblina da tempestade some dentro de casa.
- **FPS dentro da taverna**: o problema era desenhar o mundo inteiro atrás das paredes — dentro
  da taverna iam ~530 mil triângulos (rua: ~190 mil), quase tudo floresta e terreno lá fora, mais
  os móveis da taverna que faziam parte da malha da cidade inteira. Agora: dentro de construção a
  câmera não desenha além de 55 m; móveis e objetos de dentro têm malha própria que só aparece de
  perto (38 m); a cidade é dividida em quadras de 70 m. Dentro da taverna: ~85 mil triângulos,
  ~350 draw calls (antes 484); quadro ~30% mais rápido nesta máquina.
- **Luz "bugando"/piscando**: no celular cada malha recebe no máximo 8 luzes; a cidade inteira era
  uma malha só com lampiões + lareira + fogão + velas (até 19) e o aparelho escolhia 8 ao acaso,
  trocando ao andar. Agora as luzes de dentro não iluminam a malha da cidade (camada própria),
  cada andar da taverna tem sua malha (≤ 7 luzes), só as velas perto do jogador e no mesmo andar
  acendem luz (acendem/apagam suave), lampiões somem suave de longe. O sol gira em passinhos
  (antes girava a cada quadro e as sombras "nadavam").
- **Dia escuro**: a exposição automática mirava escuro (alvo 0,15) e chegava a escurecer a rua
  20%. Alvo 0,3, nunca escurece a rua e clareia até +80% em lugar fechado, mais devagar (sem
  pulsar). Brilho médio da rua de dia 0,32 → 0,43; dentro da taverna de dia 0,22 → 0,28.

## Ajustes de 03/12 — mundo vivo: taverna com garçom, hospedaria, corpo e clima, rotinas
Conferido com `tools/life_shots.tscn` (sentar, beber, comer, levantar, deitar, levantar da cama,
com o mesmo código do jogo) e testes automáticos de ponta a ponta (garçom, pedido, quarto).
- **Animações novas** (geradas por código em `tools/character/life_anims.py`, mesma geometria do
  jogo): puxar a cadeira, dar o passo e sentar; chegar para a frente; sentado parado, recostado,
  conversando, jogando cartas, dormindo debruçado; beber (a mão PEGA a caneca da mesa, bebe e
  devolve no lugar) e comer de colher (mastigando); limpar a boca; levantar empurrando a cadeira
  de volta; sentar na beira da cama, subir as pernas e deitar; dormindo; levantar da cama;
  garçom anotando o pedido, servindo da jarra, carregando bandeja, pondo os pratos na mesa,
  passando pano; varrer, mexer panela, esquentar as mãos no fogo, esfregar as mãos de frio,
  limpar o suor/chuva da testa, sacudir a água, mãos nos joelhos depois de correr, acenar,
  gesticular conversando, brindar, rir, susto, tristeza, tocar alaúde, pendurar roupa, carregar
  caixa, proteger a cabeça da chuva. Nenhuma interação teletransporta: a animação começa e
  termina exatamente onde o personagem está em pé.
- **Taverna e hospedaria** (dois andares): salão com 3 mesas e 12 cadeiras de verdade, balcão,
  prateleiras, barris com torneira, cozinha com caldeirão fumegando, lareira, tapetes,
  tapeçarias, velas que queimam; escada para o andar de cima com corredor e 3 quartos.
  **Garçom** (`TavernService`): percebe quem senta, vai até a mesa, anota, mostra o cardápio
  (cerveja, hidromel, ensopado, torta, pão, queijo, água), cobra, vai ao fogão/balcão, enche a
  caneca, traz na bandeja e põe na mesa; depois recolhe a louça e limpa a mesa; varre de manhã e
  conversa com o taverneiro. **Fregueses** chegam no horário deles, puxam a cadeira, conversam,
  jogam cartas, bebem o que foi servido, riem, brindam, alguns dormem debruçados de madrugada e
  vão embora. Mais gente à noite. Menestrel com alaúde.
  **Hospedaria** (`InnService`): o hospedeiro aluga quarto simples (6), comum (12) ou suíte (25);
  dá a chave, a porta do quarto destranca, sobe a escada, deita na cama, escolhe quanto dormir
  (1, 3, 6 horas ou até de manhã) e levanta. Qualidade da cama muda a recuperação. Vale até o
  meio-dia. Quartos com móveis diferentes por nível (palha e banquinho; cama, mesa, cadeira, baú;
  dossel, lareira, armário, escrivaninha).
- **Casas de família com interior**: porta que abre, lareira com panela, mesa com 2 cadeiras,
  2 camas, prateleiras, baú. A família volta para casa às 19h, um cozinha, os dois jantam sentados
  à mesa (comida de verdade), às 21h vão dormir nas camas (roncam) e às 6h levantam e saem.
- **Corpo e clima** (`BodyCondition`): suor correndo no calor (manchas nas costas, peito e
  axilas, brilho na pele, gotinhas na testa), roupa encharcando de cima para baixo na chuva
  (gotas escorrendo, cabelo molhado), linha d'água no rio, seca devagar no abrigo e rápido perto
  do fogo; poeira nas pernas no deserto; neve nos ombros; respiração visível no frio; esfrega as
  mãos, esquenta as mãos perto do fogo, sacode a água ao sair da chuva, passa a mão na testa;
  cansado depois de correr: mãos nos joelhos. Temperatura por hora, altitude, deserto e clima;
  roupas aquecem (gibão, couro, cota, **capa de lã** nova). Frio recupera menos fôlego e machuca
  no extremo; calor dá mais sede.
- **Tecido e movimento secundário**: capa de lã com física de verdade (malha com molas, presa nos
  ombros, colide com costas, quadril e pernas, vento com rajadas, mais pesada molhada); bolsinha
  no cinto balançando com mola; cabelo comprido dos moradores balança com o vento; roupa no varal
  ondula com o vento.
- **Moradores**: nome, casa (porta) fixa, amigos (se cumprimentam com aceno e param para
  conversar, às vezes riem), compras na feira (conversa, paga, sai com a sacola), vendedor fecha
  a banca com lona no fim da tarde e abre de manhã, chuva forte: vão para casa com o pano na
  cabeça e saem pelas portas quando para; frio: vão para a fogueira esquentar as mãos; calor:
  limpam a testa; carregador anda com a caixa nos braços e mais devagar; quem varre a frente de
  casa de manhã, lavadeira no varal, carpinteiro consertando uma casa; reputação por vila
  (contratos cumpridos = mais simpatia; machucar morador = hostilidade e susto em quem viu).
- **Detalhes**: fumaça nas chaminés (um emissor por vila), cachorros na vila (farejam, descansam,
  seguem o jogador, latem para quem corre e à noite), vaga-lumes ao anoitecer e mosquitinhos de
  dia, velas diminuindo ao longo da noite e trocadas de manhã, vapor das panelas, cadeira
  arrastando, moedas, servir bebida, caneca e prato na mesa, ronco, risadas e brindes (sons
  novos, gerados por síntese em `tools/audio/make_life_sounds.py`).
- **Desempenho**: moradores com 3 níveis de detalhe (perto tudo; médio sem IK e sem olhar; longe
  animação a meia taxa; mais longe dormindo), capa sem física longe da câmera, velas só atualizam
  perto, fumaça/insetos em um emissor só, interiores com distância de visibilidade, malhas de
  objetos compartilhadas.
- **Ainda não feito**: gatos (não há modelo de felino), castelo/igreja/lojas/armazém com interior
  (só a taverna-hospedaria e as casas de família), animação facial além do queixo (não há ossos
  de sobrancelha), mancar de ferido, guarda-chuva (anacrônico; usam o pano na cabeça).

## Ajustes de 02/12 — pernas, braços, caminhada e luz ao olhar para baixo
Conferido com renders de lado/de frente de cada fase do passo (`tools/anim_shots.tscn`, com e sem
IK) e medindo o brilho com a câmera real do jogo (`tools/light_probe.tscn`).
- **Pernas tortas / joelho dobrando ao contrário (causa)**: o IK dos pés calculava o "polo" do
  joelho com a frente do esqueleto — mas o modelo fica girado 180° dentro do nó do personagem, então
  essa "frente" era as costas. O IK empurrava o joelho para trás/para o lado em todo passo (jogador e
  moradores). Agora o joelho dobra para onde a própria animação já dobra, nunca para trás; o IK só
  atua parado e andando (correndo o pé quase não fica no chão e a animação já está certa); o quadril
  desce no máximo 28 cm em degrau/ladeira (era 38).
- **Andar "agachado"**: o sobe-e-desce do quadril estava invertido — o corpo afundava no meio do
  apoio (joelhos dobrados) em vez de passar por cima da perna. Corrigido (andando: mais alto no meio
  do apoio; correndo: comprime no apoio), queda do quadril e balanço lateral menores.
- **Braços**: balanço andando menos aberto e sem cruzar a frente do corpo; correndo, cotovelo ~90° e
  mãos que não atravessam o peito.
- **Braço travado com a espada**: com a espada na mão o personagem ficava SEMPRE na guarda (os dois
  braços travados na frente do peito, até andando na cidade). Agora, sem perigo, a espada fica solta
  ao lado do corpo (pose nova `carry_sword`, só nos braços, com parte do balanço natural ao andar); a
  guarda volta sozinha com inimigo a até 14 m, alvo travado, defendendo, golpeando ou ao levar dano.
  Bandidos continuam sempre em guarda.
- **Tela escurecendo ao olhar para baixo (causa)**: medido o mesmo ponto do chão e o próprio
  personagem — a luz deles NÃO muda com a câmera (sombras, névoa, reflexos, céu: nada depende da
  direção). O que mudava era o enquadramento: o céu e a distância clara saem da tela e a média caía
  ~40%. Solução: adaptação do olho (exposição automática) bem contida — na câmera normal a imagem fica
  idêntica a antes; olhando o chão compensa até +30%, devagar. Queda agora ~20%, como o olho real.
  Sombras, névoa e qualidade não foram reduzidas.

## Ajustes de 01/12 — travadas, animação, rostos, deserto, cidades e missões
- **Travadas (causa encontrada e corrigida)**: medido com a nova ferramenta `tools/perf_probe.tscn`
  (percorre o mapa e anota os quadros lentos com o que pesou em cada um). Causas:
  - ao chegar perto de uma cidade, **todos os moradores eram criados no mesmo quadro** (~1 s parado);
  - manada de cervos, música nova e sons carregados do disco na hora (~0,3 s cada);
  - shaders de chuva/areia/raio/efeitos compilando no meio do jogo (~1–2 s);
  - o céu refazendo a luz ambiente inteira a cada mudança de clima/hora.
  Correções: fila de criação com orçamento de 3 ms por quadro (`Spawner`), carregamento em segundo
  plano de personagens, animais, carroça e sons (`Preloader`), tela "Preparando o mundo..." que
  desenha uma vez cada personagem e efeito para compilar os shaders na abertura, céu atualizado
  aos poucos. Moradores não varrem mais a lista de todos os moradores a cada quadro.
- **Terreno mais leve e sem buracos**: versões simplificadas automáticas para longe (LOD), "saia"
  nas bordas dos pedaços (sem frestas entre malhas de tamanhos diferentes), malha mais fina onde
  precisa (colisão e visual batem). Cenas grandes comprimidas: APK menor.
- **Deserto refeito**: dunas longas e arredondadas, ondinhas do vento só no relevo visual (chão liso
  para andar), tons de areia que mudam pelo campo, mesas de arenito com talude e camadas, textura que
  não estica nos paredões, sem capim verde na areia; passos com som de areia.
- **Animação**: pés plantados no chão (IK nas pernas: ladeira, escada, pedra), quadril que desce no
  pé mais baixo, tronco que inclina subindo/descendo ladeira, passinhos ao girar parado, troca
  andar/correr/disparar sem ficar piscando e com a velocidade das pernas acompanhando, cabeça que
  olha para onde a câmera olha.
- **Moradores**: desviam uns dos outros e de obstáculos, cada um anda no seu passo, dão passagem a
  quem vem correndo, recuam de arma na mão, olham para o jogador que chega perto, conversam em
  pares (viram um para o outro, balançam a cabeça).
- **Rostos diferentes de verdade**: o modelo do morador tem 22 formas tiradas dos alvos anatômicos
  do MakeHuman (formato do rosto, maçãs, nariz grande/pequeno/adunco/largo, lábios, queixo,
  sobrancelha, olhos, orelhas, idade, traços de origem, corpo pesado/magro). Cada morador mistura
  as formas a partir de uma semente (sempre o mesmo rosto), com tom de pele, cabelo (curto,
  comprido, careca), barba, bigode, cicatriz, gorro e altura coerentes com a região (costa, deserto,
  vilas, cidade) e a idade (grisalhos, rugas).
- **Cidade**: bairro nobre (sobrados de pedra perto do castelo) e bairro pobre (casinhas de tábua
  e palha com vielas), cocheira com cavalos e cavalariço, padaria com forno e padeiro, armazém com
  carregador levando mercadoria à feira, torres de vigia na muralha com guardas, sino da igreja.
- **Vida medieval**: festa à noite (fogueira, música, roda de dança), dia de feira (mercadores de
  fora), competição de arco e flecha (dá para participar), incêndio (ajude a apagar), briga de
  comerciantes (aparte), cavalo fugido (segure), menestrel na taverna.
- **Contratos** (quadro de avisos em cada vila): caçar lobos, bandido procurado, mercadorias
  roubadas, pessoa desaparecida, colheita, lugar esquecido. Objetivo no topo da tela e losango no
  mapa; recompensa no quadro.
- **Serviços**: dormir na hospedaria (até de manhã, vida cheia), ferreiro conserta equipamento,
  cocheira trata do cavalo.
- **Som**: passos em areia, neve, lama e madeira; eco dentro da taverna; carroça rangendo.
- **Cavalo da carroça e dos viajantes**: estava andando de costas; corrigido.
- **Limitações**: não há moradoras (o modelo é masculino; rosto/corpo variam muito, mas uma versão
  feminina precisa de roupas próprias); sem oclusão de visibilidade (occlusion culling) no celular;
  não testado num aparelho real depois destas mudanças.

## Ajustes de 30/11 (3) — mundo vivo (biomas, clima, dia/noite, vida e exploração)
- **Dia e noite**: um dia dura 24 minutos reais (relógio sob o minimapa). Nascer e pôr do sol
  alaranjados, noite com lua e estrelas; janelas acendem, **lampiões e tochas** nas ruas e portões
  acendem ao anoitecer (só as 6 luzes mais próximas são reais, o resto é brilho barato).
- **Clima por região**: limpo, nublado, chuva, tempestade (raios com clarão no céu e trovão
  atrasado), neblina, ventania e **tempestade de areia** (só no deserto). Chuva molha o chão
  (escuro e brilhante), a neve acumula nas montanhas, folhas voam no vento forte, névoa rasteira
  no pântano. O vento do clima mexe árvores e grama.
- **Biomas novos** sobre o mapa atual (nada foi apagado): **deserto** no sudeste com dunas, mesas
  e torres de pedra vermelha, ossadas e arbustos secos; **pântano** a oeste com poças, árvores
  mortas, troncos caídos e névoa; **costa** a leste com praia, falésias e **mar** (fundo demais
  para entrar); **lago** ao norte com **cachoeira** e riacho; **carvalhos** nas baixadas e trechos
  de **floresta densa**; **campinas** com capim alto em volta do jogador.
- **Vilas com cara própria**: Porto Sal (casas caiadas, cais, barcos, varal de peixe) e Oásis de
  Kharun (adobe, palmeiras, lago na praça). Casas de enxaimel, pedra, tábua ou ruína conforme o
  lugar. Toda vila tem **forja**, **taverna com interior** (balcão, mesas, lareira, loja de
  comida e hidromel), fogueira de cozinha, lenha e lampiões.
- **Moradores com rotina**: saem de casa de manhã, trabalham (ferreiro martela, lenhador corta,
  lavrador colhe, cozinheiro, pescador), passeiam e conversam, crianças brincam; à noite voltam
  para casa e só ficam guardas e quem está na taverna. Bancas fecham das 21h às 6h. Guardas
  enfrentam bandidos e lobos; os outros fogem.
- **Animais**: manadas de **cervos** que pastam e fogem (ouvem você correndo; agachado chega mais
  perto) e **alcateias de lobos** que caçam cervos e atacam à noite (raro: lobo branco). Dá para
  esfolar: carne de cervo, couro e pele de lobo (vendem nas lojas). Pássaros no chão levantam voo
  quando você passa, gaivotas na costa, peixes pulando.
- **Estradas vivas**: **caravanas** de mercador (carroça + escolta, dá para comprar) indo e vindo
  entre as vilas; cavaleiros viajantes. **Eventos aleatórios** sem repetir em seguida: emboscada
  à caravana (salvar dá recompensa), viajante ferido pedindo ajuda (com bandagem: moedas e uma
  dica de lugar escondido), patrulha, caçadores, guardas contra bandidos, acampamento de
  mercador ou de bandidos que some depois de um dia.
- **Exploração sem marcador**: lugares escondidos que só aparecem no mapa quando você os acha —
  Brejo Velho (aldeia abandonada), Templo Afundado (alavanca no altar abre **passagem secreta**
  para a cripta com baú), Castelo de Varn (chefe Varn, derrotá-lo dá moedas e espada de aço),
  Naufrágio do Gaivota, Ossada do Gigante e uma **caverna atrás da cachoeira**. **Bilhetes e
  esqueletos** contam o que aconteceu (toque para ler).
- **Pegadas** na lama, areia e neve; poeira dos cavalos; cair na água funda não machuca.
- **Som por região**: sapos e insetos no pântano, vento no deserto, mar e gaivotas na costa,
  cachoeira, coruja à noite, galo de manhã, mercado nas vilas de dia. **Música dinâmica**:
  explorar, vila, noite e combate, com pausas de silêncio.
- **Desempenho**: animais, caravanas e capim só existem perto do jogador (somem longe), luzes
  limitadas, mapas de água e bioma pré-calculados, mar com malha grossa longe da praia.
- **Simplificado / não feito**: só as tavernas têm interior; o combate entre moradores e bandidos
  é um duelo simples; neblina não é volumétrica de verdade (pesado demais para celular). Ainda não
  testado num celular de verdade com todos os sistemas juntos.

## Correções de 04/12 (tarde): bafo, botas e desempenho nas cidades
- **Bafo de verdade pequeno**: o Godot ignorava a escala das nuvenzinhas (faltava
  `billboard_keep_scale`), por isso cada baforada tinha 1 m em qualquer tamanho pedido. Agora
  nasce do tamanho de um punho e abre até ~1 palmo, saindo da boca.
- **Botas presas ao chão**: a malha nova das botas perdia os pesos ao trocar de objeto (ficavam
  no osso raiz, paradas no chão enquanto as pernas andavam). Pesos agora são copiados antes e o
  build falha se a bota ficar sem pesos.
- **Fumaça e chamas sem quadrados**: fumaça de chaminé/forno e fogo da fogueira com textura
  redonda; braseiros e fogões com chama macia (antes um prisma laranja chapado).
- **Desempenho nas cidades** (medido com `tools/perf_probe` andando por Alvaneve):
  - moradores eram o maior gasto (≈12 ms/quadro no PC): parados não calculam colisão; de 22 a
    42 m andam a cada 2 passos; longe de 42 m pensam a cada 2 passos e escolhem a animação a cada
    2 quadros → ≈7 ms. Longe de 22 m sem olhos (2 desenhos a menos) e sem sombra.
  - quadras da cidade: a sombra vem de uma cópia de uma superfície só com as peças grandes
    (antes a quadra inteira, com pingentes, janelas e chão, era desenhada de novo na sombra) e a
    malha ganhou níveis de detalhe (LOD). Pingentes de gelo com 3 triângulos (eram 30), montes de
    neve mais leves. Alvaneve: 322 mil → 210 mil triângulos, sombra do sol 130 mil → 63 mil.
- `tools/perf_probe` aceita `PERF_PATH="x,z;x,z"` (andar dentro de uma vila);
  `tools/perf_break` mostra o custo de cada parte da vila mais perto.

## Protagonista AAA e luz estável (04/12)
- **Rosto vivo**: 7 expressões no modelo (piscar, sorriso, cenho, dor, esforço, frio, sobrancelhas)
  feitas com alvos do MakeHuman (`tools/character/hero_face.py`) e misturadas no jogo
  (`scripts/player/face_expressions.gd`): pisca sozinho (às vezes duas vezes), careta de dor ao
  levar golpe, esforço ao atacar/correr/cansado, olhos apertados no frio e no sol forte, sorriso
  aquecendo na fogueira. Moradores também piscam e fazem expressões.
- **Pele 2048** com o rosto ocupando boa parte da textura: poros, rugas finas, vermelhidão,
  veias, barba rala e fios de sobrancelha pintados, sardas, cicatriz discreta, mapa de rugosidade
  (testa e nariz mais brilhantes). Olhos menos brancos e com brilho úmido.
- **Cabelo em mechas** (820 cartões com textura de fios, alpha recortado) penteado para trás,
  couro cabeludo pintado com linha do cabelo suave; balança com o vento e com o movimento,
  escurece molhado (`shaders/hair_cards.gdshader`). Sem gorro no protagonista.
- **Roupa em camadas**: gibão acolchoado com losangos grandes estufados e costura funda, cinto
  de couro com fivela de metal, bolsa no quadril, braçadeiras de couro, botas no formato do pé
  (refeitas em voxels: sem dedos aparecendo, sola chata, bico levemente erguido) com cano,
  duas tiras e fivelas. Cinto/bolsa/braçadeiras aparecem com o gibão. Pesos copiados do corpo
  (deformam junto com as animações existentes; nada foi trocado no esqueleto).
- Malha inteira do corpo no protagonista (~48 mil triângulos no total; LOD automático do Godot).
- **Bafo no frio**: nuvenzinhas pequenas e sutis (antes viravam bolas enormes), somem perto da
  câmera e **não saem dentro de construções** aquecidas (jogador e moradores).
- **Luz estável**: sem adaptação automática do olho (abaixar a câmera escurecia tudo e a imagem
  "pulsava"); exposição fixa mais clara de dia e reforço suave só quando o jogador entra numa
  construção. Capim do chão mais claro e sem manchas grandes que pareciam sombra de nuvem;
  contraste/saturação ligados em todos os perfis; névoa do amanhecer acompanha o céu.
- Garçom: se empacar num canto de mesa a um passo do destino, escorrega rente até lá.
- Ferramenta `tools/hero_shots.tscn` (rosto com cada expressão, corpo, cinto, botas, andando,
  correndo, golpe, esquiva, pulo, noite na taverna).
- Limites honestos: rosto ainda é a base MakeHuman (procedural, não escaneado); sem pele
  translúcida de verdade (SSS) no celular; cabelo em cartões, não fio a fio; tecido só a capa tem
  física; ainda não testado no celular.

## Menu, salvamento, pesca, casa de caça, mapa em 1ª pessoa, bichos novos (07/12)
- **Abertura sem a logo da Godot:** imagem própria com o título (assets/ui/splash.png, fonte
  Cinzel, licença OFL em assets/fonts).
- **Menu inicial** (`scenes/ui/main_menu.tscn`): arte do jogo ao fundo (herói pescando no lago ao
  entardecer, `tools/menu_shot.tscn`), Continuar (dia, hora, lugar e tempo jogado), Novo jogo
  (confirma antes de apagar), Configurações, Créditos, Sair. O mundo começa a carregar já no
  menu: ao tocar em jogar, abre em ~2 s.
- **Tela de carregamento** (`scripts/ui/loading_screen.gd`): título, barra, dicas; cobre a troca
  de cena, aplica o salvamento e o aquecimento de shaders e some.
- **Configurações** (menu e pausa): gráficos, limite de FPS, sensibilidade e inversão da câmera,
  vibração, volume geral e da música (barramento "Music"), painel de desempenho.
- **Pausa** (botão ao lado da mochila ou "voltar" do Android): Continuar, Salvar agora,
  Configurações, Menu inicial, Sair. Morte: "Voltar ao último salvamento" ou Menu inicial.
- **Salvamento automático** (`scripts/core/save_game.gd`, user://save.dat): jogador, bolsa e
  roupas, arma e flecha, hora/dia/clima, reputação/títulos/feitos, contrato, lendários, recordes
  de pesca, masmorras (portas, alavancas, armadilhas, enigmas, chefes), lugares descobertos,
  baús, acampamento montado. A cada minuto e ao descobrir, acordar, entregar contrato, derrubar
  chefe/lendário, sair de caverna, comprar/vender e ao fechar o app. Em caverna guarda a entrada.
- **Bichos com anatomia própria** (`tools/character/{deer,wolf,boar}_layout.py`): cervo de pescoço
  longo, pernas finas, orelhas grandes e rabinho branco; lobo de peito fundo, focinho comprido,
  orelhas em pé, rufo e rabo peludo, patas com almofadas; javali de tronco de barril, cabeça em
  cunha com disco no focinho, presas e crina. Tamanho real, mesmas animações (passadas na escala).
- **Pesca** (`scripts/world/fishing.gd`): vara e minhocas; lançar (animação), boia na água,
  beliscos, "Fisgar!", briga com tensão da linha ("Puxar" segurando; linha arrebenta), mostra o
  peixe na mão. Rio: truta, salmão; lago/brejo: carpa, perca, lúcio; mar: robalo, cavala.
  Amanhecer/entardecer/chuva e isca: mordem mais. Lendário Bagre-Rei no Lago do Norte. Peixe
  assado na fogueira. Quatro animações novas.
- **Casa de caça** (banca na praça de Valdoria): paga 85% pelos despojos de caça e pesca (lojas
  comuns: 40%) e o valor cheio pelos lendários (peles 520–650, Bagre-Rei 480); vende o mapa de
  caça, vara, iscas, flechas, laços, arco de chifre.
- **Mapa de caça em primeira pessoa** (`scripts/world/hunting_map.gd`): tira da cintura, abre
  com as duas mãos e a câmera vai para os olhos; o pergaminho mostra terrenos de caça, lugares e
  horários dos lendários (e "abatido"), pontos de pesca, a casa de caça e "você está aqui".
  Aproximar/Afastar, Guardar. Com o mapa na bolsa, o mapa do mundo e o minimapa mostram isso.
- **Terrenos de caça** (`scripts/world/hunting_grounds.gd`): 5 áreas com mais bichos da espécie,
  chamados ao longe (berro de cervo, uivo, coruja, pica-pau), revoada de pássaros ao fazer
  barulho, mirante de madeira (sobe e vê os bichos marcados no minimapa), saleiro, cocho,
  carcaça velha e trilha de bichos.
- **Minimapa**: maior, moldura com N/L/S/O, nome do lugar, vê mais longe a cavalo, escurece à
  noite, vilas/cavernas/ruínas, terrenos de caça, acampamento, distância até o objetivo.
- Testes: `tools/menu_flow_test.tscn` (menu → novo jogo → salvar → menu → continuar) e 55 novos
  no smoke test.

## Esfolar e assar com animação; bichos de frente (07/12)
- **Bichos corriam de ré:** o modelo (esqueleto do cavalo) olha para -Z e o código virava o +Z
  para onde ia. Corrigido em `Animal._face`; teste mede a cabeça na frente do movimento.
- **Esfolar por etapas** (`scripts/world/skinning.gd`): chega do lado da barriga e se ajoelha,
  tira a faca; abre o couro em cortes longos (sangue no chão); arranca o couro puxando com as duas
  mãos enquanto a carne vermelha com veios de gordura aparece; o couro fica estendido no chão;
  corta a carne em pedaços (cada golpe, um pedaço cai), separa ossos e troféus; guarda a faca e
  recolhe carne, couro e ossos (três vezes "pegar do chão"). Mexer o direcional ou levar golpe
  interrompe: o bicho fica com "Continuar esfolando". A carcaça esfolada some depois de 90 s.
- **Assar no espeto de mão** (`scripts/world/fire_roast.gd`) em qualquer fogueira acesa (a de
  lenha, a do acampamento): "Assar carne" na fogueira. Agacha na beira, pega o graveto, a carne
  crua vai da mão para o espeto, segura sobre as chamas girando; a carne muda de cor, a gordura
  pinga chiando (faíscas, fumaça, som). "Tirar do fogo": crua volta para a bolsa, mal passada /
  no ponto / bem passada viram o assado, queimada vira "Carne queimada" (queima sozinha se
  esquecer). Depois: "Comer agora" ou "Guardar na bolsa".
- No acampamento, o espeto grande do tripé agora tem a animação de girar a manivela.
- Animações novas: `skin_cut`, `skin_pull`, `carve_meat`, `skewer_meat`, `roast_stick`,
  `spit_turn`. Faca e espeto seguem as mãos (o espeto mira o fogo). Sons novos: faca, couro
  rasgando, carne caindo, gordura chiando (`tools/audio/make_hunt_sounds.py`).
- Botão "Como acampar" / "Como assar" / "Como armar o laço" na mochila (passo a passo).
- Teleporte curto ladeira abaixo não conta mais como "queda feia".

## Reputação, acampamento, caça e masmorras (04/12)
Quatro sistemas ligados entre si, reaproveitando o que já existia (moradores, guardas, lojas, mural
de contratos, eventos do mundo, cavernas, baús, arco, sobrevivência, cama e animações).

**Reputação e consequências** (`scripts/core/reputation.gd`, autoload `Reputation`)
- Honra por vila/região e por facção (Coroa, Ordem dos Monges, Guilda dos Mercadores, povo das
  vilas, bandidos). Feitos contados: bandidos e chefes vencidos, caravanas defendidas, contratos,
  caçadas, lendários, ruínas, crimes.
- Títulos ganhos: Herói, Guerreiro, Mercenário, Aventureiro, Caçador, Protetor de vilarejos,
  Caçador de recompensas, Criminoso, Assassino, Inimigo da Coroa/dos bandidos.
- Moradores cumprimentam (aceno) e falam do título; com medo, fogem; lojas dão desconto ou cobram
  mais e se recusam a vender a quem tem fama ruim; nobre manda carta convidando para missões
  especiais (expedições às ruínas); bandidos reconhecem o caçador de recompensas e os inimigos.
- Crimes: furto em loja ("Roubar"), agressão, ataque a guarda, assassinato e invasão de casa.
  Testemunhas precisam ver (linha de visão, para onde olham); de noite, agachado e de longe veem
  mas não reconhecem o rosto. Corpos achados geram investigação. Recompensa por vila.
- Guardas procuram o procurado, vão até ele e dão voz de prisão: pagar a multa (o roubado é
  devolvido), ir para a cadeia (dias passam, itens roubados confiscados), resistir (guardas
  atacam) ou fugir. Com recompensa alta aparecem caçadores de recompensa na estrada.
- Boatos dos moradores (`scripts/core/rumors.gd`) apontam ruínas e lendários; com honra alta o
  lugar aparece no mapa.

**Acampamento de viagem** (`scripts/world/travel_camp.gd`, item "Kit de acampamento")
- Usar o kit: procura chão plano e livre e monta por etapas, com animação: abre a trouxa,
  bate estacas, a lona sobe, monta a roda de pedras, acende o fogo (com lenha), catre,
  trempe com panela/espeto, varal, tocos para sentar.
- Fogueira: aquecer as mãos (bônus "aquecido"), cozinhar receitas (carne no espeto girando,
  fumaça e vapor; ensopados na panela) com bônus (farto, forte, focado...), comer, beber, cuidar
  dos ferimentos, consertar o equipamento, fazer flechas/laços, observar as estrelas, descansar.
- Dormir na barraca (descansado depois de 5 h), escovar o cavalo, desmontar (o kit volta).
- Noite: lobos rondando, viajante pedindo abrigo, sons estranhos, bandidos, tempestade,
  mascate, patrulha. Lugares livres no fogo para companheiros (só os ganchos por enquanto).

**Caça avançada** (`scripts/ai/animal.gd`, `scripts/core/hunting.gd`, `scripts/world/tracks.gd`)
- Cervos, lobos e javalis (modelo novo, presas e crina). Pastam, bebem água, descansam, fogem do
  barulho, mães protegem os filhotes (javali investe), procuram abrigo na tempestade; cada um no
  seu ambiente.
- Rastros: pegadas de casco, pata e javali, sangue de bicho ferido, tufos de pelo. "Examinar
  rastro" (ajoelhado) diz o bicho, há quanto tempo passou, se está ferido e para onde foi.
- Flechas: comum, de caça (sangramento, ×1,4 em bichos) e perfurante (atravessa escudos).
  Laço com isca (armar ajoelhado batendo a estaca).
- Esfolar ajoelhado: carne, couro, peles, presas, chifres, ossos, partes raras.
- Três lendários em regiões escondidas: Cervo Branco, Presa-de-Ferro e Lobo Ancião
  (maiores, mais fortes, troféus únicos).
- Materiais viram roupas e equipamento (alfaiate e ferreiro: "Encomendar"), comida,
  venda e contratos de caça no mural.

**Masmorras e ruínas** (`scripts/dungeon/`, gerador `tools/dungeon_gen.gd`)
- Cinco: Catacumbas da Capela, Túmulo do Rei Varn, Templo de Aurenos e, sem marca no mapa, a
  Biblioteca Perdida e a Cidade Subterrânea (achadas por boato ou explorando).
- Salões, corredores estreitos, escadas, salas secretas, estátuas, inscrições, livros, armadilhas
  de pressão (examinar e desarmar), portas trancadas (chave achada lá dentro ou gazua),
  alavancas escondidas, enigmas de pilares de símbolos.
- Inimigos: esqueletos, guardiões antigos, rastejantes. Chefes com aparência e golpes próprios
  (Abade Sem Descanso, Rei Varn, Guardião de Pedra, Sentinela de Bronze, Mãe das Profundezas):
  invocam, golpe em área avisado no chão, investida; a grade fecha atrás do jogador.
- Recompensas: relíquias (entregues no mural por moedas e honra), lâmina e cota antigas, arco de
  Aurenos. A história é contada por livros e inscrições.

**Animações novas** (`tools/character/life_anims.py`): ajoelhado trabalhando, examinar o chão,
bater estaca, puxar alavanca, examinar objeto, escovar o cavalo, empurrar peso, sentar no chão.

**Testes:** 427 verificações automáticas aprovadas (65 novas: reputação/crime/prisão, caça, acampamento e masmorras).

**Limites honestos:** ainda não há salvamento (reputação, lendários e masmorras limpas valem só
na partida aberta); companheiros só têm os lugares no fogo; o javali usa o esqueleto do cavalo;
nada disso foi testado no celular ainda.

## Personagem 3D
- Gerado no Blender por `tools/character/` (ver README lá). Base humana MakeHuman (CC0).
- ~22 mil triângulos, 67 ossos, texturas próprias comprimidas para celular.
- Jaqueta e mochila só aparecem quando equipadas.
- Animações (v2, com peso e impacto: IK de braços e pernas, quadril que afunda no apoio, contra-rotação do tronco): idle, walk, run, sprint, crouch_idle, crouch_walk, jump, death, hold_melee, attack_melee, hold_pistol, fire_pistol, reload_pistol.
- Animação em camadas (AnimationTree): pernas seguem a locomoção, tronco e braços seguram a arma, golpe/disparo por cima.

## Próximos passos
2. Sistema de salvamento (inventário e atributos já são serializáveis).
3. Combate a cavalo (golpes montados), mais tipos de inimigo (arqueiro, chefe), NavMesh.

## Histórico de arquivos (Etapa 1)
Todos novos: `project.godot`, `export_presets.cfg`, `icon.svg`, `.gitignore`,
`scripts/core/{events,game_settings}.gd`,
`scripts/input/{touch_input,touch_joystick,action_button,mobile_controls}.gd`,
`scripts/player/{player_controller,camera_rig,placeholder_animator}.gd`,
`scripts/world/{door,indoor_zone,sun_light}.gd`,
`scripts/diagnostics/performance_overlay.gd`,
`scenes/player/{player,camera_rig}.tscn`, `scenes/ui/hud.tscn`, `scenes/world/test_sandbox.tscn`,
`tools/{configure_project,build_scenes,smoke_test,screenshot}.gd/.tscn`.

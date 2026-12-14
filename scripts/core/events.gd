extends Node
## Barramento global de eventos (autoload "Events").
## Sistemas emitem aqui; HUD e outros sistemas escutam. Assim o personagem
## nunca precisa conhecer a interface, e vice-versa.

## Ação disponível (verbo, ex.: "Pegar") e o nome do alvo (ex.: "Garrafa de água").
## Verbo vazio = nada para interagir.
signal interaction_target_changed(verb: String, target_name: String)

## Estado de movimento do jogador, usado pelos botões para mostrar se estão ativos.
signal player_movement_state_changed(is_crouching: bool, is_sprinting: bool)

## Perfil gráfico alterado (GameSettings.Quality).
signal quality_changed(level: int)

## Mensagem curta na tela (ex.: "+ Garrafa de água").
signal notify(text: String)

## Uma tela cheia (inventário, morte) abriu ou fechou: controles de jogo ficam desativados.
signal modal_changed(is_open: bool)

## O jogador morreu.
signal player_died

## Arma em mãos mudou. kind = ItemData.WeaponKind; ammo_text vazio para armas brancas.
signal weapon_state_changed(kind: int, ammo_text: String, has_weapons: bool)

## Algo foi atingido por um ataque (para efeitos e testes).
signal hit_landed(target: Node, amount: float, point: Vector3)

## Retorno do acerto para o HUD: "hit", "head" (cabeça), "kill", "perfect" (tiro perfeito),
## "break" (postura quebrada), "block".
@warning_ignore("unused_signal")
signal hit_feedback(kind: String)

## Barulho no mundo (passos, tiros, golpes). Zumbis dentro do raio (m) ouvem e vão investigar.
signal noise_emitted(position: Vector3, radius: float, source: Node)

## O jogador levou dano (para o flash vermelho na tela).
signal player_damaged(amount: float)

## Segunda opção de interação (ex.: "Guardar" direto na mochila). Vazio = sem segunda opção.
signal interaction_alt_changed(verb: String)

## Armas do jogador mudaram (empunhou, guardou, pegou, gastou munição): a barra de armas atualiza.
signal weapons_changed

## Jogador entrou (vehicle) ou saiu (null) de um carro: a HUD troca os controles.
signal vehicle_changed(vehicle: Node)

## Mirando com a arma (mostra/destaca o botão Mirar e aperta a mira na tela).
signal aim_changed(aiming: bool)

## Abrir a tela de troca de itens com um recipiente (ex.: porta-malas).
signal container_requested(inventory: Inventory, title: String)

## Montou (dragão) ou desmontou (null) do dragão.
signal dragon_changed(dragon: Node)

## Alvo travado mudou (null = destravou).
signal lock_changed(target: Node)
## Montou num cavalo (ou desmontou: null).
signal horse_changed(horse: Node)

## Jogador falou com um vendedor (abre a tela da loja).
signal shop_requested(shop: Node)

## Jogador entrou ou saiu de uma caverna.
signal cave_changed(inside: bool)

## Abrir um bilhete/documento para ler (título, texto).
signal note_requested(title: String, text: String)

## Jogador descobriu um lugar escondido.
signal place_discovered(place_name: String)

## Entrou numa caverna/masmorra (nome do lugar).
signal dungeon_entered(place: String)

# ---------------------------------------------------------------- pesca (v1.0)

## Começou (true) ou terminou (false) uma pescaria: os controles a pé somem, a tela da pesca aparece.
signal fishing_changed(active: bool)
## Pegou (obj) ou largou (null) algo pesado nas mãos (o cooler).
signal carry_changed(obj: Node)
## Peixe pescado (dicionário do peixe: species, kg, cm, place, hour, day, gear...).
signal fish_caught(fish: Dictionary)
## Cooler mudou (peixes, gelo, tampa).
signal cooler_changed(cooler: Node)
## Abrir a tela do cooler (peixes, gelo, temperatura).
signal cooler_requested(cooler: Node)
## Abrir a tela "Montar a vara".
signal rig_requested

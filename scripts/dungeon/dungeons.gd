class_name Dungeons
extends RefCounted
## Registro das masmorras (montadas no build por tools/dungeon_gen.gd): entrada, relíquia,
## a história de cada uma e quem financia a expedição. Também a sala de cada inimigo e o que
## acontece quando o chefe cai (abre a grade da arena).

const INFO := {
	"Catacumbas da Capela": {"relic": &"relic_seal", "relic_name": "Selo dos Monges",
		"pitch": "Os monges de Valdoria pedem que alguém desça às Catacumbas da Capela Esquecida e traga de volta o Selo da ordem, perdido quando os irmãos lacraram os mortos lá embaixo."},
	"Túmulo do Rei Varn": {"relic": &"relic_crown", "relic_name": "Coroa de Varn",
		"pitch": "Um antiquário de Valdoria paga pela Coroa de Varn. Dizem que o rei foi enterrado com ela sob o castelo partido, e que os guardas dele nunca deixaram o posto."},
	"Templo de Aurenos": {"relic": &"relic_tablet", "relic_name": "Tábua de Aurenos",
		"pitch": "Os sábios de Valdoria procuram a Tábua de Aurenos, a pedra que contaria a queda do povo antigo. Estaria no Templo Afundado, atrás de uma porta que ninguém sabe abrir."},
	"Biblioteca Perdida": {"relic": &"old_book", "relic_name": "O Último Livro de Aurenos",
		"pitch": "Um mercador de livros raros jura que há uma biblioteca de Aurenos enterrada na montanha a oeste. Ele financia a busca: traga qualquer livro de lá."},
	"Cidade Subterrânea": {"relic": &"relic_idol", "relic_name": "Ídolo de Âmbar",
		"pitch": "As tribos de Kharun perderam o Ídolo de Âmbar quando a cidade sob a areia foi tomada pelas feras. O mercador do oásis paga para quem o trouxer de volta."},
}

static var cleared := {}


static func entrances(tree: SceneTree) -> Array:
	return tree.get_nodes_in_group("dungeon_entrances")


## Expedição para o quadro de avisos: uma masmorra ainda não terminada, a mais perto.
static func offer_target(home: Vector3) -> Dictionary:
	var tree := Engine.get_main_loop() as SceneTree
	var best := {}
	var bd := INF
	for e in entrances(tree):
		var nm := String(e.get_meta("dungeon", ""))
		if nm == "" or cleared.has(nm) or not INFO.has(nm):
			continue
		var d := (e as Node3D).global_position.distance_to(home)
		if d < bd:
			bd = d
			var inf: Dictionary = INFO[nm]
			best = {"name": nm, "at": (e as Node3D).global_position, "relic": inf.relic, "relic_name": inf.relic_name, "pitch": inf.pitch}
	return best


## Marca a entrada no mapa (expedição aceita, boato de quem gosta do jogador).
static func reveal(nm: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	for e in entrances(tree):
		if String(e.get_meta("dungeon", "")) == nm:
			var site := (e as Node).get_node_or_null(NodePath(String(e.get_meta("site_path", ""))))
			if site and site.has_method("discover"):
				site.call_deferred("discover")
			if e is CaveDoor:
				(e as CaveDoor).hidden_on_map = false
				(e as Node).add_to_group("map_labels")


static func boss_down(body: Node3D) -> void:
	var room := (body.get_meta("room") if body.has_meta("room") else null) as Node
	if room == null:
		return
	var nm := String(room.get_meta("dungeon", ""))
	if nm != "":
		cleared[nm] = true
	room.call("on_boss_down")
	SaveGame.request("chefe")

class_name Hunting
extends RefCounted
## Caça: o que cada bicho rende ao ser esfolado, os lendários (onde aparecem, se já foram
## abatidos, boatos) e o pedido de caça dos caçadores das vilas (contratos de caça no quadro).

## Lendários: lugar (centro, raio), quando aparece e a pista que os moradores contam.
const LEGEND_SPOTS := {
	"white_stag": {"at": Vector3(-120, 0, -1040), "r": 160.0, "when": "dawn_dusk",
		"rumor": "Caçadores de Alvaneve juram ter visto um cervo branco como a neve entre os pinheiros, ao {onde}. Só aparece quando o sol nasce ou se põe."},
	"iron_tusk": {"at": Vector3(-740, 0, 250), "r": 140.0, "when": "any",
		"rumor": "No brejo, ao {onde}, vive um javali do tamanho de um boi. Chamam de Presa-de-Ferro: flecha nenhuma entra no couro dele."},
	"elder_wolf": {"at": Vector3(540, 0, -640), "r": 200.0, "when": "night",
		"rumor": "Ao {onde}, nas montanhas, uiva um lobo maior que um cavalo. O Lobo Ancião. Só sai à noite."},
}

static var killed := {}           # lendário -> true
static var _rumors_added := false


static func loot_for(a: Animal) -> Array:
	if a.legend != "":
		match a.legend:
			"white_stag":
				return [[&"venison", 4], [&"white_stag_pelt", 1], [&"antlers", 2], [&"bones", 4]]
			"iron_tusk":
				return [[&"boar_meat", 5], [&"iron_tusk", 1], [&"boar_hide", 2], [&"bones", 5]]
			"elder_wolf":
				return [[&"elder_pelt", 1], [&"fangs", 4], [&"bones", 4]]
	if a.young:
		match a.species:
			"deer":
				return [[&"venison", 1]]
			"boar":
				return [[&"boar_meat", 1]]
		return [[&"bones", 1]]
	match a.species:
		"deer":
			var out := [[&"venison", 2], [&"deer_hide", 1], [&"bones", 2]]
			# os machos (os maiores do grupo) têm galhada
			if a.max_health >= 55.0 and randf() < 0.55:
				out.append([&"antlers", 1])
			return out
		"boar":
			return [[&"boar_meat", 3], [&"boar_hide", 1], [&"tusks", 1], [&"bones", 2]]
		"wolf":
			if a.rare:
				return [[&"wolf_pelt", 2], [&"fangs", 2], [&"coin", 40], [&"bones", 2]]
			return [[&"wolf_pelt", 1], [&"fangs", 1], [&"bones", 1]]
	return []


## Pode um lendário aparecer agora perto deste ponto?
static func legend_here(p: Vector3) -> String:
	var wt := WorldTime.instance
	for id in LEGEND_SPOTS:
		if killed.has(id):
			continue
		var L: Dictionary = LEGEND_SPOTS[id]
		if Vector2(p.x - L.at.x, p.z - L.at.z).length() > float(L.r) + 60.0:
			continue
		var h := wt.hour if wt else 12.0
		match String(L.when):
			"dawn_dusk":
				if not ((h >= 5.0 and h < 8.0) or (h >= 17.5 and h < 20.0)):
					continue
			"night":
				if not (wt and wt.is_night()):
					continue
		return id
	return ""


static func legend_killed(id: String) -> void:
	killed[id] = true
	Rumors.remove("legend:" + id)


## Boatos sobre os lendários (registrados uma vez; quem gosta do jogador conta melhor).
static func register_rumors() -> void:
	if _rumors_added:
		return
	_rumors_added = true
	for id in LEGEND_SPOTS:
		var L: Dictionary = LEGEND_SPOTS[id]
		Rumors.add("legend:" + id, L.rumor, L.at, -20.0)


## Toda caça abatida passa por aqui (contratos de caça do quadro de avisos).
## Bicho esfolado por inteiro (para contratos e reputação de caçador).
static func on_skinned(a: Animal) -> void:
	if a.legend != "":
		Events.notify.emit("Troféu de %s guardado" % a.display_name())
	Reputation.deed("esfolados")


static func on_kill(a: Animal) -> void:
	if a.legend != "":
		SaveGame.request("lendário")
	var q := Engine.get_main_loop() as SceneTree
	if q == null:
		return
	var quests := q.root.get_node_or_null("Quests")
	if quests and quests.has_method("on_animal_killed"):
		quests.on_animal_killed(a)

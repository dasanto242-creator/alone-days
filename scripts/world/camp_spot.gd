extends StaticBody3D
## Ponto interativo do acampamento de viagem (barraca, trempe, tocos, lugar do cavalo).

var camp: TravelCamp
var kind := ""


func get_interaction_prompt() -> String:
	match kind:
		"tent":
			return "Dormir na barraca"
		"cook":
			return "Cozinhar" if camp.fire_lit() else "Acender a fogueira"
		"seat":
			return "Sentar perto do fogo"
	return ""


func get_alt_prompt() -> String:
	return "Desmontar acampamento" if kind == "tent" else ""


func get_interaction_name() -> String:
	return {"tent": "Barraca", "cook": "Trempe e espeto", "seat": "Toco"}.get(kind, "Acampamento")


func interact(actor: Node) -> void:
	var p := actor as PlayerController
	if p == null or camp == null:
		return
	match kind:
		"tent":
			var bed: Bed = camp.cot()
			if bed:
				bed.interact(p)
		"cook":
			if camp.fire_lit():
				camp.show_cook_menu(p)
			else:
				camp.light_fire(p)
		"seat":
			var i := int(String(name).trim_prefix("SeatSpot")) if String(name).begins_with("SeatSpot") else 0
			camp.sit(p, i)


func interact_alt(actor: Node) -> void:
	if kind == "tent" and actor is PlayerController:
		camp.pack_up(actor as PlayerController)

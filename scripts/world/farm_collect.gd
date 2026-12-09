extends StaticBody3D
## Ponto de recolher da fazenda: ninhos do galinheiro (ovos), baldes do curral (leite) e cesto
## do pomar (maçãs). O cuidador dos bichos faz isso sozinho e leva para o celeiro.

@export var what := "egg"

const VERB := {"egg": "Recolher ovos", "milk": "Pegar o leite", "soda_can": "Colher maçãs"}
const NAME := {"egg": "Galinheiro", "milk": "Curral", "soda_can": "Pomar"}


func _plot() -> LandPlot:
	return get_parent().get_parent() as LandPlot


func get_interaction_prompt() -> String:
	var p := _plot()
	var n: int = p.nest.get(what, 0) if p else 0
	return "%s (%d)" % [VERB[what], n] if n > 0 else "%s: nada agora" % NAME[what]


func get_interaction_name() -> String:
	return NAME[what]


func interact(actor: Node) -> void:
	var p := _plot()
	if p == null or not p.owned:
		return
	var n: int = p.nest.get(what, 0)
	if n <= 0:
		Events.notify.emit("Nada para recolher: sai de manhã (6 h)")
		return
	if actor is PlayerController:
		var pc := actor as PlayerController
		var to := global_position - pc.global_position
		to.y = 0.0
		if to.length() > 0.2:
			pc.face_dir(to.normalized())
		pc.set("_busy", maxf(pc.animator().play_use(&"pickup") * 0.7, 0.5))
	var got := p.collect(actor, what)
	if what == "egg":
		Sfx.play_3d(&"rooster", global_position, -10.0)
	Events.notify.emit("Recolheu %d × %s" % [got, Items.get_item(StringName(what)).display_name] if got > 0 else "Sem espaço na mochila")
	p.apply()

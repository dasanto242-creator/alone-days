class_name EnemyBars
extends Control
## Barras sobre a cabeça dos inimigos na luta: vida (vermelha) e postura (amarela, esvazia com
## os golpes; vazia = atordoado e aberto à execução). Aparecem no alvo travado, em quem está
## lutando com você por perto e por alguns segundos em quem levou dano (bicho caçado também).
## Chefes usam a barra grande do topo (BossBrain).

const SHOW_AFTER_HIT := 6000   # ms
const W := 84.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var cam := get_viewport().get_camera_3d()
	var p := get_tree().get_first_node_in_group("player") as PlayerController
	if cam == null or p == null:
		return
	var now := Time.get_ticks_msec()
	var lock: Node3D = p.combat.lock_target if p.combat else null
	var font := get_theme_default_font()
	for g in ["enemies", "animals"]:
		for n in get_tree().get_nodes_in_group(g):
			var e := n as Node3D
			if e == null or not e.is_inside_tree() or e.has_meta("boss"):
				continue
			var dead: bool = (e.has_method("is_dead") and e.is_dead()) or (e is Animal and (e as Animal).state == Animal.S.DEAD)
			if dead:
				continue
			var d := e.global_position.distance_to(p.global_position)
			if d > 22.0:
				continue
			var hit_recent: bool = now - int(e.get_meta("hud_hit_t", -100000)) < SHOW_AFTER_HIT
			var fighting := e is Bandit and (e as Bandit).awareness >= 1.0 and d < 12.0
			if not (e == lock or hit_recent or fighting):
				continue
			var top: Vector3
			if e.has_method("head_point"):
				top = e.head_point() + Vector3.UP * (0.38 if e is Bandit else 0.32)
			else:
				top = e.global_position + Vector3.UP * 2.0
			if cam.is_position_behind(top):
				continue
			var sp := cam.unproject_position(top)
			if not Rect2(Vector2.ZERO, size).grow(40).has_point(sp):
				continue
			var hp: float = clampf(float(e.get("health")) / maxf(float(e.get("max_health")), 1.0), 0.0, 1.0)
			var w := W * clampf(14.0 / maxf(d, 6.0), 0.75, 1.15)
			var r := Rect2(sp - Vector2(w * 0.5, 0), Vector2(w, 7))
			draw_rect(r.grow(2), Color(0, 0, 0, 0.6))
			draw_rect(Rect2(r.position, Vector2(w * hp, r.size.y)), Color(0.85, 0.16, 0.12))
			if e == lock:
				draw_rect(r.grow(3), Color(1.0, 0.85, 0.5, 0.9), false, 1.5)
			if e is Bandit:
				var b := e as Bandit
				var pr := b.posture_ratio()
				var pr_rect := Rect2(r.position + Vector2(0, 10), Vector2(w, 4))
				if pr < 0.999 or b.is_staggered():
					draw_rect(pr_rect.grow(1.5), Color(0, 0, 0, 0.55))
					# postura cheia à esquerda, esvazia para o centro (fica amarela -> laranja)
					var col := Color(1.0, 0.82, 0.3).lerp(Color(1.0, 0.45, 0.1), 1.0 - pr)
					draw_rect(Rect2(pr_rect.position, Vector2(w * pr, pr_rect.size.y)), col)
				if b.is_staggered():
					var blink := 0.6 + 0.4 * sin(now * 0.02)
					draw_string_outline(font, sp + Vector2(-36, -8), "EXECUTAR", HORIZONTAL_ALIGNMENT_CENTER, 72, 15, 4,
						Color(0, 0, 0, 0.8))
					draw_string(font, sp + Vector2(-36, -8), "EXECUTAR", HORIZONTAL_ALIGNMENT_CENTER, 72, 15,
						Color(1.0, 0.82, 0.3, blink))

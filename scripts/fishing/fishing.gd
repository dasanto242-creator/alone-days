class_name Fishing
extends Node3D
## A pescaria, do arremesso ao peixe na mão. Uma de cada vez (Fishing.current).
##
## PRONTO   vara na mão, de frente para a água. O alvo (anel na água) segue a câmera; segure
##          "ARREMESSAR" e a força sobe e desce: solte no ponto. Alcance = força × vara/molinete;
##          precisão pela vara, pelo vento e pela carretilha. Andar sai do modo pesca.
## LANCE    animação do arremesso; isca/boia voa em arco da ponta da vara, a linha sai do
##          molinete; cai com respingo (isca pesada espanta o peixe por uns segundos).
## ESPERA   boia na água (balança com as marolas, vai com a correnteza) ou linha de fundo (a ponta
##          da vara e o guizo avisam). Os peixes do lugar (FishLife) decidem morder conforme
##          espécie, hora, temperatura da água, clima, isca, profundidade, anzol e linha.
##          Mordidas: beliscada (rápida, rouba isca), ataque (some de vez), puxada lenta (espere a
##          linha correr antes de fisgar), boia que sobe e deita (tilápia). "FISGAR!" na hora.
## ARTIFICIAL  segure "RECOLHER" para trabalhar a isca na volta; o ataque vem no caminho.
## BRIGA    o peixe corre, segura, salta, mergulha, cansa. Tensão = puxada do peixe + o que você
##          recolhe. Passou da FRICÇÃO, a linha sai do molinete (zumbido) em vez de arrebentar;
##          fricção alta demais + tranco = linha estoura; baixa demais = peixe leva a linha toda.
##          Linha frouxa num salto/chacoalhão solta o anzol. Dentes cortam linha sem empate de aço;
##          mergulho em galhada pode enroscar. Linha gasta arrebenta mais fácil.
## CHEGADA  peixe cansado perto: "TIRAR DA ÁGUA" (puçá ajuda com peixe grande).
## NA MÃO   o personagem segura o peixe; aparece espécie, peso, comprimento, lugar e hora; registra
##          a captura. Guardar no cooler (até 6 m), soltar na água, virar isca viva (lambari).

const GUIDE := """1. Na mochila, toque na vara e em "Montar a vara": molinete, linha, anzol, boia (pesca de boia), chumbada (fundo) ou isca artificial, e a isca.
2. Chegue na beira da água e toque em "Pescar" (a vara vai para a mão). Gire a câmera para mirar: o anel azul mostra onde a isca cai.
3. Segure "ARREMESSAR": a barra de força sobe e desce. Solte no ponto certo. Varas longas e molinetes bons jogam mais longe.
4. Espere olhando a boia (ou a ponta da vara, na pesca de fundo):
   • beliscadas rápidas = peixe pequeno testando — fisgue quando a boia afundar de vez;
   • a boia some de repente = ataque: FISGAR na hora;
   • a linha corre devagar = bagre levando a isca: espere um pouco e fisgue;
   • a boia sobe e deita = tilápia.
   Isca artificial: recolha dando TOQUES e pausas — o ataque costuma vir logo depois da parada.
   Boia ou fundo: "Apoiar a vara" põe a vara no suporte; o guizo toca quando o peixe mexer.
5. Na briga, segure RECOLHER quando o peixe cansar e solte quando a tensão ficar vermelha. Ajuste a FRICÇÃO: alta segura mais, mas arrebenta no tranco; baixa deixa o peixe levar linha.
   Correndo para um lado? Segure a VARA para o outro lado: ele vira a cabeça e cansa. BOMBEAR puxa o peixe; recolha na descida. No salto, pare de recolher.
6. Peixe perto e cansado: TIRAR DA ÁGUA. Depois: guardar no cooler (perto), soltar ou fazer isca viva.
Cada peixe tem seu lugar e sua hora: veja o Livro de Espécies. Peixe fora do gelo estraga em poucas horas."""

enum St { READY, CAST, WAIT, LURE, FIGHT, LAND, HOLD, DONE }

static var current: Fishing

signal state_changed(st: int)

var player: PlayerController
var state: St = St.READY
var rig := {}              # FishingRig.stats()
var target := Vector3.ZERO # onde a isca caiu (ou vai cair)
var level := 0.0           # nível da água no alvo
var water := ""            # tipo de água no alvo
var power := 0.0           # força do arremesso (0..1)
var charging := false
var reeling := false
var drag := 0.55           # fração da fricção máxima do molinete
var tension := 0.0         # kg
var line_out := 0.0        # m de linha fora
var bait_id: StringName = &""
var fish := {}             # peixe fisgado: {id, kg, cm, stamina, mode, pos, heading...}
var catch_data := {}       # peixe na mão (para o cartão e o registro)

var _t := 0.0
var _charge_dir := 1.0
var _bob_pos := Vector3.ZERO
var _bob_vel := Vector3.ZERO
var _bobber: Node3D
var _lure: Node3D
var _line: MeshInstance3D
var _line_mesh: ImmediateMesh
var _rod: MeshInstance3D
var _rod_mesh: ImmediateMesh
var _aim_ring: MeshInstance3D
var _ui: FishingHud
var _cam_target: Node3D
var _bite := {}            # mordida em andamento: {kind, t, window_a, window_b, species, kg}
var _scared := 0.0         # s até os peixes voltarem depois de um respingo
var _next_check := 1.0
var _slack_t := 0.0
var _jump_t := 0.0
var _hand_fish: Node3D
var _water_fish: Node3D
var _last_sound := 0.0
var _rod_len := 2.1
## Vara de lado na briga (-1 esquerda .. 1 direita): pressão lateral vira a cabeça do peixe.
var rod_side := 0.0
var _side_btn := 0.0        # botões da tela (◀ ▶)
## Bombear: ergue a vara trazendo o peixe; depois recolhe a linha que sobrou na descida.
var _pump_t := -1.0
var _pump_gain := 0.0
## Isca artificial: "ação" que o trabalho (toques, pausas) dá à isca (aumenta os ataques).
var lure_action := 0.0
var _pause_t := 0.0
var _was_reeling := false
## Vara apoiada no suporte (o pescador fica livre; o guizo avisa a mordida).
var rested := false
var _holder: Node3D
var _bell_t := 0.0
var _self_hooked := false


## Tem água (pescável) na frente do jogador? Devolve {at, level, water} do ponto mais perto.
static func water_ahead(p: PlayerController, reach := 14.0) -> Dictionary:
	if p.global_position.y < -50.0:
		return {}
	var fwd := p.facing()
	fwd.y = 0.0
	fwd = fwd.normalized()
	var k := 1.5
	while k <= reach:
		var q := p.global_position + fwd * k
		var lv := Waters.level_at(q)
		if not is_nan(lv) and Waters.depth_at(q.x, q.z) > 0.25 and lv - p.global_position.y < 2.5:
			return {"at": Vector3(q.x, lv, q.z), "level": lv, "water": Waters.type_at(q.x, q.z)}
		k += 0.75
	return {}


## Botão "Pescar": põe a vara na mão e entra no modo de pesca (se tiver água por perto).
static func start(p: PlayerController) -> bool:
	if is_instance_valid(current):
		return false
	if p.get("_busy") > 0.0 or p.vehicle != null or p.stats.is_dead or p.carrying != null:
		return false
	var miss := FishingRig.missing(p.inventory)
	if miss != "":
		Events.notify.emit(miss + " (Mochila > vara > Montar a vara)")
		return false
	var w := water_ahead(p, 18.0)
	if w.is_empty():
		Events.notify.emit("Chegue na beira da água e fique de frente para ela")
		return false
	if p.get("boat") == null and Waters.depth_at(p.global_position.x, p.global_position.z) > 0.85:
		Events.notify.emit("Com água pela cintura não dá para arremessar")
		return false
	var f := Fishing.new()
	f.name = "Fishing"
	f.player = p
	p.get_parent().add_child(f)
	current = f
	f._begin()
	return true


func _begin() -> void:
	var p := player
	p.call("_lower_weapon")
	p.call("_set_sprinting", false)
	if p.is_crouching:
		p.call("_set_crouching", false)
	p.set("_busy", 1e6)
	rig = FishingRig.stats(p.inventory)
	_rod_len = float(FishingGear.get_gear(rig.rod).get("len", 2.1))
	var anim := p.animator()
	anim.set_pose(&"fish_idle")
	anim.set_tool(&"fishing_rod")
	var tn := anim.tool_node()
	if tn:
		tn.visible = false        # a vara desenhada aqui (dobra com a tensão)
	_make_visuals()
	_ui = FishingHud.new()
	_ui.fishing = self
	add_child(_ui)
	_cam_target = Node3D.new()
	_cam_target.name = "CamTarget"
	add_child(_cam_target)
	_set_state(St.READY)
	Events.fishing_changed.emit(true)


func _set_state(s: St) -> void:
	state = s
	_t = 0.0
	if _ui:
		_ui.on_state(s)
	state_changed.emit(s)
	var rigc := player.camera_rig() if is_instance_valid(player) else null
	if rigc:
		rigc.lock_target = _cam_target if s in [St.WAIT, St.LURE, St.FIGHT] else null


# ---------------------------------------------------------------- visuais: vara, linha, boia, isca, mira

func _make_visuals() -> void:
	_rod_mesh = ImmediateMesh.new()
	_rod = MeshInstance3D.new()
	_rod.mesh = _rod_mesh
	var rm := StandardMaterial3D.new()
	var g := FishingGear.get_gear(rig.rod)
	rm.albedo_color = g.get("color", Color(0.12, 0.12, 0.13))
	rm.roughness = 0.35
	rm.metallic = 0.2
	rm.cull_mode = BaseMaterial3D.CULL_DISABLED
	_rod.material_override = rm
	_rod.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rod)
	_line_mesh = ImmediateMesh.new()
	_line = MeshInstance3D.new()
	_line.mesh = _line_mesh
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var ln := FishingGear.get_gear(FishingRig.line)
	lm.albedo_color = Color(0.95, 0.95, 0.88, 0.8) if float(ln.get("stretch", 1.0)) > 0.5 else Color(0.35, 0.8, 0.35, 0.85)
	lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_line.material_override = lm
	_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_line)
	# boia (pesca de boia) ou isca artificial
	_bobber = _make_bobber()
	_bobber.visible = false
	add_child(_bobber)
	_lure = _make_lure(FishingRig.bait)
	_lure.visible = false
	add_child(_lure)
	_make_reel()
	# anel de mira na água
	_aim_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.55
	tm.outer_radius = 0.7
	tm.rings = 24
	tm.ring_segments = 4
	_aim_ring.mesh = tm
	var am := StandardMaterial3D.new()
	am.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	am.albedo_color = Color(0.4, 0.8, 1.0, 0.65)
	am.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	am.no_depth_test = true
	_aim_ring.material_override = am
	_aim_ring.scale = Vector3(1, 0.15, 1)
	_aim_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_aim_ring)


func _make_bobber() -> Node3D:
	var root := Node3D.new()
	root.name = "Bobber"
	var quill := FishingRig.float_id == &"float_quill"
	var body := MeshInstance3D.new()
	if quill:
		var cm := CapsuleMesh.new()
		cm.radius = 0.012
		cm.height = 0.22
		body.mesh = cm
	else:
		var sm := SphereMesh.new()
		sm.radius = 0.04
		sm.height = 0.08
		body.mesh = sm
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(0.95, 0.35, 0.05)
	bm.emission_enabled = true
	bm.emission = Color(0.4, 0.12, 0.0)
	body.material_override = bm
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(body)
	var top := MeshInstance3D.new()
	var tm := SphereMesh.new()
	tm.radius = 0.022
	tm.height = 0.044
	top.mesh = tm
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.97, 0.97, 0.92)
	top.material_override = wm
	top.position = Vector3(0, 0.05 if not quill else 0.11, 0)
	root.add_child(top)
	return root


func _make_lure(id: StringName) -> Node3D:
	var root := Node3D.new()
	root.name = "Lure"
	var mi := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.014
	cm.height = 0.09
	mi.mesh = cm
	mi.rotation.x = PI * 0.5
	var m := StandardMaterial3D.new()
	m.albedo_color = FishingGear.get_gear(id).get("color", Color(0.9, 0.85, 0.3))
	m.metallic = 0.6
	m.roughness = 0.25
	mi.material_override = m
	root.add_child(mi)
	return root


## Base da vara (na mão direita) e a direção dela.
func _rod_base() -> Transform3D:
	var anim := player.animator()
	var tn := anim.tool_node()
	if tn:
		return tn.global_transform
	var hand := anim.hand_socket("R")
	if hand:
		return hand.global_transform
	return Transform3D(player.global_basis, player.global_position + Vector3.UP * 1.3)


## Ponta da vara já dobrada pela tensão (para onde a linha sai).
func _rod_tip() -> Vector3:
	var pts := _rod_points()
	return pts[pts.size() - 1]


func _rod_points() -> PackedVector3Array:
	var base := _rod_base()
	var dir := -base.basis.z.normalized()
	if rested and is_instance_valid(_holder):
		# no suporte: vara inclinada para a água, base enterrada no barranco
		var to_w := _bob_pos - _holder.global_position
		to_w.y = 0.0
		var fwd := to_w.normalized() if to_w.length() > 0.2 else -_holder.global_basis.z
		dir = (fwd + Vector3.UP * 0.75).normalized()
		base = Transform3D(Basis.looking_at(dir, Vector3.UP), _holder.global_position + Vector3.UP * 0.55 + dir * 0.35)
	elif state in [St.FIGHT, St.LAND] and absf(rod_side) > 0.02:
		dir = dir.rotated(Vector3.UP, -rod_side * 0.6).normalized()
		dir = (dir + Vector3.DOWN * absf(rod_side) * 0.25).normalized()
	var origin := base.origin - dir * 0.35
	var pts := PackedVector3Array()
	var to_line := (_bob_pos - origin)
	var pull_dir := to_line.normalized() if to_line.length() > 0.1 else dir
	var bend := clampf(tension / maxf(float(rig.get("rod_power", 4.0)), 0.5), 0.0, 1.3)
	if state in [St.CAST, St.READY]:
		bend = 0.0
	for i in 11:
		var t := float(i) / 10.0
		var p := origin + dir * (_rod_len * t)
		# dobra: a ponta (fina) cede mais para o lado da linha e para baixo
		var k := pow(t, 2.2) * bend * _rod_len * 0.35
		p += (pull_dir - dir * pull_dir.dot(dir)).normalized() * k if (pull_dir - dir * pull_dir.dot(dir)).length() > 0.01 else Vector3.DOWN * k
		pts.append(p)
	return pts


func _draw_rod() -> void:
	_rod_mesh.clear_surfaces()
	var pts := _rod_points()
	var cam := get_viewport().get_camera_3d()
	var view := cam.global_position if cam else pts[0] + Vector3.UP
	_rod_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in pts.size():
		var p := pts[i]
		var t := float(i) / (pts.size() - 1)
		var along := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var side := along.cross(view - p).normalized()
		var r := lerpf(0.014, 0.0035, t)
		_rod_mesh.surface_add_vertex(p - side * r)
		_rod_mesh.surface_add_vertex(p + side * r)
	_rod_mesh.surface_end()


## Linha com física de verdade (corda de Verlet): presa na ponta da vara e na boia/isca, cai com
## o peso, faz barriga quando está frouxa, estica reta sob tensão, balança no vento e, dentro
## d'água, afunda devagar e é arrastada pela correnteza. Durante o arremesso a linha sai da ponta
## acompanhando a isca no ar.
const LINE_N := 22
var _lp := PackedVector3Array()
var _lp_old := PackedVector3Array()
var _line_reset := true
var _reel_click_t := 0.0


func _sim_line(delta: float) -> void:
	var a := _rod_tip()
	var b := _bob_pos + Vector3.UP * (0.04 if FishingRig.terminal == "float" else 0.0)
	if _line_reset or _lp.size() != LINE_N:
		_lp.resize(LINE_N)
		_lp_old.resize(LINE_N)
		for i in LINE_N:
			_lp[i] = a.lerp(b, float(i) / (LINE_N - 1))
			_lp_old[i] = _lp[i]
		_line_reset = false
	var dist := a.distance_to(b)
	# comprimento da linha solta entre a ponta e a isca: com tensão fica reta (e até estica um
	# pouco a mono); frouxa, sobra linha e ela forma barriga
	var heavy := maxf(float(fish.get("kg", 1.0)) * 0.6 + 0.4, 0.4)
	var slack := clampf(1.0 - tension / heavy, 0.0, 1.0)
	if state == St.CAST:
		slack = 0.35
	elif state == St.LURE and (Input.is_action_pressed("fish_reel") or reeling):
		slack *= 0.25
	var length := dist * (1.0 + 0.045 * slack) + 0.15 * slack
	var seg := length / (LINE_N - 1)
	var wt := WorldTime.instance
	var wind := Vector3(0.6, 0, 0.3) * ((wt.wind if wt else 0.2) * 0.8 + 0.1) * (0.6 + 0.4 * sin(_t * 1.7))
	var dt := minf(delta, 1.0 / 30.0)
	var lvl := level if level != 0.0 else b.y
	for i in range(1, LINE_N - 1):
		var p := _lp[i]
		var v := (p - _lp_old[i]) * 0.985
		var acc := Vector3.DOWN * 3.2 + wind
		if p.y < lvl:
			# dentro d'água: afunda devagar, freia muito e vai com a correnteza
			v *= 0.82
			acc = Vector3.DOWN * 0.35 + Waters.current_at(p) * 2.0
		_lp_old[i] = p
		_lp[i] = p + v + acc * dt * dt
	_lp[0] = a
	_lp[LINE_N - 1] = b
	for _it in 10:
		for i in LINE_N - 1:
			var d := _lp[i + 1] - _lp[i]
			var l := d.length()
			if l < 0.0001:
				continue
			var diff := (l - seg) / l
			var w0 := 0.0 if i == 0 else 0.5
			var w1 := 0.0 if i + 1 == LINE_N - 1 else 0.5
			var tot := w0 + w1
			if tot <= 0.0:
				continue
			_lp[i] += d * diff * (w0 / tot)
			_lp[i + 1] -= d * diff * (w1 / tot)
		_lp[0] = a
		_lp[LINE_N - 1] = b
	# a linha não atravessa o fundo do rio nem a margem (fica sobre a água/chão)
	for i in range(1, LINE_N - 1):
		if _lp[i].y > lvl + 0.3:
			continue
		var gy := Waters.ground_at(_lp[i].x, _lp[i].z)
		if _lp[i].y < gy + 0.02:
			_lp[i].y = gy + 0.02


func _draw_line() -> void:
	_line_mesh.clear_surfaces()
	if state in [St.READY, St.HOLD, St.DONE]:
		_line_reset = true
		return
	_sim_line(get_process_delta_time())
	_line_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for p in _lp:
		_line_mesh.surface_add_vertex(p)
	_line_mesh.surface_end()


## Molinete de verdade embaixo da vara: corpo, carretel com linha, alça e manivela que gira
## quando recolhe (e mais rápido quando o peixe puxa linha da fricção, girando o carretel).
var _reel: Node3D
var _reel_crank: Node3D
var _reel_spool: Node3D


func _make_reel() -> void:
	_reel = Node3D.new()
	_reel.name = "Reel"
	add_child(_reel)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.09, 0.09, 0.1)
	dark.metallic = 0.6
	dark.roughness = 0.35
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(0.72, 0.56, 0.25)
	gold.metallic = 0.9
	gold.roughness = 0.25
	var line_m := StandardMaterial3D.new()
	var ln := FishingGear.get_gear(FishingRig.line)
	line_m.albedo_color = Color(0.85, 0.85, 0.8) if float(ln.get("stretch", 1.0)) > 0.5 else Color(0.3, 0.7, 0.3)
	line_m.roughness = 0.5
	var parts: Array = [
		# [malha, material, posição, rotação]
		[_cyl(0.022, 0.02, 0.07), dark, Vector3(0, -0.045, 0), Vector3.ZERO],              # pé
		[_cyl(0.034, 0.034, 0.05), dark, Vector3(0, -0.1, 0.0), Vector3(PI / 2, 0, 0)],    # corpo
	]
	for d in parts:
		var mi := MeshInstance3D.new()
		mi.mesh = d[0]
		mi.material_override = d[1]
		mi.position = d[2]
		mi.rotation = d[3]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_reel.add_child(mi)
	_reel_spool = Node3D.new()
	_reel_spool.position = Vector3(0, -0.1, -0.045)
	_reel.add_child(_reel_spool)
	for d in [[_cyl(0.03, 0.03, 0.03), line_m], [_cyl(0.036, 0.036, 0.006), gold]]:
		var sp := MeshInstance3D.new()
		sp.mesh = d[0]
		sp.material_override = d[1]
		sp.rotation = Vector3(PI / 2, 0, 0)
		sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_reel_spool.add_child(sp)
	_reel_crank = Node3D.new()
	_reel_crank.position = Vector3(0.04, -0.1, 0.0)
	_reel.add_child(_reel_crank)
	var arm := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.008, 0.06, 0.01)
	arm.mesh = bm
	arm.material_override = gold
	arm.position = Vector3(0.0, 0.03, 0)
	_reel_crank.add_child(arm)
	var knob := MeshInstance3D.new()
	knob.mesh = _cyl(0.008, 0.008, 0.025)
	knob.material_override = dark
	knob.rotation = Vector3(0, 0, PI / 2)
	knob.position = Vector3(0.016, 0.06, 0)
	_reel_crank.add_child(knob)


static func _cyl(top: float, bottom: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = 12
	c.rings = 1
	return c


func _update_reel(delta: float) -> void:
	if _reel == null:
		return
	_reel.visible = not rested and state != St.HOLD
	if not _reel.visible:
		return
	var base := _rod_base()
	var dir := -base.basis.z.normalized()
	var up := base.basis.y.normalized()
	# o molinete fica ~35 cm acima do cabo, embaixo da vara
	var at := base.origin + dir * 0.0
	var b := Basis.looking_at(dir, up)
	_reel.global_transform = Transform3D(b, at)
	var reel_on := (Input.is_action_pressed("fish_reel") or reeling) and state in [St.WAIT, St.LURE, St.FIGHT]
	if reel_on:
		_reel_crank.rotate_object_local(Vector3.RIGHT, -delta * 9.0)
	# fricção cedendo: carretel gira para trás
	if state == St.FIGHT and tension >= float(rig.get("drag_max", 4.0)) * drag * 0.98:
		_reel_spool.rotate_object_local(Vector3.FORWARD, delta * 18.0)


## Som do molinete (catraca ao recolher) e da linha estalando/rangendo perto do limite.
func _gear_sounds(delta: float) -> void:
	var reel_on := Input.is_action_pressed("fish_reel") or reeling
	if reel_on and state in [St.WAIT, St.LURE, St.FIGHT]:
		_reel_click_t -= delta
		if _reel_click_t <= 0.0:
			var ld := clampf(tension / maxf(float(rig.get("line_kg", 5.0)), 0.5), 0.0, 1.0)
			_reel_click_t = lerpf(0.16, 0.26, ld)
			Sfx.play_3d_pitch(&"reel_crank", _rod_tip(), -22.0 + ld * 4.0, lerpf(1.25, 0.85, ld))
	else:
		_reel_click_t = 0.0
	if state == St.FIGHT:
		var near := tension / maxf(float(rig.get("line_kg", 5.0)), 0.5)
		if near > 0.82 and randf() < delta * 3.0 * near:
			Sfx.play_3d_pitch(&"tree_creak", _rod_tip(), -24.0 + near * 6.0, randf_range(2.2, 2.8))


# ---------------------------------------------------------------- laço principal

func _process(delta: float) -> void:
	if not is_instance_valid(player) or player.stats.is_dead:
		finish("")
		return
	_t += delta
	_scared = maxf(_scared - delta, 0.0)
	if state in [St.FIGHT, St.LAND]:
		var want := clampf(Input.get_axis("move_left", "move_right") + _side_btn, -1.0, 1.0)
		rod_side = move_toward(rod_side, want, delta * 3.5)
	else:
		rod_side = move_toward(rod_side, 0.0, delta * 3.0)
	if rested:
		_rested_process(delta)
	match state:
		St.READY:
			_ready_process(delta)
		St.CAST:
			pass
		St.WAIT:
			_wait_process(delta)
		St.LURE:
			_lure_process(delta)
		St.FIGHT:
			_fight_process(delta)
		St.LAND:
			pass
		St.HOLD:
			_hold_fish_process(delta)
	_cam_target.global_position = _bob_pos
	_bobber.global_position = _bob_pos
	_lure.global_position = _bob_pos
	_draw_rod()
	_draw_line()
	_gear_sounds(delta)
	_update_reel(delta)


## Mira: o alvo fica na direção da câmera, à distância da força (ou da metade, antes de carregar).
func _aim_point(p: float) -> Vector3:
	var rigc := player.camera_rig()
	var yaw := rigc.get_yaw() if rigc else player.facing_yaw()
	var dir := Vector3(0, 0, -1).rotated(Vector3.UP, yaw)
	var dist := lerpf(3.0, float(rig.cast_max), clampf(p, 0.0, 1.0))
	var at := player.global_position + dir * dist
	var lv := Waters.level_at(at)
	return Vector3(at.x, (lv if not is_nan(lv) else Waters.ground_at(at.x, at.z)) + 0.02, at.z)


func _ready_process(delta: float) -> void:
	# corpo vira para onde a câmera mira
	var rigc := player.camera_rig()
	if rigc:
		player.set_facing_yaw(lerp_angle(player.facing_yaw(), rigc.get_yaw(), 1.0 - exp(-8.0 * delta)))
	if charging:
		power += _charge_dir * delta * 0.85
		if power >= 1.0:
			power = 1.0
			_charge_dir = -1.0
		elif power <= 0.0:
			power = 0.0
			_charge_dir = 1.0
	var at := _aim_point(power if charging else 0.6)
	_aim_ring.global_position = at
	_aim_ring.visible = true
	var wet := Waters.depth_at(at.x, at.z) > 0.2
	(_aim_ring.material_override as StandardMaterial3D).albedo_color = Color(0.4, 0.8, 1.0, 0.65) if wet else Color(1.0, 0.45, 0.3, 0.6)
	_bob_pos = _rod_tip()
	# andar sai do modo pesca (com a linha recolhida)
	var mv := Input.get_vector("move_left", "move_right", "move_forward", "move_back", 0.2)
	if mv.length() > 0.6 and not charging:
		_t += delta
		if _t > 0.6:
			finish("")
	if Input.is_action_just_pressed("fish_cast"):
		begin_charge()
	if Input.is_action_just_released("fish_cast"):
		release_cast()


func begin_charge() -> void:
	if state != St.READY:
		return
	var miss := FishingRig.missing(player.inventory)
	if miss != "":
		Events.notify.emit(miss)
		return
	charging = true
	power = 0.0
	_charge_dir = 1.0
	player.animator().set_pose(&"fish_reel")


## Solta o arremesso com a força atual. `force` (0..1) para testes/IA; -1 = a do botão.
func release_cast(force := -1.0) -> void:
	if state != St.READY:
		return
	if force >= 0.0:
		power = force
	charging = false
	rig = FishingRig.stats(player.inventory)
	bait_id = FishingRig.bait
	var aim := _aim_point(power)
	# precisão: espalha mais com força no máximo, vara imprecisa e vento (isca leve sofre mais)
	var spread := (1.0 - float(rig.accuracy)) * aim.distance_to(player.global_position) * 0.12 * (0.6 + power * 0.6) \
		* (1.0 - CatchLog.skill() * 0.6)
	var wt := WorldTime.instance
	var wind := wt.wind_dir() * wt.wind_strength() * 1.8 if wt else Vector3.ZERO
	var light := 1.0 if FishingRig.terminal == "float" else 0.6
	var off := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * spread + wind * light * power
	target = aim + Vector3(off.x, 0, off.z)
	var lv := Waters.level_at(target)
	level = lv if not is_nan(lv) else Waters.ground_at(target.x, target.z)
	target.y = level
	water = Waters.type_at(target.x, target.z)
	_aim_ring.visible = false
	_set_state(St.CAST)
	var anim := player.animator()
	anim.set_pose(&"fish_idle")
	var length := anim.play_use(&"fish_cast")
	if length <= 0.0:
		length = 1.6
	Sfx.play_3d(&"bow_draw", player.global_position + Vector3.UP * 1.5, -12.0)
	get_tree().create_timer(length * 0.48, false).timeout.connect(_fly)


func _fly() -> void:
	if state != St.CAST or not is_instance_valid(player):
		return
	var from := _rod_tip()
	_bob_pos = from
	var is_lure := FishingGear.kind_of(bait_id) == "lure"
	_bobber.visible = FishingRig.terminal == "float"
	_lure.visible = is_lure
	var dist := from.distance_to(target)
	var dur := clampf(0.35 + dist * 0.035, 0.4, 1.4)
	var arc := clampf(dist * 0.18, 0.8, 5.0)
	Sfx.play_3d(&"whoosh", from, -10.0)
	var tw := create_tween()
	tw.tween_method(func(k: float) -> void:
		# a isca sai rápida e vai perdendo velocidade (arrasto do ar e da linha saindo do carretel):
		# o pico do arco vem antes da metade e a queda final é mais íngreme
		var kh := 1.0 - pow(1.0 - k, 1.7)
		var p := from.lerp(target, kh)
		p.y = lerpf(from.y, target.y, k * k) + sin(pow(k, 0.8) * PI) * arc
		_bob_pos = p
		line_out = from.distance_to(p), 0.0, 1.0, dur)
	tw.tween_callback(_land)


func _land() -> void:
	if state != St.CAST:
		return
	_bob_pos = target
	line_out = player.global_position.distance_to(target)
	var depth := Waters.depth_at(target.x, target.z)
	if depth < 0.15 or water == "":
		Events.notify.emit("Caiu fora d'água — recolha e arremesse de novo")
		Sfx.play_3d(&"bag", target, -12.0)
		# enrosco no mato/pedra: às vezes perde o anzol
		if randf() < 0.25 and FishingRig.terminal != "lure":
			player.inventory.consume(FishingRig.hook, 1)
			Events.notify.emit("Enroscou no mato: perdeu o anzol")
		_back_to_ready()
		return
	var river := get_tree().get_first_node_in_group("river")
	var heavy := FishingRig.terminal != "float" or FishingGear.kind_of(bait_id) == "lure"
	if river:
		river.add_ripple(target, 1.2 if heavy else 0.7)
	Sfx.play_3d(&"water_splash", target, -12.0 if not heavy else -6.0)
	WaterFX.spawn(get_tree().current_scene, target, "arrow")
	_scared = 3.0 if heavy else 1.2
	if FishLife.instance:
		FishLife.instance.note_cast(target)
		FishLife.instance.scare(target, 5.0 if heavy else 2.5)
	# isca natural: uma por arremesso
	if FishingGear.kind_of(bait_id) == "bait":
		player.inventory.consume(bait_id, 1)
	_bite = {}
	_next_check = randf_range(1.0, 2.5)
	if FishingGear.kind_of(bait_id) == "lure":
		_set_state(St.LURE)
	else:
		_set_state(St.WAIT)
	player.animator().set_pose(&"fish_idle")


func _back_to_ready() -> void:
	_bobber.visible = false
	_lure.visible = false
	fish = {}
	_bite = {}
	tension = 0.0
	reeling = false
	line_out = 0.0
	if is_instance_valid(_water_fish):
		_water_fish.queue_free()
	player.animator().set_pose(&"fish_idle")
	_set_state(St.READY)


# ---------------------------------------------------------------- espera (boia/fundo)

func _wait_process(delta: float) -> void:
	# boia: marola + correnteza puxando de leve (a linha segura)
	var cur := Waters.current_at(_bob_pos)
	var to_player := (player.global_position - _bob_pos)
	to_player.y = 0.0
	var drift := cur * 0.25
	if to_player.length() < line_out - 0.2:
		pass
	elif cur.length() > 0.05:
		drift = drift.slide(to_player.normalized()) * 0.6
	_bob_pos += drift * delta
	var lv := Waters.level_at(_bob_pos)
	if not is_nan(lv):
		level = lv
	var bob := sin(_t * 2.1) * 0.012 + sin(_t * 3.7 + 1.0) * 0.006
	var dip := 0.0
	if not _bite.is_empty():
		dip = _bite_motion(delta)
	_bob_pos.y = level + bob - dip
	if FishingRig.terminal == "bottom":
		_bob_pos.y = level - 0.25
	if rested:
		if _bite.is_empty():
			_next_check -= delta
			if _next_check <= 0.0:
				_next_check = 0.5
				_check_bite()
		return
	# recolher sem peixe = puxa a isca de volta (e tenta de novo)
	if Input.is_action_pressed("fish_reel") or reeling:
		_reel_in_empty(delta)
		return
	if Input.is_action_just_pressed("fish_hook"):
		hook_set()
		return
	if _bite.is_empty():
		_next_check -= delta
		if _next_check <= 0.0:
			_next_check = 0.5
			_check_bite()


## Puxa a isca vazia de volta (para arremessar de novo).
func _reel_in_empty(delta: float) -> void:
	var to := player.global_position - _bob_pos
	to.y = 0.0
	var spd := maxf(float(rig.speed), 1.2)
	if to.length() < 1.6:
		_back_to_ready()
		return
	_bob_pos += to.normalized() * spd * delta
	line_out = to.length()
	if not _bite.is_empty():
		_bite = {}
		Events.notify.emit("O peixe largou a isca")


func _check_bite() -> void:
	if _scared > 0.0:
		return
	var life := FishLife.instance
	var pick := FishLife.roll_bite(self, 0.5) if life == null else life.roll_bite_at(self, 0.5)
	if pick.is_empty():
		return
	_start_bite(pick)


func _start_bite(pick: Dictionary) -> void:
	if rested:
		_bell_t = 0.0
		Events.notify.emit("Trim-trim! O guizo tocou")
	var d := FishSpecies.get_data(StringName(pick.id))
	var kind := String(d.get("bite", "strike"))
	var sens := float(rig.get("sens", 0.6)) + CatchLog.skill()
	_bite = {"kind": kind, "t": 0.0, "id": pick.id, "kg": pick.kg, "cm": pick.cm, "nibbles": 0, "hooked_ok": pick.get("can_hook", true)}
	match kind:
		"nibble":
			# 2–5 beliscadas; a última afunda de vez por pouco tempo
			_bite["count"] = randi_range(2, 5)
			_bite["window_a"] = 0.0
			_bite["window_b"] = 0.0
			_bite["step"] = 0.0
		"strike":
			_bite["window_a"] = 0.05
			_bite["window_b"] = 0.75 + sens * 0.45
		"slow":
			_bite["window_a"] = 0.9 - (0.3 if bool(rig.get("circle", false)) else 0.0)
			_bite["window_b"] = 3.2 + sens
		"lift":
			_bite["window_a"] = 0.6
			_bite["window_b"] = 1.8 + sens * 0.5
	if FishingRig.terminal == "bottom":
		Sfx.play_3d(&"bell", _rod_tip(), -8.0)
	GameSettings.vibrate(30, 0.4)


## Como a boia se mexe durante a mordida (devolve quanto afunda) e o fim dela.
func _bite_motion(delta: float) -> float:
	_bite.t = float(_bite.t) + delta
	var t: float = _bite.t
	match String(_bite.kind):
		"nibble":
			var step := 0.42
			var n := int(t / step)
			if n < int(_bite.count):
				if n != int(_bite.nibbles):
					_bite.nibbles = n
					_ripple(0.35)
					if randf() < 0.12:
						# roubou a isca
						Events.notify.emit("Beliscaram e levaram a isca")
						_bite = {}
						_lost_bait()
						return 0.0
				return 0.025 if fmod(t, step) < 0.12 else 0.0
			# a puxada final: janela curta
			if float(_bite.window_b) == 0.0:
				_bite.window_a = t
				_bite.window_b = t + 0.45 + float(rig.get("sens", 0.6)) * 0.3
				_ripple(0.7)
			if t > float(_bite.window_b):
				_bite = {}
				Events.notify.emit("Era pequeno e esperto: largou")
				return 0.0
			return 0.08
		"strike":
			if t < 0.05:
				_ripple(1.5)
				Sfx.play_3d(&"water_splash", _bob_pos, -10.0)
			if t > float(_bite.window_b):
				_miss_late()
				return 0.0
			return 0.18
		"slow":
			# a boia afunda devagar e anda de lado (o peixe leva a isca)
			var dir := Vector3(cos(t * 0.3), 0, sin(t * 0.3))
			_bob_pos += dir * delta * 0.25
			if bool(rig.get("circle", false)) and t > float(_bite.window_a) + 0.6:
				hook_set()     # anzol circular: fisga sozinho
				return 0.0
			if t > float(_bite.window_b):
				_miss_late()
				return 0.0
			return clampf(t * 0.06, 0.0, 0.2)
		"lift":
			if t < 0.6:
				return -clampf(t * 0.05, 0.0, 0.03)     # sobe
			if t > float(_bite.window_b):
				_miss_late()
				return 0.0
			return -0.03
	return 0.0


func _ripple(k: float) -> void:
	var river := get_tree().get_first_node_in_group("river")
	if river:
		river.add_ripple(_bob_pos, k)


func _lost_bait() -> void:
	# a isca já foi gasta no arremesso; peixe que leva a isca deixa o anzol vazio: recolher
	_next_check = 9999.0
	if _ui:
		_ui.hint("Isca roubada: recolha e arremesse de novo")


func _miss_late() -> void:
	_bite = {}
	Events.notify.emit("Demorou para fisgar: o peixe soltou")
	_next_check = randf_range(3.0, 6.0)
	if randf() < 0.5:
		_lost_bait()


## Botão "FISGAR": dá o tranco na vara. Na janela da mordida = peixe fisgado.
func hook_set() -> void:
	if state == St.LURE and not _bite.is_empty():
		pass
	elif state != St.WAIT:
		return
	var anim := player.animator()
	if anim.anim_length(&"fish_hookset") > 0.0:
		anim.play_use(&"fish_hookset")
	else:
		anim.set_pose(&"fish_reel")
	Sfx.play_3d(&"whoosh", _rod_tip(), -12.0)
	if _bite.is_empty():
		_scared = 2.0
		if _ui:
			_ui.hint("Fisgou o vazio — espere a boia afundar")
		return
	var t := float(_bite.t)
	if t < float(_bite.window_a):
		_bite = {}
		_scared = 3.0
		Events.notify.emit("Fisgou cedo demais: o peixe largou")
		return
	if not bool(_bite.hooked_ok):
		_bite = {}
		Events.notify.emit("O anzol era grande demais para esse peixe")
		_lost_bait()
		return
	# chance de o anzol pegar mal (linha que estica e vara pouco sensível fisgam pior)
	var good := 0.86 + float(rig.get("sens", 0.6)) * 0.1 - float(rig.get("stretch", 1.0)) * 0.08
	if randf() > good:
		_bite = {}
		Events.notify.emit("Fisgada fraca: o anzol não firmou")
		return
	_start_fight(String(_bite.id), float(_bite.kg), float(_bite.cm))


# ---------------------------------------------------------------- isca artificial

func _lure_process(delta: float) -> void:
	var to := player.global_position - _bob_pos
	to.y = 0.0
	var dist := to.length()
	var reel_on := Input.is_action_pressed("fish_reel") or reeling
	var spd := float(rig.speed) * (0.55 if reel_on else 0.0)
	var lv := Waters.level_at(_bob_pos)
	if not is_nan(lv):
		level = lv
	var band := String(rig.depth_band)
	var dy := 0.0 if band == "top" else (-0.4 if band == "mid" else -maxf(Waters.depth_at(_bob_pos.x, _bob_pos.z) - 0.1, 0.2))
	# parada: a isca afunda/flutua devagar (muito predador ataca na pausa)
	if not reel_on:
		_pause_t += delta
		if band != "top":
			dy -= minf(_pause_t * 0.15, 0.35)
	_bob_pos += to.normalized() * spd * delta if dist > 0.01 else Vector3.ZERO
	_bob_pos.y = lerpf(_bob_pos.y, level + dy + (sin(_t * 9.0) * 0.02 if spd > 0.0 else 0.0), 1.0 - exp(-6.0 * delta))
	line_out = dist
	if spd > 0.0 and fmod(_t, 0.5) < delta:
		_ripple(0.3 if band == "top" else 0.15)
	lure_action = maxf(lure_action - delta * 0.35, 0.0)
	if not _bite.is_empty():
		_bite.t = float(_bite.t) + delta
		if float(_bite.t) > float(_bite.window_b):
			_bite = {}
			Events.notify.emit("O peixe bateu e soltou")
		if Input.is_action_just_pressed("fish_hook"):
			hook_set()
		return
	if Input.is_action_just_pressed("fish_hook"):
		twitch()
	if dist < 1.6:
		_back_to_ready()
		return
	# voltou a recolher depois de uma pausa boa: o predador que seguia a isca decide agora
	var resumed := reel_on and not _was_reeling and _pause_t > 0.7 and _pause_t < 4.0
	if reel_on:
		_pause_t = 0.0
	_was_reeling = reel_on
	# ataque só com a isca trabalhando (recolhendo, ou parada logo depois de trabalhar)
	var working := spd > 0.0 or (_pause_t < 2.5 and lure_action > 0.2)
	if working or resumed:
		_next_check -= delta
		if _next_check <= 0.0 or resumed:
			_next_check = 0.5
			if _scared <= 0.0:
				var k := 0.5 * (1.0 + lure_action * 1.2) * (1.8 if resumed else 1.0)
				var pick := FishLife.instance.roll_bite_at(self, k) if FishLife.instance else FishLife.roll_bite(self, k)
				if not pick.is_empty():
					_start_bite(pick)
					_bite.kind = "strike"
					_bite.window_a = 0.0
					_bite.window_b = 0.55 + float(rig.get("sens", 0.6)) * 0.35
					_ripple(1.6)
					Sfx.play_3d(&"water_splash", _bob_pos, -6.0)
					GameSettings.vibrate(40, 0.6)
					if _ui:
						_ui.hint("ATAQUE! Fisgue!")


## Toque de ponta de vara: a isca dá um pulo (zara/jig) e chama a atenção do predador.
func twitch() -> void:
	if state != St.LURE or not _bite.is_empty():
		return
	var to := player.global_position - _bob_pos
	to.y = 0.0
	if to.length() < 2.0:
		return
	_bob_pos += to.normalized() * 0.35 + to.normalized().cross(Vector3.UP) * randf_range(-0.2, 0.2)
	lure_action = minf(lure_action + 0.45, 1.6)
	if String(rig.depth_band) == "top":
		_ripple(0.9)
		Sfx.play_3d_pitch(&"water_splash", _bob_pos, -16.0, 1.6)
	Sfx.play_3d_pitch(&"whoosh", _rod_tip(), -20.0, 1.8)


# ---------------------------------------------------------------- briga

func _start_fight(id: String, kg: float, cm: float) -> void:
	var d := FishSpecies.get_data(StringName(id))
	var fight: Dictionary = d.fight
	var heading := (_bob_pos - player.global_position)
	heading.y = 0.0
	fish = {"id": id, "kg": kg, "cm": cm, "stamina": 1.0, "mode": "run", "mode_t": randf_range(0.8, 2.0),
		"pos": Vector3(_bob_pos.x, level - 0.4, _bob_pos.z), "heading": heading.normalized().rotated(Vector3.UP, randf_range(-0.8, 0.8)),
		"power": float(fight.power), "burst": float(fight.burst), "runs": float(fight.runs), "jump": float(fight.jump),
		"dive": float(fight.dive), "shake": float(fight.shake), "stam": float(fight.stamina), "teeth": float(d.get("teeth", 0.0))}
	_bite = {}
	_slack_t = 0.0
	tension = kg * 0.5
	_bobber.visible = false
	_lure.visible = false
	_water_fish = FishModel.make(StringName(id), kg, 1.0)
	_water_fish.visible = false
	add_child(_water_fish)
	FishModel.set_swim(_water_fish, 1.0, 9.0)
	_set_state(St.FIGHT)
	_pump_t = -1.0
	_pump_gain = 0.0
	var anim := player.animator()
	anim.set_pose(&"fish_fight" if anim.anim_length(&"fish_fight") > 0.0 else &"fish_reel")
	Sfx.play_3d(&"water_splash", _bob_pos, -4.0)
	GameSettings.vibrate(80, 0.9)
	Events.notify.emit("Fisgou! Segure firme")


## Puxada (kg-força) que o peixe faz em cada modo.
func _fish_pull() -> float:
	var kg := float(fish.kg)
	var base := pow(kg, 0.85) * float(fish.power) * (0.35 + 0.65 * float(fish.stamina))
	match String(fish.mode):
		"run":
			return base * 1.15
		"hold":
			return base * 0.75
		"dive":
			return base * 1.05
		"jump":
			return base * 0.25
		"tired":
			return base * 0.25
	return base


func _fight_process(delta: float) -> void:
	var f := fish
	f.mode_t = float(f.mode_t) - delta
	var to_player := player.global_position - (f.pos as Vector3)
	to_player.y = 0.0
	var dist := to_player.length()
	# muda de comportamento: corre, segura, mergulha, salta; cansado vem vindo
	if float(f.mode_t) <= 0.0:
		var stam := float(f.stamina)
		var r := randf()
		if stam < 0.12:
			f.mode = "tired"
			f.mode_t = 2.0
		elif r < float(f.jump) * 0.5 and String(f.mode) != "jump":
			f.mode = "jump"
			f.mode_t = 0.9
			_jump_t = 0.0
		elif r < 0.25 + float(f.dive) * 0.3:
			f.mode = "dive"
			f.mode_t = randf_range(1.0, 2.5)
		elif r < 0.75:
			f.mode = "run"
			f.mode_t = randf_range(0.8, 2.2) * (1.0 + stam)
			f.heading = (-to_player.normalized()).rotated(Vector3.UP, randf_range(-1.4, 1.4))
		else:
			f.mode = "hold"
			f.mode_t = randf_range(0.8, 1.8)
	# perto do pescador e ainda com força: última corrida (vê a gente e dispara)
	if dist < 5.0 and float(f.stamina) > 0.22 and String(f.mode) != "run" and randf() < delta * 0.6:
		f.mode = "run"
		f.mode_t = randf_range(1.0, 1.8)
		f.heading = (-to_player.normalized()).rotated(Vector3.UP, randf_range(-0.6, 0.6))
		if _ui:
			_ui.hint("Viu você e disparou! Afrouxe a fricção")
	# pressão lateral: vara do lado contrário à corrida vira a cabeça do peixe
	var line_dir := -to_player.normalized() if dist > 0.1 else Vector3.FORWARD
	var right := line_dir.cross(Vector3.UP).normalized()   # direita do pescador olhando para o peixe
	var lateral := (f.heading as Vector3).dot(right)       # + = peixe indo para a direita
	var side_eff := 0.0
	if absf(rod_side) > 0.15 and absf(lateral) > 0.15:
		side_eff = -signf(lateral) * rod_side      # > 0: vara puxando contra a corrida
	if side_eff > 0.0:
		var turn := side_eff * 1.3 * delta
		f.heading = (f.heading as Vector3).slerp(to_player.normalized(), clampf(turn, 0.0, 1.0)).normalized()
	var pull := _fish_pull()
	var reel_in := Input.is_action_pressed("fish_reel") or reeling
	var drag_kg := float(rig.drag_max) * drag
	var stretch := float(rig.get("stretch", 1.0))
	# o que o jogador acrescenta: recolher contra o peixe faz força (vara curva)
	var player_pull := (0.55 * drag_kg if reel_in else 0.18 * drag_kg)
	var t_target := pull + player_pull * clampf(1.0 - float(f.stamina) * 0.3, 0.4, 1.0)
	t_target *= 1.0 + absf(rod_side) * 0.12
	# bombeando: a subida da vara força mais e arrasta o peixe uns palmos
	if _pump_t >= 0.0:
		_pump_t += delta
		if _pump_t < 0.9:
			t_target += pow(float(f.kg), 0.85) * 0.35 + drag_kg * 0.15
		elif _pump_t > 2.2:
			_pump_t = -1.0
	if String(f.mode) == "jump":
		t_target *= 0.3
	# linha que estica amortece os trancos (mono > multi)
	var resp := lerpf(10.0, 4.0, stretch)
	tension = lerpf(tension, t_target, 1.0 - exp(-resp * delta))
	# trancos de cabeça (pescador experiente amortece com a vara)
	if randf() < float(f.shake) * delta * 1.5:
		tension += pow(float(f.kg), 0.85) * 0.25 * (1.0 - CatchLog.skill())
		GameSettings.vibrate(20, 0.3)
	# fricção: passou, a linha sai
	var spd := float(f.burst) * (0.4 + 0.6 * float(f.stamina))
	var move := Vector3.ZERO
	if tension > drag_kg:
		var out := (tension - drag_kg) / maxf(drag_kg, 0.5) * spd + 0.3
		line_out += out * delta
		move = -to_player.normalized() * out * 0.8 + (f.heading as Vector3) * spd * 0.25
		tension = drag_kg + (tension - drag_kg) * 0.35
		_reel_scream(delta)
	elif _pump_t >= 0.0 and _pump_t < 0.9:
		var g := delta * 1.3 * (1.0 - float(f.stamina) * 0.45)
		_pump_gain += g
		move = to_player.normalized() * g / delta
	elif reel_in and float(rig.speed) > 0.0:
		var gain := float(rig.speed) * (1.0 - tension / maxf(drag_kg, 0.5) * 0.7) * delta
		# descendo a vara depois de bombear: a linha que sobrou volta rápido
		if _pump_gain > 0.0:
			var extra := minf(_pump_gain, delta * 2.2)
			_pump_gain -= extra
			gain += extra
		line_out = maxf(line_out - gain, 0.8)
		move = to_player.normalized() * gain / delta * 0.95
	elif float(rig.speed) == 0.0 and reel_in:
		# caniço sem molinete: puxa andando a vara para trás (devagar)
		line_out = maxf(line_out - delta * 0.6 * (1.0 - float(f.stamina) * 0.5), 0.8)
		move = to_player.normalized() * 0.6
	else:
		move = (f.heading as Vector3) * spd * 0.15
	if String(f.mode) == "tired":
		move += to_player.normalized() * 0.25
	f.pos = (f.pos as Vector3) + move * delta
	# a linha prende: o peixe não passa do comprimento solto
	var fp: Vector3 = f.pos
	var flat := Vector3(fp.x - player.global_position.x, 0, fp.z - player.global_position.z)
	if flat.length() > line_out:
		flat = flat.normalized() * line_out
		fp = Vector3(player.global_position.x + flat.x, fp.y, player.global_position.z + flat.z)
	# não sai da água: volta se o lugar é seco
	if Waters.depth_at(fp.x, fp.z) < 0.15 and line_out > 3.0:
		fp = (f.pos as Vector3) - move * delta * 2.0
		f.heading = (f.heading as Vector3).rotated(Vector3.UP, PI * 0.6)
	var lv := Waters.level_at(fp)
	if not is_nan(lv):
		level = lv
	var depth := Waters.depth_at(fp.x, fp.z)
	var want_y := level - clampf(depth * (0.7 if String(f.mode) == "dive" else 0.3), 0.15, 3.0)
	fp.y = lerpf(fp.y, want_y, 1.0 - exp(-2.0 * delta))
	f.pos = fp
	# cansa: trabalho contra a tensão (mais quando a vara vira a cabeça dele)
	f.stamina = clampf(float(f.stamina) - delta * (tension / maxf(pow(float(f.kg), 0.85) * float(f.power), 0.2)) / maxf(float(f.stam) * pow(float(f.kg), 0.35), 1.0) * 0.55 * (1.0 + maxf(side_eff, 0.0) * 0.6), 0.0, 1.0)
	f["lateral"] = lateral
	if String(f.mode) == "tired":
		f.stamina = minf(float(f.stamina) + delta * 0.01, 1.0)
	# salto
	_bob_pos = fp
	_water_fish.visible = depth < 2.5 and (String(f.mode) == "tired" or String(f.mode) == "jump" or line_out < 4.0)
	_water_fish.global_position = fp
	_water_fish.look_at(fp + (move if move.length() > 0.05 else (f.heading as Vector3)) + Vector3(0, 0.0001, 0), Vector3.UP)
	if String(f.mode) == "jump":
		_jump_t += delta
		var h := sin(clampf(_jump_t / 0.8, 0.0, 1.0) * PI) * clampf(0.6 + pow(float(f.kg), 0.3) * 0.25, 0.5, 1.4)
		_water_fish.visible = true
		_water_fish.global_position = Vector3(fp.x, level + h, fp.z)
		_water_fish.rotation.z = sin(_jump_t * 12.0) * 0.6
		_bob_pos = _water_fish.global_position
		if _jump_t < delta * 1.5 or (_jump_t > 0.78 and _jump_t < 0.78 + delta * 1.5):
			Sfx.play_3d(&"water_splash", Vector3(fp.x, level, fp.z), -2.0)
			_ripple(1.8)
			WaterFX.spawn(get_tree().current_scene, Vector3(fp.x, level, fp.z), "land", Vector3.UP, 0.7)
	# linha frouxa num salto/chacoalhão: anzol escapa
	var slack := tension < float(f.kg) * 0.12 + 0.15
	_slack_t = _slack_t + delta if slack else maxf(_slack_t - delta * 2.0, 0.0)
	# recolhendo firme com o peixe no ar: a cabeçada arranca o anzol
	if String(f.mode) == "jump" and reel_in and randf() < float(f.shake) * delta * 0.9:
		_lose("Ele chacoalhou no ar e cuspiu o anzol (pare de recolher no salto)")
		return
	var circle := bool(rig.get("circle", false))
	if _slack_t > (1.2 if circle else 0.7) and randf() < float(f.shake) * delta * 3.0:
		_lose("O peixe chacoalhou e o anzol escapou (linha frouxa)")
		return
	# dentes: corta a linha sem empate de aço
	if not FishingRig.leader and float(f.teeth) > 0.0 and randf() < float(f.teeth) * delta * 0.08:
		_lose("Os dentes cortaram a linha! (use empate de aço)", true)
		return
	# mergulho em galhada/pedra: enrosca
	if String(f.mode) == "dive" and depth > 1.2 and _pump_t < 0.0 and randf() < float(f.dive) * delta * 0.03:
		_lose("Enroscou no fundo e a linha partiu", true)
		return
	# limites: linha, anzol e vara
	var wear := _line_wear()
	var line_kg := float(rig.line_kg) * (1.0 - wear * 0.45)
	if tension > line_kg:
		_lose("A linha arrebentou! (fricção alta demais ou linha fina)", true)
		return
	if tension > float(rig.hook_kg):
		_lose("O anzol abriu com a força do peixe", true)
		return
	if tension > float(rig.rod_power) * 1.6:
		_lose("A vara não aguentou: quebrou a ponta!", true)
		return
	# acabou a linha do molinete
	var cap := float(FishingGear.get_gear(FishingRig.reel).get("cap", 150.0)) if not bool(rig.no_reel) else 6.0
	if line_out > cap:
		_lose("O peixe levou a linha toda do molinete!", true)
		return
	# chegou perto e cansado: dá para tirar
	if line_out < 3.2 and float(f.stamina) < 0.3:
		_set_state(St.LAND)
		if _ui:
			_ui.hint("Peixe na beira! TIRAR DA ÁGUA")


var _scream_t := 0.0


func _reel_scream(delta: float) -> void:
	_scream_t -= delta
	if _scream_t <= 0.0:
		_scream_t = 0.18
		Sfx.play_3d(&"reel_drag", _rod_tip(), -10.0)


## Desgaste da linha (0..1) pelo uso.
func _line_wear() -> float:
	var i := player.inventory.index_of(FishingRig.line)
	if i < 0:
		return 0.0
	return clampf(1.0 - player.inventory.stacks[i].durability / 100.0, 0.0, 1.0)


func _wear_line(amount: float) -> void:
	var i := player.inventory.index_of(FishingRig.line)
	if i >= 0:
		var s := player.inventory.stacks[i]
		s.durability = maxf(s.durability - amount, 0.0)


## Perdeu o peixe. broke: linha rompida (vai embora anzol, boia/isca artificial).
func _lose(msg: String, broke := false) -> void:
	Events.notify.emit(msg)
	if broke:
		player.inventory.consume(FishingRig.hook, 1)
		if FishingRig.terminal == "float":
			player.inventory.consume(FishingRig.float_id, 1)
		elif FishingRig.terminal == "bottom":
			player.inventory.consume(&"sinker", 1)
		if FishingGear.kind_of(bait_id) == "lure":
			player.inventory.consume(bait_id, 1)
		if FishingRig.leader:
			player.inventory.consume(&"leader_steel", 1)
		_wear_line(12.0)
		Sfx.play_3d(&"snap", _rod_tip(), -4.0)
	CatchLog.lost(String(fish.get("id", "")), float(fish.get("kg", 0.0)))
	_back_to_ready()


## Forquilha de apoiar a vara na margem (interação "Pegar a vara").
class RodHolder extends Area3D:
	var fishing: Fishing

	func _ready() -> void:
		collision_layer = 4
		collision_mask = 0
		monitoring = false
		var sh := CollisionShape3D.new()
		var sp := SphereShape3D.new()
		sp.radius = 0.5
		sh.shape = sp
		sh.position = Vector3.UP * 0.4
		add_child(sh)
		var wood := StandardMaterial3D.new()
		wood.albedo_color = Color(0.36, 0.26, 0.16)
		wood.roughness = 0.9
		for k in 3:
			var m := MeshInstance3D.new()
			var b := BoxMesh.new()
			b.size = Vector3(0.035, 0.7 if k == 0 else 0.22, 0.035)
			m.mesh = b
			m.material_override = wood
			m.position = Vector3(0, 0.35, 0) if k == 0 else Vector3(0.06 * (1 if k == 1 else -1), 0.74, 0)
			m.rotation.z = 0.0 if k == 0 else 0.5 * (1 if k == 1 else -1)
			add_child(m)

	func get_interaction_prompt() -> String:
		return "Pegar a vara" if is_instance_valid(fishing) else ""

	func get_interaction_name() -> String:
		return "Vara no suporte"

	func interact(_actor: Node) -> void:
		if is_instance_valid(fishing):
			fishing.take_rod()


## Apoia a vara numa forquilha na margem e fica livre (o guizo toca quando o peixe mexer).
func rest_rod() -> bool:
	if state != St.WAIT or rested or FishingRig.terminal not in ["bottom", "float"]:
		return false
	var at := player.global_position + player.facing() * 0.7
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.5, at + Vector3.DOWN * 3.0, 1)
	var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or Waters.depth_at(at.x, at.z) > 0.25:
		Events.notify.emit("Aqui não dá para fincar o suporte")
		return false
	_holder = RodHolder.new()
	_holder.fishing = self
	get_tree().current_scene.add_child(_holder)
	_holder.global_position = hit.position
	_holder.rotation.y = player.global_rotation.y
	rested = true
	_self_hooked = false
	var anim := player.animator()
	anim.play_use(&"pickup")
	anim.set_pose(&"")
	anim.set_tool(&"")
	player.set("_busy", 0.9)
	var rigc := player.camera_rig()
	if rigc:
		rigc.lock_target = null
	if _ui:
		_ui.visible = false
	Events.fishing_changed.emit(false)
	Events.notify.emit("Vara no suporte. O guizo avisa quando o peixe mexer.")
	Sfx.play_3d(&"bell", _holder.global_position + Vector3.UP, -14.0)
	return true


## Volta para a vara (perto do suporte).
func take_rod() -> void:
	if not rested:
		return
	if player.global_position.distance_to(_holder.global_position) > 3.0:
		return
	if player.carrying != null or player.vehicle != null:
		return
	rested = false
	_holder.queue_free()
	_holder = null
	player.set("_busy", 1e6)
	var anim := player.animator()
	anim.set_pose(&"fish_idle")
	anim.set_tool(&"fishing_rod")
	var tn := anim.tool_node()
	if tn:
		tn.visible = false
	var rigc := player.camera_rig()
	if rigc:
		rigc.lock_target = _cam_target
	if _ui:
		_ui.visible = true
	Events.fishing_changed.emit(true)
	if _self_hooked:
		_self_hooked = false
		Events.notify.emit("Já está fisgado! Briga!")
		_start_fight(String(_bite.id), float(_bite.kg), float(_bite.cm))
	elif not _bite.is_empty():
		_bite.t = minf(float(_bite.t), float(_bite.window_a))
		if _ui:
			_ui.hint("Está mexendo! FISGUE")
	else:
		_set_state(St.WAIT)


func _rested_process(delta: float) -> void:
	if not is_instance_valid(_holder):
		rested = false
		return
	var d := player.global_position.distance_to(_holder.global_position)
	if d > 70.0 or player.vehicle != null:
		_holder.queue_free()
		_holder = null
		rested = false
		finish("Recolheu a vara do suporte")
		return
	if _bite.is_empty():
		tension = 0.0
		return
	# guizo e ponta da vara tremendo
	_bell_t -= delta
	if _bell_t <= 0.0:
		_bell_t = 0.35 if _self_hooked else randf_range(0.6, 1.4)
		Sfx.play_3d_pitch(&"bell", _rod_tip(), -6.0 if _self_hooked else -10.0, randf_range(0.95, 1.08))
	tension = (0.6 + sin(_t * 30.0) * 0.4) * (2.5 if _self_hooked else 0.8)
	# o peixe espera um pouco na isca; no anzol circular (ou batida forte) se fisga sozinho
	_bite.t = minf(float(_bite.t) + delta, float(_bite.window_a) + 0.05)
	_bite["rest_t"] = float(_bite.get("rest_t", 0.0)) + delta
	if not _self_hooked and float(_bite.rest_t) > 1.5 and float(_bite.rest_t) < 1.5 + delta * 1.5:
		var auto := 0.55 if bool(rig.get("circle", false)) else (0.3 if String(_bite.kind) in ["strike", "slow"] else 0.12)
		if bool(_bite.hooked_ok) and randf() < auto:
			_self_hooked = true
			Events.notify.emit("O guizo disparou! Corra para a vara")
	var limit := 25.0 if _self_hooked else 12.0
	if float(_bite.rest_t) > limit:
		Events.notify.emit("O peixe levou a isca e foi embora" if not _self_hooked else "O peixe se soltou antes de você chegar")
		_lost_bait()
		_bite = {}
		_self_hooked = false


## Bombear: puxa a vara para cima (traz o peixe) — depois recolha a linha que sobrou.
func pump() -> void:
	if state != St.FIGHT or _pump_t >= 0.0:
		return
	_pump_t = 0.0
	var anim := player.animator()
	if anim.anim_length(&"fish_hookset") > 0.0:
		anim.play_use(&"fish_hookset")
	Sfx.play_3d_pitch(&"reel_crank", _rod_tip(), -14.0, 0.8)


# ---------------------------------------------------------------- tirar da água e segurar

## Botão "TIRAR DA ÁGUA": peixe grande sem puçá pode escapar (menos se a margem for de areia/raso).
func land_fish() -> void:
	if state != St.LAND:
		return
	var kg := float(fish.kg)
	var has_net := player.inventory.count_of(&"net") > 0
	var shallow := Waters.depth_at(_bob_pos.x, _bob_pos.z) < 0.5
	var risk := 0.0 if has_net or shallow else clampf((kg - 4.0) * 0.08, 0.0, 0.6)
	if randf() < risk:
		_lose("Escapou na hora de tirar da água (um puçá ajuda com peixe grande)")
		return
	_wear_line(2.0 + kg * 0.5)
	_set_state(St.HOLD)
	if is_instance_valid(_water_fish):
		_water_fish.queue_free()
	var anim := player.animator()
	anim.set_tool(&"")
	_rod.visible = false
	var length := anim.play_use(&"fish_catch")
	if length <= 0.0:
		length = 2.0
	var hand := anim.hand_socket("L")
	_hand_fish = FishModel.make(StringName(fish.id), kg, 0.5)
	FishModel.set_swim(_hand_fish, 0.5, 11.0)
	if hand:
		hand.add_child(_hand_fish)
		# segurado pela boca: pende para baixo, de lado para a câmera
		_hand_fish.rotation = Vector3(-PI * 0.5, 0, PI * 0.5)
		_hand_fish.position = Vector3(0, -0.02, 0) + Vector3(0, -0.5, 0) * _hand_fish.scale.x * 0.0
	Sfx.play_3d(&"water_splash", player.global_position + player.facing() * 1.0, -6.0)
	catch_data = _make_catch()
	CatchLog.record(catch_data)
	Events.fish_caught.emit(catch_data)
	get_tree().create_timer(length * 0.7, false).timeout.connect(func() -> void:
		if is_instance_valid(self) and state == St.HOLD:
			_to_hold_pose()
			if _ui:
				_ui.show_catch(catch_data))


## Segura o peixe com as duas mãos na frente do peito (para olhar e "tirar a foto").
var _hold_between := false


func _to_hold_pose() -> void:
	var anim := player.animator()
	if anim.anim_length(&"fish_hold") <= 0.0 or not is_instance_valid(_hand_fish):
		return
	anim.set_pose(&"fish_hold")
	_hand_fish.reparent(self, true)
	_hold_between = true


func _hold_fish_process(delta: float) -> void:
	if not _hold_between or not is_instance_valid(_hand_fish):
		return
	var anim := player.animator()
	var l := anim.hand_socket("L")
	var r := anim.hand_socket("R")
	if l == null or r == null:
		return
	var lp := l.global_position
	var rp := r.global_position
	var dir := lp - rp
	if dir.length() < 0.05:
		return
	var sc := _hand_fish.scale
	var goal := Transform3D(Basis.looking_at(dir.normalized(), Vector3.UP) * Basis.from_scale(sc), (lp + rp) * 0.5 + Vector3.DOWN * 0.02)
	_hand_fish.global_transform = _hand_fish.global_transform.interpolate_with(goal, 1.0 - exp(-14.0 * delta))


func _make_catch() -> Dictionary:
	var wt := WorldTime.instance
	var kg := float(fish.kg)
	var scale_ok := player.inventory.count_of(&"scale") > 0
	return {"id": fish.id, "kg": snappedf(kg, 0.01), "cm": snappedf(float(fish.cm), 0.5), "fresh": 1.0,
		"kg_shown": snappedf(kg if scale_ok else kg * randf_range(0.9, 1.1), 0.1 if not scale_ok else 0.01),
		"exact": scale_ok, "day": wt.day if wt else 1, "hour": wt.hour if wt else 12.0,
		"place": Waters.place_name(_bob_pos), "water": water,
		"rig": "%s, %s" % [FishingGear.get_gear(rig.rod).get("name", ""), FishingGear.get_gear(bait_id).get("name", "")],
		"bait": String(bait_id)}


## Guardar no cooler (tem que estar perto e caber).
func keep_fish() -> bool:
	if state != St.HOLD:
		return false
	var c := _nearest_cooler()
	if c == null:
		Events.notify.emit("Cooler longe demais (traga para até 6 m) — ou solte o peixe")
		return false
	if float(catch_data.kg) > c.room_kg():
		Events.notify.emit("Não cabe mais peixe no cooler")
		return false
	var ml := FishSpecies.min_length(StringName(catch_data.id))
	if ml > 0.0 and float(catch_data.cm) < ml:
		Events.notify.emit("Abaixo da medida mínima (%d cm): a peixaria não compra. Melhor soltar." % int(ml))
	if not c.lid_open:
		c.set_lid(true)
	c.add_fish(catch_data)
	Sfx.play_3d(&"bag", c.global_position + Vector3.UP * 0.4, -6.0)
	Events.notify.emit("%s no cooler (%d peixes, %.1f kg)" % [FishSpecies.display_name(StringName(catch_data.id)), c.fish.size(), c.fish_kg()])
	get_tree().create_timer(1.0, false).timeout.connect(func() -> void:
		if is_instance_valid(c):
			c.set_lid(false))
	_after_hold()
	return true


## Devolver o peixe à água (pesque e solte: conta pontos de pescador esportivo).
func release_fish() -> void:
	if state != St.HOLD:
		return
	var anim := player.animator()
	var rel := anim.anim_length(&"fish_release") > 0.0
	anim.set_pose(&"")
	anim.play_use(&"fish_release" if rel else &"kneel_inspect")
	var at := player.global_position + player.facing() * 1.2
	var lv := Waters.level_at(at)
	if not is_nan(lv):
		at.y = lv
		Sfx.play_3d(&"water_splash", at, -10.0)
		_ripple(0.8)
	CatchLog.released(catch_data)
	Quests.on_released()
	Reputation.deed("solturas", player.global_position)
	Events.notify.emit("Soltou o %s. Volta a crescer no rio." % FishSpecies.display_name(StringName(catch_data.id)).to_lower())
	if not rel:
		_after_hold()
		return
	# agacha, põe o peixe na água, ele dá um rabanada e some
	if _ui:
		_ui.hide_catch()
	get_tree().create_timer(1.4, false).timeout.connect(func() -> void:
		if not is_instance_valid(self):
			return
		if is_instance_valid(_hand_fish):
			var fp := _hand_fish.global_position
			_hand_fish.queue_free()
			Sfx.play_3d(&"water_splash", fp, -8.0)
		_ripple(1.2))
	get_tree().create_timer(2.2, false).timeout.connect(func() -> void:
		if is_instance_valid(self) and state == St.HOLD:
			_after_hold())


## Lambari pequeno vira isca viva.
func make_livebait() -> void:
	if state != St.HOLD or String(catch_data.id) != "lambari":
		return
	player.inventory.add_item(&"livebait", 1, 100.0)
	Events.notify.emit("Lambari no balde: +1 isca viva")
	_after_hold()


func _after_hold() -> void:
	_hold_between = false
	if is_instance_valid(_hand_fish):
		_hand_fish.queue_free()
	_hand_fish = null
	catch_data = {}
	if _ui:
		_ui.hide_catch()
	var anim := player.animator()
	anim.set_tool(&"fishing_rod")
	var tn := anim.tool_node()
	if tn:
		tn.visible = false
	_rod.visible = true
	_back_to_ready()


func _nearest_cooler() -> Cooler:
	var best: Cooler = null
	var bd := 6.0
	for c in get_tree().get_nodes_in_group("coolers"):
		var cc := c as Cooler
		if cc.carried:
			continue
		var d := cc.global_position.distance_to(player.global_position)
		if d < bd:
			bd = d
			best = cc
	return best


# ---------------------------------------------------------------- fim

func set_reeling(on: bool) -> void:
	reeling = on


func set_drag(v: float) -> void:
	drag = clampf(v, 0.1, 1.0)


## Sai da pesca (recolhe a linha). Peixe na linha = perdido.
func finish(msg := "") -> void:
	if state == St.DONE:
		return
	if state == St.FIGHT:
		CatchLog.lost(String(fish.get("id", "")), float(fish.get("kg", 0.0)))
	state = St.DONE
	if is_instance_valid(_holder):
		_holder.queue_free()
	if msg != "":
		Events.notify.emit(msg)
	if is_instance_valid(player):
		var anim := player.animator()
		anim.set_tool(&"")
		anim.set_pose(&"")
		player.set("_busy", 0.0)
		var rigc := player.camera_rig()
		if rigc:
			rigc.lock_target = null
	if current == self:
		current = null
	Events.fishing_changed.emit(false)
	queue_free()

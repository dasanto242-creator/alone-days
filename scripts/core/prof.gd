class_name Prof
## Cronômetro leve por seção (só mede quando `enabled`): usado pela ferramenta de perfil
## (tools/perf_probe) para achar o que causa quadros lentos. Custo zero quando desligado.

static var enabled := false
static var _start := {}
static var frame := {}      # seção -> microssegundos neste quadro


static func begin(section: StringName) -> void:
	if enabled:
		_start[section] = Time.get_ticks_usec()


static func end(section: StringName) -> void:
	if enabled and _start.has(section):
		frame[section] = frame.get(section, 0) + Time.get_ticks_usec() - int(_start[section])


static func take() -> Dictionary:
	var f := frame
	frame = {}
	return f

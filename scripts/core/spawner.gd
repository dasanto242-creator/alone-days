extends Node
## Fila de criação com orçamento de tempo por quadro.
##
## Causa das travadas (medido com tools/perf_probe): ao chegar perto de uma cidade, todos os
## moradores eram criados no mesmo quadro (~40 personagens animados = mais de 1 s parado);
## a manada de cervos, a caravana e os eventos faziam o mesmo em escala menor. Agora quem
## precisa criar algo pesado põe na fila e a fila cria aos poucos, os mais perto primeiro,
## sem passar de ~3 ms por quadro (sempre pelo menos um).

const BUDGET_USEC := 3000

var _queue: Array = []        # [prioridade, Callable] (menor = antes)
var _dirty := false


## Agenda `job` (um Callable sem argumentos). prioridade menor sai antes (ex.: distância).
func enqueue(job: Callable, priority := 0.0) -> void:
	_queue.append([priority, job])
	_dirty = true


func pending() -> int:
	return _queue.size()


## Executa tudo agora (testes e telas de carregamento).
func flush() -> void:
	while not _queue.is_empty():
		_run_one()


func _process(_delta: float) -> void:
	if _queue.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	while not _queue.is_empty():
		_run_one()
		if Time.get_ticks_usec() - t0 > BUDGET_USEC:
			break


func _run_one() -> void:
	if _dirty:
		_queue.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		_dirty = false
	var job: Callable = _queue.pop_front()[1]
	if job.is_valid():
		job.call()

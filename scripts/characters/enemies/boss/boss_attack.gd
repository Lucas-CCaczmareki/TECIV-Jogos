extends Node
class_name BossAttack

# Um ataque do boss (TDD 09: "cada ataque é um método ou cena independente, sorteado por pesos
# conforme a fase"). Cada ataque é um nó filho de Attacks na cena do Boss: os valores ficam no
# Inspector. O Boss sorteia entre os liberados na fase atual (min_phase) e fora do cooldown.
#
# Para criar um ataque: estender esta classe e sobrescrever _perform(). Esperas SEMPRE com
# `if not await wait(t): return`: elas usam um Timer próprio (morre junto com o boss, então a
# corrotina nunca volta num boss já liberado) e devolvem false se o ataque foi cancelado
# (troca de fase, stun, morte). Movimento por frame: _physics_process do próprio ataque.

## Fase mínima pra entrar no sorteio (1 = desde o começo)
@export_range(1, 3) var min_phase := 1
## Peso no sorteio (maior = sai mais)
@export_range(0.0, 10.0, 0.1) var weight := 1.0
## Tempo (s) depois de usar antes de poder sair de novo
@export_range(0.0, 30.0, 0.1) var cooldown := 0.0

var boss: Boss
var _run_id := 0
var _running := false
var _cooldown_left := 0.0
var _timer: Timer

func _ready() -> void:
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.process_callback = Timer.TIMER_PROCESS_PHYSICS
	add_child(_timer)
	set_physics_process(false)

func _process(delta: float) -> void:
	_cooldown_left = maxf(_cooldown_left - delta, 0.0)

func is_available(phase: int) -> bool:
	return phase >= min_phase and weight > 0.0 and _cooldown_left <= 0.0

func is_running() -> bool:
	return _running

## O Boss chama e espera (await). Termina sozinho ou quando cancelado
func run(caster: Boss) -> void:
	boss = caster
	_run_id += 1
	var id := _run_id
	_running = true
	_cooldown_left = cooldown
	@warning_ignore("redundant_await")
	await _perform()
	# uma execução cancelada pode voltar depois (o Timer é o mesmo): não mexe na execução nova
	if id == _run_id:
		_running = false

## Interrompe o ataque (troca de fase, stun, morte). Quem cria coisas que precisam sumir
## (faixa de aviso, laser) sobrescreve, chama super() e limpa
func cancel() -> void:
	_run_id += 1
	_running = false
	_timer.stop()
	set_physics_process(false)

## Virtual: o ataque em si
func _perform() -> void:
	pass

## Espera t segundos (tempo de jogo). false = o ataque foi cancelado no meio
func wait(time: float) -> bool:
	var id := _run_id
	if time > 0.0:
		_timer.start(time)
		await _timer.timeout
	return id == _run_id and is_inside_tree()

## Valor da fase atual numa lista exportada (fase 1 = índice 0; lista curta repete o último)
func by_phase(values: Array):
	if values.is_empty():
		return null
	return values[clampi(boss.phase - 1, 0, values.size() - 1)]

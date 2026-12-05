extends Node2D
class_name TimedSpikes

# Espinhos em volta de um baú (os SpikeBarrier filhos deste nó). Resolver o puzzle (totens com tempo)
# abaixa os espinhos por pouco tempo: abaixados, não bloqueiam ninguém, mas o tempo é curto demais
# pro jogador chegar correndo. Ele manda o lobo (no menu, em slow motion) e troca de posição.
# Abrir o baú conclui o puzzle e deixa os espinhos abaixados de vez.
#
# No tempo curto a malha NÃO é refeita: a IA continua tratando o anel como obstáculo
# (o lobo entra pelo menu, andando sem malha).

signal layout_changed # os espinhos deixaram de bloquear: a Chunk refaz a malha

# ==============================================================================
# AJUSTES (editáveis no Inspector)
# ==============================================================================
@export var controller: PuzzleController
@export var chest: Chest
@export_range(0.2, 30.0, 0.1) var open_time := 1.0 # segundos de jogo (4x mais com o menu do lobo)

var is_open := false # abaixados por tempo limitado
var is_open_forever := false

var _timer: Timer
var _spikes: Array[SpikeBarrier] = []

# ==============================================================================
# CICLO DE VIDA
# ==============================================================================
func _ready() -> void:
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.timeout.connect(_close)
	add_child(_timer)

	for child in get_children():
		if child is SpikeBarrier:
			_spikes.append(child)
			_body_of(child).add_to_group("low_obstacle") # o tiro passa por cima (totens atrás deles)

	if controller == null or chest == null:
		push_error("TimedSpikes '%s' precisa de controller e chest." % name)
		return
	controller.solved.connect(_on_solved)
	chest.collected.connect(_on_chest_collected)
	# o controller só sabe se já foi concluído depois do _ready dele
	_restore.call_deferred()

func _restore() -> void:
	if controller.is_completed:
		open_forever()

# ==============================================================================
# ABRIR E FECHAR
# ==============================================================================
func open_for(duration: float) -> void:
	if is_open_forever:
		return
	is_open = true
	for spike in _spikes:
		spike.set_raised(false)
	_timer.start(duration)

func open_forever() -> void:
	if is_open_forever:
		return
	is_open_forever = true
	is_open = false
	_timer.stop()
	for spike in _spikes:
		spike.set_raised(false)
	layout_changed.emit()

# o tempo acabou sem o baú aberto: sobem e os totens apagam.
# Se o lobo estiver em cima de um espinho, o anti-prender dele tira
func _close() -> void:
	is_open = false
	for spike in _spikes:
		spike.set_raised(true)
	controller.reset_puzzle()

func _body_of(spike: SpikeBarrier) -> PhysicsBody2D:
	return spike.collision_shape.get_parent() as PhysicsBody2D

func _on_solved() -> void:
	open_for(open_time)

func _on_chest_collected(_actor: Node, _reward_type: int, _reward_id: StringName, _amount: float) -> void:
	open_forever()
	controller.complete()

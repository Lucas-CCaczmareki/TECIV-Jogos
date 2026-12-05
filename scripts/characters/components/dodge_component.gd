extends Node
class_name DodgeComponent

# Esquiva de um personagem (Player, lobo e, no futuro, inimigos). Cuida da parte comum:
# tempo, deslocamento, i-frames (Hurtbox), janela "no ar" (airborne: o esgoto não pega),
# atravessar corpos, empurrão e cooldown.
# O dono (Character pai) decide QUANDO esquivar e cuida do resto: custo (stamina/Vínculo),
# input, animação e efeitos. Ele chama start()/stop() e lê move_velocity() no _update_movement
# (chama pra baixo); o componente avisa início e fim por signal (avisa pra cima).
# Tempo do dono: Character._dodge_time_factor() (o lobo esquiva em tempo real no menu).

# ==============================================================================
# AJUSTES (editáveis no Inspector)
# ==============================================================================
## Duração da esquiva (s)
@export var duration: float = 0.6
## Distância percorrida (px). 0 = usa speed_mult
@export var distance: float = 0.0
## Com distance = 0: velocidade = get_speed() do dono × isso (acompanha os modificadores)
@export var speed_mult: float = 2.8
## Tempo depois do fim da esquiva até poder esquivar de novo (s)
@export var cooldown: float = 0.0

# Janelas em fração da esquiva (0 = início, 1 = fim)
@export_group("Janelas")
## Sem dano (a Hurtbox some) a partir desta fração
@export_range(0.0, 1.0) var iframe_start: float = 0.1
## ...até esta
@export_range(0.0, 1.0) var iframe_end: float = 0.9
## No ar (passa por cima do esgoto) a partir desta fração
@export_range(0.0, 1.0) var airborne_start: float = 0.1
## ...até esta
@export_range(0.0, 1.0) var airborne_end: float = 0.9

@export_group("Empurrão e corpos")
## Zera o empurrão que o dono estava sofrendo ao começar
@export var clear_knockback_on_start: bool = true
## Ignora empurrões novos durante a esquiva inteira
@export var ignore_knockback: bool = false
## Layers que o dono atravessa durante a esquiva (corpos de quem está no grupo abaixo)
@export_flags_2d_physics var phase_mask: int = 0
## Grupo cujos corpos ganham exceção de colisão (senão eles empurram quem esquiva)
@export var phase_group: StringName = &"enemy"
@export_group("")

# ==============================================================================
# SIGNALS
# ==============================================================================
signal started(direction: Vector2)
signal ended

# ==============================================================================
# ESTADO (somente leitura pra quem está de fora)
# ==============================================================================
var is_dodging := false
var is_invulnerable := false # dentro da janela de i-frames
var airborne := false # dentro da janela "no ar". O SewerHazard lê isso pelo dono
var direction := Vector2.ZERO
var elapsed := 0.0 # tempo de esquiva já percorrido (no tempo do dono)
var _cooldown_timer := 0.0
var _saved_mask := 0
var _phased: Array[Node] = []

@onready var owner_body: Character = get_parent() as Character

# ==============================================================================
# API (o dono chama)
# ==============================================================================
func can_start() -> bool:
	return not is_dodging and _cooldown_timer <= 0.0

## Começa a esquiva na direção dada (o dono já validou e cobrou o custo). false se não deu
func start(dir: Vector2) -> bool:
	if not can_start() or dir == Vector2.ZERO:
		return false
	is_dodging = true
	direction = dir.normalized()
	elapsed = 0.0
	_cooldown_timer = cooldown
	if clear_knockback_on_start:
		owner_body.knockback_velocity = Vector2.ZERO
	_set_phasing(true)
	started.emit(direction)
	return true

## Encerra agora (fim natural, stun, queda no esgoto, morte...). Restaura tudo
func stop() -> void:
	if not is_dodging:
		return
	is_dodging = false
	airborne = false
	_set_invulnerable(false)
	_set_phasing(false)
	ended.emit()

## Avança a esquiva e devolve a velocidade deste frame (zero quando acabou).
## O dono chama no _update_movement enquanto is_dodging
func step(delta: float) -> Vector2:
	if not is_dodging:
		return Vector2.ZERO
	var factor := owner_body._dodge_time_factor()
	elapsed += delta * factor
	var progress := elapsed / duration if duration > 0.0 else 1.0
	_set_invulnerable(progress >= iframe_start and progress < iframe_end)
	airborne = progress >= airborne_start and progress < airborne_end
	if progress >= 1.0:
		stop()
		return Vector2.ZERO
	return direction * _speed() * factor

func blocks_knockback() -> bool:
	return is_dodging and ignore_knockback

# ==============================================================================
# INTERNO
# ==============================================================================
func _physics_process(delta: float) -> void:
	# o cooldown só conta depois que a esquiva termina
	if not is_dodging and _cooldown_timer > 0.0:
		_cooldown_timer -= delta

func _speed() -> float:
	if distance > 0.0 and duration > 0.0:
		return distance / duration
	return owner_body.get_speed() * speed_mult

func _set_invulnerable(value: bool) -> void:
	if is_invulnerable == value: # evita um set_deferred por frame
		return
	is_invulnerable = value
	if owner_body.hurtbox:
		owner_body.hurtbox.set_detectable(not value)

# a layer do dono NÃO é removida: Rooms e outras Area2D precisam continuar o detectando.
# Pros corpos do grupo não o empurrarem, cada um ganha uma exceção de colisão
func _set_phasing(value: bool) -> void:
	if value:
		_saved_mask = owner_body.collision_mask
		owner_body.collision_mask &= ~phase_mask
		for body in get_tree().get_nodes_in_group(phase_group):
			if body is PhysicsBody2D and body != owner_body:
				(body as PhysicsBody2D).add_collision_exception_with(owner_body)
				_phased.append(body)
	else:
		owner_body.collision_mask = _saved_mask # restaura exatamente o que era antes
		for body in _phased:
			if is_instance_valid(body):
				(body as PhysicsBody2D).remove_collision_exception_with(owner_body)
		_phased.clear()

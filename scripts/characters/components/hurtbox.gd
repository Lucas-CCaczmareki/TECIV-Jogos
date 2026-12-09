extends Area2D
class_name Hurtbox

# recebe ataques no lugar do corpo
# não conhece o dono: só avisa por signal (chama pra baixo, avisa pra cima)
signal damaged(amount: float)
signal knockback_requested(impulse: Vector2)
signal stun_requested(duration: float)
## Golpe bloqueado (escudo do Tank, esfera do Sacerdote): sem dano, empurrão nem stun
signal hit_blocked(hit_dir: Vector2)
## A proteção total (esfera do Sacerdote) ligou ou desligou
signal guard_changed(active: bool)
## Quem atacou (grupo: "player" / "companion"), mesmo se o golpe foi bloqueado. Só dado, sem nó
## (aggro do inimigo)
signal hit_by(source: StringName)

var _guard_timer := 0.0 # tempo restante da proteção total (tempo de jogo)

func _ready() -> void:
	monitoring = false # só é detectada, não detecta ninguém
	set_process(false) # só roda enquanto tem proteção

# mesmo contrato do TDD 05: o ataque checa has_method("take_damage")
func take_damage(amount: float) -> void:
	receive_hit(amount)

## Golpe com direção (para onde o golpe vai). Ataques (AtkScene, Hitbox) usam esse.
## Devolve false se foi bloqueado: aí quem atacou não aplica empurrão nem stun.
## Quem chama Character.take_damage direto (Pulso temporal) passa por cima de tudo isso
## source: grupo de quem atacou ("" = desconhecido), repassado no hit_by
func receive_hit(amount: float, hit_dir := Vector2.ZERO, source := &"") -> bool:
	if source != &"":
		hit_by.emit(source)
	if blocks_hit(hit_dir):
		hit_blocked.emit(hit_dir)
		return false
	damaged.emit(amount)
	return true

## Virtual: o golpe vindo nessa direção é bloqueado? (escudo do Tank sobrescreve e chama super)
func blocks_hit(_hit_dir: Vector2) -> bool:
	return is_guarded()

## Proteção total por um tempo (esfera do Sacerdote). Chamar de novo renova
func set_guarded(duration: float) -> void:
	var was := is_guarded()
	_guard_timer = maxf(_guard_timer, duration)
	set_process(is_guarded())
	if is_guarded() != was:
		guard_changed.emit(is_guarded())

func is_guarded() -> bool:
	return _guard_timer > 0.0

func _process(delta: float) -> void:
	_guard_timer -= delta
	if _guard_timer <= 0.0:
		_guard_timer = 0.0
		set_process(false)
		guard_changed.emit(false)

func apply_knockback(impulse: Vector2) -> void:
	knockback_requested.emit(impulse)
	
# Liga/desliga a detecção por outras áreas (usado nas i-frames do dodge).
# deferido: pode ser chamado de dentro de callback de física, onde mexer em áreas é bloqueado
func set_detectable(value: bool) -> void:
	set_deferred("monitorable", value)

func stun(duration: float) -> void:
	stun_requested.emit(duration)

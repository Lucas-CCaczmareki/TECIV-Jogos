extends SoldierA
class_name Tank

# Tank (GDD 05, TDD 09): lento e muito resistente, com escudo frontal que bloqueia tiro,
# golpe e mordida que chegam pela frente (ShieldedHurtbox). Só leva dano pelas costas.
# Gira devagar pra encarar o alvo: o lobo atraindo ele (Atrair) expõe as costas pro jogador.
# O golpe é o do Soldado A (arma melee com aviso), mas só sai com o alvo na frente.
# O Pulso temporal (Character.take_damage direto) ignora o escudo.

# ==============================================================================
# AJUSTES (editáveis no Inspector)
# ==============================================================================
@export_group("Escudo")
## Velocidade (graus/s) com que gira pra encarar o alvo
@export var turn_speed_deg: float = 90.0
## Só golpeia com o alvo dentro desse cone (graus) à frente
@export var attack_arc_deg: float = 70.0
## Distância (px) do centro do corpo até o arco do escudo
@export var shield_radius: float = 95.0
@export var spark_color: Color = Color(1.0, 0.85, 0.4)
@export_group("")

# ==============================================================================
# ESTADO
# ==============================================================================
var facing := Vector2.LEFT
var _arc: ShieldArc
@onready var _shield := hurtbox as ShieldedHurtbox

# ==============================================================================
# CICLO DE VIDA
# ==============================================================================
func _ready() -> void:
	super()
	if _shield == null:
		push_error("Tank: o Hurtbox precisa do script ShieldedHurtbox.")
	else:
		_shield.hit_blocked.connect(_on_hit_blocked)
	_arc = ShieldArc.new()
	_arc.radius = shield_radius
	if _shield:
		_arc.arc_deg = _shield.shield_arc_deg
	add_child(_arc)
	_sync_shield()

func _update_movement(delta: float) -> void:
	_turn(delta)
	super(delta)
	_sync_shield()

# gira o facing em direção ao alvo, no máximo turn_speed por segundo (parado no stun/freeze)
func _turn(delta: float) -> void:
	if state == State.DEAD or state == State.STUN or state == State.FREEZE:
		return
	if not is_instance_valid(target) or state == State.IDLE:
		return
	var desired := global_position.direction_to(target.global_position)
	if desired.is_zero_approx():
		return
	var step := deg_to_rad(turn_speed_deg) * delta
	facing = facing.rotated(clampf(facing.angle_to(desired), -step, step)).normalized()

func _sync_shield() -> void:
	if _shield:
		_shield.facing = facing
	if _arc:
		_arc.global_position = _shield.global_position if _shield else global_position
		_arc.global_rotation = facing.angle()
		_arc.visible = state != State.DEAD

# ==============================================================================
# ATAQUE
# ==============================================================================
# além do alcance da arma, o alvo precisa estar na frente (o escudo vira junto)
func _has_target_in_attack_range() -> bool:
	if not super():
		return false
	var dir := global_position.direction_to(target.global_position)
	return absf(facing.angle_to(dir)) <= deg_to_rad(attack_arc_deg) * 0.5

# ==============================================================================
# ESCUDO
# ==============================================================================
func _on_hit_blocked(_hit_dir: Vector2) -> void:
	_arc.flash()
	var parent := get_parent()
	if parent:
		SkillFX.burst(parent, _arc.global_position + facing * shield_radius, spark_color, 12, 220.0)

## O golpe vindo de from_pos bateria no escudo? (IA do lobo usa pra só morder pelas costas)
func is_shielded_from(from_pos: Vector2) -> bool:
	if _shield == null:
		return false
	if _shield.is_guarded():
		return true
	if not _shield.shield_enabled:
		return false
	# mesma conta do ShieldedHurtbox, com o facing atual (o do escudo é sincronizado no frame)
	var from_dir := global_position.direction_to(from_pos)
	return from_dir.dot(facing) >= cos(deg_to_rad(_shield.shield_arc_deg) * 0.5) - 0.0001

# ==============================================================================
# ANIMAÇÃO
# ==============================================================================
# o sprite olha pro facing (que gira devagar), não pra direção do movimento
func _update_animation() -> void:
	var moving := state == State.CHASE and move_velocity.length_squared() > 1.0
	sprite.update_facing(facing)
	sprite.play_move(moving)

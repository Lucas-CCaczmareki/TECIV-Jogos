extends Enemy
class_name Bomber

# Bomber (GDD 05, TDD 09): corre até perto do alvo, para, avisa ("!", pisca e zona de perigo
# circular) e explode, morrendo junto. Morto antes (tiro, mordida, outra explosão), explode
# igual no lugar, depois de um pavio curto. A explosão (Explosion) fere jogador, lobo e
# inimigos: dá pra usar o Bomber contra os outros. Stun/freeze no pavio cancelam; depois
# ele tenta de novo. Só dropa item se morrer sem ter se explodido.

# ==============================================================================
# AJUSTES (editáveis no Inspector)
# ==============================================================================
@export_group("Explosão")
## Começa o pavio com o alvo a essa distância (px)
@export var trigger_distance: float = 110.0
@export var explosion_radius: float = 140.0
@export var explosion_damage: float = 60.0
@export var explosion_knockback: float = 650.0
## Quem a explosão atinge (hurtboxes do jogador, lobo e inimigos)
@export_flags_2d_physics var explosion_mask: int = 512 | 1024 | 2048
## Pavio (s) quando morre antes de explodir
@export var death_fuse: float = 0.15
@export var blink_color: Color = Color(1.0, 0.9, 0.3)
@export_group("")

# ==============================================================================
# NÓS E ESTADO
# ==============================================================================
@onready var sprite: DirectionalSprite = $AnimatedSprite2D

var _exploded := false
var _blink_timer := 0.0

# ==============================================================================
# CICLO DE VIDA
# ==============================================================================
func _update_movement(delta: float) -> void:
	super(delta)
	if state == State.DEAD or state == State.STUN or state == State.FREEZE:
		_update_animation()
		return
	if is_telegraphing:
		move_velocity = Vector2.ZERO
		_blink_timer -= delta
		if _blink_timer <= 0.0:
			_blink_timer = 0.12
			fx.flash(blink_color * 1.4, 0.1)
		_tick_telegraph(delta) # no fim: _on_telegraph_finished explode
	elif state == State.CHASE and is_instance_valid(target) \
			and global_position.distance_to(target.global_position) <= trigger_distance and _can_see(target):
		_start_fuse()
	_update_animation()

# ==============================================================================
# EXPLOSÃO
# ==============================================================================
func _start_fuse() -> void:
	move_velocity = Vector2.ZERO
	_blink_timer = 0.0
	_start_telegraph(global_position, global_position, explosion_radius)

func _on_telegraph_finished() -> void:
	if state != State.CHASE:
		_end_threat()
		return
	drop_table = null # se explodiu sozinho, não dropa
	_explode(global_position)
	health.take_damage(health.health) # morre junto (_on_died não explode de novo)

func _explode(pos: Vector2) -> void:
	if _exploded:
		return
	_exploded = true
	_end_threat()
	var context := get_parent() if get_parent() else self
	Explosion.spawn(context, pos, explosion_radius, explosion_damage, explosion_knockback, explosion_mask)

# morto antes de explodir: explode no lugar depois de um pavio curto
func _on_died() -> void:
	if not _exploded:
		_exploded = true
		var pos := global_position
		var context := get_parent()
		var radius := explosion_radius
		var dmg := explosion_damage
		var kb := explosion_knockback
		var mask := explosion_mask
		if context:
			# o Bomber some agora: o pavio fica num timer da árvore (função estática: não
			# depende do Bomber existir quando o timer acabar)
			context.get_tree().create_timer(death_fuse, false).timeout.connect(
				_explode_later.bind(context, pos, radius, dmg, kb, mask))
	super()

static func _explode_later(context: Node, pos: Vector2, radius: float, dmg: float, kb: float, mask: int) -> void:
	if is_instance_valid(context) and context.is_inside_tree():
		Explosion.spawn(context, pos, radius, dmg, kb, mask)

# ==============================================================================
# ANIMAÇÃO
# ==============================================================================
func _update_animation() -> void:
	if state == State.DEAD:
		return
	# só tem idle de lado (idle_left / idle_right): reto pra cima/baixo mantém o último lado
	sprite.update_facing_horizontal(move_velocity if move_velocity.length_squared() > 1.0 else Vector2.ZERO)
	var anim := StringName("idle_" + sprite.facing)
	if sprite.animation != anim or not sprite.is_playing():
		sprite.play(anim)

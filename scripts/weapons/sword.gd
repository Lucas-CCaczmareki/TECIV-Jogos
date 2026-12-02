extends MeleeWeapon

@export var slight_mov: float # avanço leve por golpe, será aplicado pelo dono
@export var slash_rotation_offset: float = 0.0 # o sprite do Slash aponta originalmente para a esquerda

func _ready() -> void:
	super()

func atk() -> void:
	if atk_scene == null or tip == null:
		push_warning("Sword: AtkScene ou Tip não configurado.")
		return

	# Direção vem de aim_at(), chamado pelo WeaponManager.
	var attack_direction := global_position.direction_to(aim_point)

	if attack_direction.is_zero_approx():
		attack_direction = Vector2.RIGHT.rotated(global_rotation)

	var attack_angle := attack_direction.angle()

	# Instancia a cena responsável pelo golpe
	var slash := atk_scene.instantiate() as AtkScene

	if slash == null:
		push_error("Sword: a cena de ataque precisa herdar de AtkScene.")
		return

	# Obtém a animação correspondente ao golpe
	var animation := slash.get_node_or_null("Area2D/AnimatedSprite2D") as AnimatedSprite2D

	if animation == null:
		push_error("Sword: AnimatedSprite2D não encontrado no Slash.")
		slash.free()
		return

	# Passa os atributos necessários para a AtkScene
	slash.set_damage(damage)
	slash.set_knockback_force(knockback_force)
	slash.set_target_mask(target_mask)
	slash.set_aim_point(aim_point)
	slash.set_stun_duration(stun_duration)

	# A posição da tip já é rotacionada pelo weapon pivot
	var spawn_position := tip.global_position

	# as rotações e posições da atk scene vem depois do movimento do personagem
	# Agora o golpe usa a posição calculada a partir do Tip.
	_spawn_atk(slash)

	slash.global_position = spawn_position
	slash.global_rotation = attack_angle + slash_rotation_offset

	# A rotação visual do Slash não deve inverter o knockback
	slash.direction = attack_direction

	atkInstance = slash

	# Seleciona o golpe atual do combo
	animation.play("slash_" + str(combo_count))
	# O avanço do combo continua sendo controlado pela MeleeWeapon.

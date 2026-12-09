extends Weapon
class_name MeleeWeapon

signal attack_started
signal attack_finished

@export_group("Combate")
@export var attack_range: float = 65.0 # alcance da arma, usado pelo inimigo para decidir quando atacar
@export var attack_duration: float = 0.3 # duração do ataque, independente do cooldown
@export var stun_duration: float = 0.0

@export_group("Combo")
@export var max_combo: int = 1
@export var combo_window: float = 0.75
@export var combo_damage_mult: Array[float] = [1.0]
@export var combo_knockback_mult: Array[float] = [1.0]
@export var combo_stun_mult: Array[float] = [1.0]
@export var combo_hitbox_mult: Array[float] = [1.0] # TODO: conferir se funciona direitinho pra todas armas

## Som do golpe (E13). As armas de fogo usam os nós FireSound/ReloadSound
@export var swing_sfx: SoundFx = preload("res://resources/sfx/swing.tres")
@export_group("Cena do Ataque")
@export var attack_animation_prefix: String = "slash_" # prefixo das animações: slash_1, thrust_1 etc.
@export var attack_rotation_offset: float = 0.0
# o sprite do Slash aponta originalmente para a esquerda
# O offset agora é genérico e pode ser configurado para cada arma.

var combo_count: int = 1
var comboTimer: float = 0.0
var in_combo: bool = false

var is_attacking: bool = false
var _attack_timer: float = 0.0 # controla quanto tempo o dono fica executando o ataque

func _ready() -> void:
	super()
	automatic = false # 1 clique por ataque
	sprite = $Sprite2D

func _process(delta: float) -> void:
	_atk_cooldown(delta) # 'delta' is the elapsed time since the previous frame.

	# O fim do ataque é independente do fim do cooldown
	if is_attacking:
		_attack_timer -= delta
		if _attack_timer <= 0.0:
			_finish_attack()

	if in_combo:
		comboTimer -= delta
		if comboTimer <= 0:
			combo_count = 1
			comboTimer = 0
			in_combo = false


func _atk_cooldown(delta: float) -> void:
	# Reutiliza a lógica de cooldown da classe Weapon
	# a AtkScene se destrói pelo próprio lifetime.
	# A MeleeWeapon controla somente o ataque e o cooldown.
	super._atk_cooldown(delta)

func _can_atk() -> bool:
	# Não permite outro ataque enquanto o atual estiver acontecendo
	# Também respeita os bloqueios definidos em Weapon
	return super._can_atk() and not is_attacking

# pro dono saber se um golpe sairia agora (ex: o inimigo só avisa o ataque se a arma está pronta)
func can_attack() -> bool:
	return _can_atk()

# Tamanho da área de dano do golpe e quanto tempo depois do try_attack() ela liga (frame de
# impacto da animação). O inimigo usa pra avisar a zona de perigo (telegraph). Lido da AtkScene
# uma vez (instancia sem pôr na árvore e libera)
var _hit_profile := {}

## {"size": Vector2 (px no mundo, x = ao longo do golpe), "delay": float (s)}
func hit_profile() -> Dictionary:
	if not _hit_profile.is_empty():
		return _hit_profile
	_hit_profile = {"size": Vector2(attack_range, attack_range), "delay": 0.0}
	if atk_scene == null:
		return _hit_profile
	var instance := atk_scene.instantiate() as Node2D
	if instance == null:
		return _hit_profile
	var shape_node := instance.get_node_or_null("Area2D/CollisionShape2D") as CollisionShape2D
	if shape_node and shape_node.shape:
		var size := shape_node.shape.get_rect().size * shape_node.scale.abs() * instance.scale.abs()
		_hit_profile["size"] = size * maxf(1.0, combo_hitbox_mult.max() if not combo_hitbox_mult.is_empty() else 1.0)
	var anim := instance.get_node_or_null("Area2D/AnimatedSprite2D") as AnimatedSprite2D
	var first_frame = instance.get("first_hit_frame")
	if anim and anim.sprite_frames and first_frame is int:
		var anim_name := StringName(attack_animation_prefix + "1")
		if not anim.sprite_frames.has_animation(anim_name):
			anim_name = StringName(attack_animation_prefix.trim_suffix("_"))
		if anim.sprite_frames.has_animation(anim_name):
			var fps := anim.sprite_frames.get_animation_speed(anim_name)
			if fps > 0.0:
				_hit_profile["delay"] = first_frame / fps
	instance.free()
	return _hit_profile

func _combo_count() -> void:
	# O combo avança a cada golpe executado, independentemente de acertar o alvo.
	comboTimer = combo_window # inicia o timer
	in_combo = true

	if combo_count < maxi(1, max_combo):
		combo_count += 1
	else:
		combo_count = 1 #começa em 1, 3 hits diferentes

func _get_combo_mult(values: Array[float]) -> float:
	var index := combo_count - 1

	if index < 0 or index >= values.size():
		return 1.0

	return maxf(values[index], 0.0)

func try_attack() -> void:
	# O dono solicita o ataque, a arma verifica se pode executar
	if not _can_atk():
		return

	# Tenta criar o golpe antes de consumir o cooldown.
	# Se a AtkScene estiver incorreta, o ataque não é iniciado.
	atkInstance = null
	atk()

	if not is_instance_valid(atkInstance):
		return

	# Inicia a duração do ataque
	# útil pra state machine do inimigo, que entra em State.ATTACK enquanto tá atacando
	# e volta pra State.CHASE no final.
	is_attacking = true
	_attack_timer = maxf(attack_duration, 0.0)

	# Inicia o cooldown independentemente da duração do ataque
	blocked_by_cooldown = true
	atk_cooldownTimer = maxf(atk_cooldown, 0.0)

	# Avisa o dono que o ataque começou
	attack_started.emit()

	# A implementação especializada instancia a AtkScene
	# Agora essa implementação está centralizada em atk(), na própria MeleeWeapon.
	_combo_count()

	if _attack_timer <= 0.0:
		_finish_attack()

func atk() -> void:
	if atk_scene == null or tip == null:
		push_warning("MeleeWeapon: AtkScene ou Tip não configurado.")
		return

	Audio.play_2d(swing_sfx, global_position, Audio.BUS_WEAPONS)
	# Direção vem de aim_at(), chamado pelo WeaponManager.
	var attack_direction := global_position.direction_to(aim_point)

	if attack_direction.is_zero_approx():
		attack_direction = Vector2.RIGHT.rotated(global_rotation)

	var attack_angle := attack_direction.angle()

	# Instancia a cena responsável pelo golpe
	var instance := atk_scene.instantiate()
	var slash := instance as AtkScene # dps troca de slash p um nome melhor. Isso vai ser usado pros 3 tipos de atk melee

	if slash == null:
		push_error("MeleeWeapon: a cena de ataque precisa herdar de AtkScene.")
		instance.free()
		return

	# Obtém a animação correspondente ao golpe
	var animation := slash.get_node_or_null("Area2D/AnimatedSprite2D") as AnimatedSprite2D

	if animation == null or animation.sprite_frames == null:
		push_error("MeleeWeapon: AnimatedSprite2D não encontrado na AtkScene.")
		slash.free()
		return

	# Seleciona o golpe atual do combo
	var animation_name := StringName(attack_animation_prefix + str(combo_count))

	# Armas com apenas um golpe também podem usar uma animação
	# sem número, como "thrust" em vez de "thrust_1".
	if not animation.sprite_frames.has_animation(animation_name) and max_combo == 1:
		animation_name = StringName(attack_animation_prefix.trim_suffix("_"))

	if not animation.sprite_frames.has_animation(animation_name):
		push_warning("MeleeWeapon: animação não encontrada: " + str(animation_name))
		slash.free()
		return

	# Passa os atributos necessários para a AtkScene
	slash.set_damage(roundi(damage * _get_combo_mult(combo_damage_mult)))
	slash.set_knockback_force(knockback_force * _get_combo_mult(combo_knockback_mult))
	slash.set_stun_duration(stun_duration * _get_combo_mult(combo_stun_mult))
	slash.set_target_mask(target_mask)
	slash.set_aim_point(aim_point)
	slash.source_group = _source_group()
	slash.set_hitbox_size_multiplier(
	_get_combo_mult(combo_hitbox_mult)
	)

	# A posição da tip já é rotacionada pelo weapon pivot
	var spawn_position := tip.global_position

	# as rotações e posições da atk scene vem depois do movimento do personagem
	# Agora o golpe usa a posição calculada a partir do Tip.
	_spawn_atk(slash)

	slash.global_position = spawn_position
	slash.global_rotation = attack_angle + attack_rotation_offset

	# A rotação visual do Slash não deve inverter o knockback
	slash.direction = attack_direction

	atkInstance = slash

	animation.play(animation_name)

	# O avanço do combo continua sendo controlado pela MeleeWeapon.

func _finish_attack() -> void:
	if not is_attacking:
		return

	is_attacking = false
	_attack_timer = 0.0

	# Avisa o dono que o ataque terminou
	attack_finished.emit()

func interrupt_attack() -> void:
	# Utilizado quando o ataque é interrompido por STUN/FREEZE
	if not is_attacking:
		return

	# Se a AtkScene ainda existir, interrompe também o golpe
	if is_instance_valid(atkInstance):
		if not atkInstance.is_queued_for_deletion():
			atkInstance.queue_free()

	# O cooldown não é cancelado.
	# Assim, uma interrupção não permite atacar imediatamente de novo.
	_finish_attack()

func is_target_in_range(target: Node2D) -> bool:
	if not is_instance_valid(target) or not is_instance_valid(tip):
		return false

	var tip_position: Vector2 = tip.global_position

	return tip_position.distance_squared_to(target.global_position) <= attack_range * attack_range

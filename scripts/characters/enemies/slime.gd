extends Enemy
class_name Slime

@export_group("Divisão")
@export_flags_2d_physics var spawn_block_mask: int = 1 # layers que bloqueiam o spawn (mesma da parede, a vision_ray do Enemy usa 1)
@export var split_generation: int = 0 # 0 = original, 1 = primeira divisão, 2 = última
@export var max_splits: int = 2 # quantas vezes pode dividir
@export var split_count: int = 2 # em quantos slimes ele se divide
@export var split_speed_by_generation: Array[float] = [1.0, 1.4, 1.8] # multiplicador de speed por geração
@export var split_health_by_generation: Array[float] = [1.0, 0.5, 0.25] # multiplicador de vida por geração
@export var split_damage_by_generation: Array[float] = [1.0, 0.6, 0.35] # multiplicador de dano por geração
@export var split_scale_mult: float = 0.75 # multiplicador de tamanho por geração
@export var split_spread: float = 90.0 # distância entre os filhos ao nascer
@export var drop_only_on_last_split: bool = false # se true, só a última geração dropa loot

@export var attack_cooldown: float = 1.0 # intervalo entre ataques
@export var attack_duration: float = 0.15 # duração da hitbox
# tempo entre o início da animação e o dano: é o aviso do ataque (Enemy.telegraph_time, 0,12 no Slime.tscn)
@export var attack_lunge_speed: float = 250.0 # velocidade do pulo pra frente enquanto a hitbox está ligada

@onready var attack_range: Area2D = $AttackRange
@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var hitbox: Hitbox = $Hitbox

var _attack_timer: float = 0.0 # controla o tempo entre ataques
var _active_timer: float = 0.0 # controla quanto tempo a hitbox do slime fica ligada no ataque
var _attack_direction: Vector2 = Vector2.RIGHT # direção do ataque atual (usada no lunge)
# vivos da mesma divisão (array compartilhado entre pai e filhos): só conta como derrotado
# quando o último morre
var _family: Array[int] = [1]
var was_hurt: bool = false
var is_attacking: bool = false
var _current_animation: StringName = &"" # controla a animação atual para evitar reinícios desnecessários

func _ready() -> void:
	super()
	hitbox.disable() # começa desabilitada, só hitta quando ta em perseguição
	sprite.animation_finished.connect(_on_animation_finished)

	# Cada geração é menor (o pow acumula: geração 2 = mult * mult)
	scale *= pow(split_scale_mult, split_generation)
	
	
	# A barra é filha do slime e herda a escala: acompanha o tamanho de cada geração
		
	# Vida da geração: muda a vida máxima do componente e enche a vida
	health.max_health = maxi(1, roundi(health.max_health * _gen_value(split_health_by_generation)))
	health.health = health.max_health
	health.health_changed.emit(health.health, health.max_health) # avisa a barra de vida
	# Dano da geração: reduz a força da hitbox nos slimes menores
	hitbox.damage = maxi(1, roundi(hitbox.damage * _gen_value(split_damage_by_generation)))
		
	_update_animation()

func _update_movement(delta: float) -> void:
	super(delta)

	# Morto: garante que nada fique ativo e não mexe mais na animação
	if state == State.DEAD:
		_cancel_attack()
		return

	# Durante o ataque: parado no windup, avança (lunge) enquanto a hitbox está ligada.
	# Durante o hurt: parado. (o Enemy move em direção ao alvo todo frame em CHASE)
	if is_attacking and _active_timer > 0.0:
		move_velocity = _attack_direction * attack_lunge_speed * scale.x
	elif is_attacking or was_hurt:
		move_velocity = Vector2.ZERO

	# Atualiza o cooldown do ataque
	_attack_timer = maxf(_attack_timer - delta, 0.0)

	_tick_attack(delta)

	# Só pode atacar enquanto estiver perseguindo
	if state == State.CHASE:
		try_attack()
	else:
		_cancel_attack()

	_update_animation()

# Avança os timers de windup (aviso do Enemy) e da hitbox
func _tick_attack(delta: float) -> void:
	if is_telegraphing:
		# Durante o windup continua mirando no alvo, assim um passinho pra trás não faz errar
		if is_attacking:
			_aim_at_target()

		_tick_telegraph(delta) # no fim chama _on_telegraph_finished (liga a hitbox)

	# Atualiza o tempo de ativação da hitbox
	if _active_timer > 0.0:
		_active_timer = maxf(_active_timer - delta, 0.0)

		if _active_timer <= 0.0:
			hitbox.disable()
			_end_threat() # o golpe acabou: a zona de perigo some

# fim do windup: o golpe sai
func _on_telegraph_finished() -> void:
	if not is_attacking:
		_end_threat()
		return
	hitbox.enable()
	_active_timer = attack_duration

# Para tudo que é do ataque: flag, timers e hitbox.
# Só mexe na hitbox se tinha algo rolando, pra não chamar disable() todo frame.
func _cancel_attack() -> void:
	if not (is_attacking or is_telegraphing or _active_timer > 0.0):
		return

	is_attacking = false
	_cancel_telegraph() # para o aviso e tira a zona de perigo
	_active_timer = 0.0
	hitbox.disable()

func take_damage(amount: int) -> void:
	super(amount)

	if state == State.DEAD:
		_cancel_attack()
		return

	was_hurt = true

	# Receber dano interrompe a animação de ataque
	_cancel_attack()

func try_attack() -> void:
	# so ataca se ta em estado de chase e o timer pra atacar ta zerado
	if state != State.CHASE or _attack_timer > 0.0:
		return

	# Não inicia outro ataque enquanto estiver atacando ou sofrendo dano
	if is_attacking or was_hurt:
		return

	# confere se a hitbox ta encostando com alguma hurtbox
	# usa um area2d auxiliar q n aplica dano pra isso
	if not _has_target_in_range():
		return

	_attack_timer = attack_cooldown

	is_attacking = true

	_aim_at_target()
	# aviso (windup): o pulo vai do slime na direção do alvo
	var lunge := _attack_direction * attack_lunge_speed * scale.x * attack_duration
	_start_telegraph(global_position, global_position + lunge, _attack_reach())
	#sprite.play("attack")

# direção do slime até o alvo + rotação do sprite
# o sprite é desenhado virado pra direita, então pra esquerda a gente espelha (flip_h)
# em vez de girar 180°, senão ele ficaria de cabeça pra baixo
func _aim_at_target() -> void:
	if not is_instance_valid(target):
		return

	_attack_direction = global_position.direction_to(target.global_position) # direção do slime até o alvo

	if _attack_direction.x < 0.0:
		sprite.flip_h = true
		sprite.rotation = (-_attack_direction).angle() # sprite espelhado aponta pra esquerda
	else:
		sprite.flip_h = false
		sprite.rotation = _attack_direction.angle() # rotaciona apenas durante o ataque em direção ao alvo

# raio da zona de perigo: metade da diagonal da AttackRange (no mundo)
func _attack_reach() -> float:
	var shape := attack_range.get_node_or_null("AttackShape") as CollisionShape2D
	if shape == null or shape.shape == null:
		return 30.0
	return shape.shape.get_rect().size.length() * 0.5 * absf(global_scale.x)

func _has_target_in_range() -> bool:
	if not is_instance_valid(target):
		return false

	var target_hurtbox := target.get_node_or_null("Hurtbox")
	if target_hurtbox == null:
		return false

	return attack_range.get_overlapping_areas().has(target_hurtbox)

func _update_animation() -> void:
	# Quem cuida da animação de morte é o Enemy
	if state == State.DEAD:
		return

	# lógica dos sprites de animação
	var next_animation: StringName = &"idle"

	# esse if mantém a animação se as flags de tomar dano e estar atacando ainda forem verdade
	if was_hurt:
		next_animation = &"hurt"
	elif is_attacking:
		next_animation = &"attack"

	# Evita reiniciar uma animação que já está tocando
	# ou seja, se elas ainda estavam tocando, n da update
	if _current_animation == next_animation:
		return

	_current_animation = next_animation

	# Restaura a orientação original fora do ataque
	if next_animation != &"attack":
		_reset_sprite_orientation()

	sprite.play(next_animation)
	sprite.set_frame_and_progress(0, 0.0) # garante que reinicia do frame 0 mesmo se a mesma animação já tinha terminado

func _reset_sprite_orientation() -> void:
	sprite.rotation = 0.0
	sprite.flip_h = false

# quando uma animação q n ta rodando em loop chega ao fim
# o sinal é emitido e essa função escuta ele
func _on_animation_finished() -> void:
	match sprite.animation:
		# usa o StringName (&"string") pra comparar strings de forma mais eficiente.
		&"attack":
			_cancel_attack() # garante que a hitbox não sobra ligada
			_reset_sprite_orientation()

		&"hurt":
			was_hurt = false
			_reset_sprite_orientation()

	# Libera a troca de animação no próximo update
	_current_animation = &""

# O Enemy usa get_speed() pra mover, então multiplicar aqui acelera a perseguição
func get_speed() -> float:
	return super() * _gen_value(split_speed_by_generation)

# pega o valor do array na geração atual (se faltar entrada, usa a última)
func _gen_value(values: Array[float]) -> float:
	if values.is_empty():
		return 1.0
	return values[mini(split_generation, values.size() - 1)]

func _on_died() -> void:
	# deferido porque a morte acontece dentro de callback de física, 
	# e aí o espaço físico não pode ser consultado
	_split.call_deferred() 
	super() # Enemy: state = DEAD, drop de loot e queue_free

func _split() -> void:
	if split_generation >= max_splits:
		return

	var packed := load(scene_file_path) as PackedScene
	var start_angle := randf() * TAU # sorteia o ângulo inicial pra não nascer sempre na mesma posição
	var child_scale := global_scale.x * split_scale_mult # tamanho que o filho vai ter

	for i in split_count:
		var child := packed.instantiate() as Slime
		child.split_generation = split_generation + 1
		child.persist_id = persist_id
		child._family = _family
		child.state = State.CHASE # já nasce perseguindo, sem pausa no IDLE

		var angle := start_angle + TAU * i / split_count
		var world_pos := _find_free_spawn_position(angle, child_scale)

		var parent_node := get_parent() as Node2D
		child.position = parent_node.to_local(world_pos) if parent_node else world_pos

		get_parent().add_child(child) # já estamos num call deferido


# Tenta spawnar na distância cheia, depois na metade, e por fim em cima do pai.
# Descarta posições com parede no caminho ou onde a shape do filho colidiria com o mundo.
func _find_free_spawn_position(angle: float, child_scale: float) -> Vector2:
	var space := get_world_2d().direct_space_state
	var col := get_node_or_null("FeetShape") as CollisionShape2D
	var dir := Vector2.RIGHT.rotated(angle)

	for dist: float in [split_spread, split_spread * 0.5]:
		var pos := global_position + dir * dist

		# parede entre o pai e o ponto (evita nascer do outro lado de uma parede fina)
		var ray := PhysicsRayQueryParameters2D.create(global_position, pos, spawn_block_mask)
		ray.exclude = [get_rid()]
		if not space.intersect_ray(ray).is_empty():
			continue

		# a shape do filho cabe nesse ponto?
		if col and col.shape:
			var query := PhysicsShapeQueryParameters2D.new()
			query.shape = col.shape
			query.transform = Transform2D(0.0, Vector2.ONE * child_scale, 0.0, pos + col.position * child_scale)
			query.collision_mask = spawn_block_mask
			query.exclude = [get_rid()]
			if not space.intersect_shape(query, 1).is_empty():
				continue

		return pos

	return global_position # nada livre: nasce onde o pai morreu (que era um lugar válido)

# chamado na morte, antes do _split (que é deferido): já conta os filhos que vão nascer
func _mark_defeated() -> void:
	if split_generation < max_splits:
		_family[0] += split_count
	_family[0] -= 1
	if _family[0] == 0:
		super()

# Só dropa loot na última geração, se a flag estiver ligada
func _drop_loot() -> void:
	if drop_only_on_last_split and split_generation < max_splits:
		return
	super()

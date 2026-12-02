extends Character
class_name Enemy

enum State { IDLE, CHASE, ATTACK, STUN, FREEZE, DEAD }
var state: State = State.IDLE # variavel state inicia idle

@export var detection_range: float = 1400.0
@export var lose_range_mult: float = 1.5 # só larga o alvo além de detection_range * isso (evita ficar alternando)
@export var path_refresh: float = 0.2 # de quanto em quanto tempo (s) recalcula a rota
@export var repath_distance: float = 8.0
@export var drop_table: DropTable

# Avanço (lunge) do ataque. Todo inimigo tem, mas o padrão é 0 = sem avanço.
# Ranged (ou quem não quer lunge) simplesmente não mexe nesses valores.
@export_group("Avanço do ataque")
@export var lunge_distance: float = 0.0 # distância que avança a cada golpe (0 = desligado)
@export var lunge_delay: float = 0.12 # tempo entre começar o ataque e iniciar o avanço
@export var lunge_duration: float = 0.15 # duração do movimento de avanço

@onready var health_bar: EnemyHealthBar = get_node_or_null("EnemyHealthBar")

var _has_path_target: bool = false
var _path_timer: float = 0.0
var _stun_timer: float = 0.0
var _freeze_timer: float = 0.0

# nomes com "lunge" de propósito: o Slime já tem o seu próprio _attack_direction
var _lunge_direction: Vector2 = Vector2.RIGHT
var _lunge_delay_timer: float = 0.0
var _lunge_remaining: float = 0.0

var nav_agent: NavigationAgent2D
var taunt_target: Node2D = null # skill Atrair do lobo seta isso
var target: Node2D = null
var vision_ray: RayCast2D

func _ready() -> void:
	super()
	
	if health_bar:
		health_bar.setup(health)
	
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	add_to_group("enemy") # cria um group chamado enemies
	
	# raio de visão criado por código (evita configurar o nó em toda cena de inimigo)
	vision_ray = RayCast2D.new() # usado pra desviar de obstáculos
	vision_ray.collision_mask = 1 	 # só enxerga o mundo (a princípio)
	add_child(vision_ray)
	
	nav_agent = NavigationAgent2D.new()
	nav_agent.path_desired_distance = 3.0 # diz o quao perto do ponto da rota conta como ter chegado
	nav_agent.target_desired_distance = 8.0
	
	#nav_agent.debug_enabled = true
	add_child(nav_agent)
	
	
func _update_movement(delta: float) -> void:
	_path_timer -= delta
	# se tá morto n se move
	if state == State.DEAD:
		move_velocity = Vector2.ZERO
		return
	# se tá vivo...
	target = _pick_target()
	
	# máquina de estados
	match state:
		State.IDLE:
			move_velocity = Vector2.ZERO
			# vê o alvo (distância + raio)? Começa a perseguir
			if target and _can_see(target):
				state = State.CHASE
		State.CHASE:
			if target == null or global_position.distance_to(target.global_position) > detection_range * lose_range_mult:
				state = State.IDLE
				move_velocity = Vector2.ZERO
				_has_path_target = false
				return
			_move_toward(target.global_position)
		State.ATTACK:
			# parado, a não ser pelo avanço (lunge). Quem decide QUANDO entrar/sair
			# do ATTACK é a classe filha (_enter_attack_state / _exit_attack_state)
			_update_lunge(delta)
		State.STUN:
			move_velocity = Vector2.ZERO
			_stun_timer -= delta

			if _stun_timer <= 0.0:
				_has_path_target = false
				state = State.CHASE
		State.FREEZE:
			move_velocity = Vector2.ZERO
			knockback_velocity = Vector2.ZERO
			_freeze_timer -= delta

			if _freeze_timer <= 0.0:
				_has_path_target = false
				state = State.CHASE
	
func _pick_target() -> Node2D:
	# se ta com taunt, retorna ele de alvo
	if is_instance_valid(taunt_target):
		return taunt_target
	
	var best_target: Node2D = null
	var best_dist: float = INF
		
	var targets := get_tree().get_nodes_in_group("player") + get_tree().get_nodes_in_group("companion")
	
	# calcula pro player/companion a distância
	# comportamento padrão, se n ta com taunt, foca oq ta mais perto
	for t in targets:
		# calcula a distância (pitágoras) sem fazer o quadrado pra poupar processamento
		var dist := global_position.distance_squared_to(t.global_position)
		if dist < best_dist:
			best_dist = dist
			best_target = t
			
	return best_target

# percepção: dentro do alcance E sem parede no meio
func _can_see(t: Node2D) -> bool:
	var to := t.global_position - global_position
	if to.length() > detection_range:
		return false

	return _has_clear_line_of_sight(t)

func _has_clear_line_of_sight(t: Node2D) -> bool:
	vision_ray.target_position = vision_ray.to_local(t.global_position)
	vision_ray.force_raycast_update() # atualiza o raio agora, não no próximo frame de física
	return not vision_ray.is_colliding() # se colide c/ parede no caminho, retorna false
	
# vai até pos seguindo a rota da malha. Cada tipo de inimigo só escolhe o destino
func _move_toward(pos: Vector2) -> void:
	# 1o frame: o mapa de navegação ainda não sincronizou, fica parado.
	if NavigationServer2D.map_get_iteration_id(nav_agent.get_navigation_map()) == 0:
		move_velocity = Vector2.ZERO
		return

	# Só recalcula se o alvo mudou suficientemente de posição
	if not _has_path_target or _path_timer <= 0.0:
		if not _has_path_target or nav_agent.target_position.distance_to(pos) >= repath_distance:
			nav_agent.target_position = pos
			_has_path_target = true

		_path_timer = path_refresh
	
	var next_pos := nav_agent.get_next_path_position()
	
	if nav_agent.is_navigation_finished():
		move_velocity = Vector2.ZERO
		return

	var offset := next_pos - global_position
	var delta := get_physics_process_delta_time()

	move_velocity = (offset / delta).limit_length(get_speed())

### Ataque / Lunge
# Helpers pra inimigos que atacam com arma (a arma avisa início e fim por signal).
# O Slime não usa isso (ataca por colisão, tem o lunge dele baseado em velocidade).

# Entra no estado ATTACK e trava a direção do avanço no início do golpe.
# Se o alvo se mover, o inimigo não muda o rumo no meio do golpe.
func _enter_attack_state() -> void:
	if state != State.CHASE:
		return

	state = State.ATTACK
	move_velocity = Vector2.ZERO

	if is_instance_valid(target):
		_lunge_direction = global_position.direction_to(target.global_position)

	_lunge_delay_timer = lunge_delay
	_lunge_remaining = lunge_distance

# Volta a perseguir quando o golpe termina.
func _exit_attack_state() -> void:
	_reset_lunge()

	if state == State.ATTACK:
		state = State.CHASE

		# Força atualização da navegação ao voltar a perseguir.
		_has_path_target = false
		_path_timer = 0.0

# Converte a distância desejada em velocidade. O movimento real continua
# sendo aplicado pelo Character.move_and_slide().
func _update_lunge(delta: float) -> void:
	move_velocity = Vector2.ZERO

	# sem lunge configurado (ex: ranged): não faz nada
	if lunge_distance <= 0.0 or lunge_duration <= 0.0 or delta <= 0.0:
		return

	# Aguarda um pouco antes do avanço, deixando o início do golpe visível
	if _lunge_delay_timer > 0.0:
		_lunge_delay_timer = maxf(_lunge_delay_timer - delta, 0.0)
		return

	if _lunge_remaining <= 0.0:
		return

	var lunge_speed := lunge_distance / lunge_duration
	var step := minf(lunge_speed * delta, _lunge_remaining)
	_lunge_remaining -= step

	move_velocity = _lunge_direction * (step / delta)

func _reset_lunge() -> void:
	_lunge_delay_timer = 0.0
	_lunge_remaining = 0.0
	move_velocity = Vector2.ZERO

# método virtual: interrompe qualquer ataque em andamento (stun, freeze, morte...).
# Quem tem arma/hitbox sobrescreve, chama super() e cancela o que for dele.
func _cancel_attack() -> void:
	_reset_lunge()

func stun(duration: float) -> void:
	if state == State.DEAD:
		return

	_cancel_attack() # tem que vir ANTES de mudar o state (o cancel pode emitir attack_finished)
	_stun_timer = maxf(_stun_timer, duration)
	state = State.STUN
	move_velocity = Vector2.ZERO

func freeze(duration: float) -> void:
	if state == State.DEAD:
		return

	_cancel_attack()
	_freeze_timer = maxf(_freeze_timer, duration)
	state = State.FREEZE
	move_velocity = Vector2.ZERO
	knockback_velocity = Vector2.ZERO

func _drop_loot() -> void:
	if drop_table == null:
		return
	
	var scene := drop_table.roll()
	if scene == null: # se n retornou nenhum item, n droppa nada
		return

	var pickup := scene.instantiate() as Node2D
	# Nasce como filho do WORLD
	# TODO: pode ser necessário fazer nascer como filho de um node "Pickups" no world,
	# caso seja necessário centralizar alguma lógica de gerência dos itens.
	get_parent().add_child.call_deferred(pickup)
	pickup.set_deferred("global_position", global_position)

func _on_died() -> void:
	_cancel_attack() # antes do DEAD, pelo mesmo motivo do stun
	state = State.DEAD
	_drop_loot()
	queue_free() # placeholder por enquanto, n droppa item e etc. Dps adiciona aq

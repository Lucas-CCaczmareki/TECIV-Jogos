extends Character

# ==============================================================================
# AJUSTES (editáveis no Inspector)
# ==============================================================================
@export var sprint_mult: float = 1.5

@export var dodge_cost: float = 60.0
@export var sprint_cost: float = 35.0

# A rolagem (duração, velocidade, cooldown, i-frames, atravessar inimigos) fica no nó
# DodgeComponent do Player.tscn. O tempo total entre esquivas é duração + cooldown
# (o cooldown só conta depois que a rolagem termina).
# Janela de invencibilidade, em % do progresso da rolagem (0.0 = início, 1.0 = fim).
# Com 8 frames, cada frame vale 0.125:
#   4 frames do meio (2 a 5): 0.25 → 0.75
#   5 frames do meio:         0.1875 → 0.8125
# ==============================================================================
# ESTADO
# ==============================================================================
# estados. ("Travado" continua sendo a flag can_move)
enum State { MOVE, SPRINT, DODGE, DEAD }
var state: State = State.MOVE # variavel

# somente leitura: derivados do estado, então não existe a chance de ficarem dessincronizados
var is_dodging: bool:
	get:
		return state == State.DODGE
var is_dead: bool:
	get:
		return state == State.DEAD
var is_invincible: bool: # usado pro dodge (janela de i-frames do DodgeComponent)
	get:
		return dodge_component.is_invulnerable
# no ar durante a rolagem: o esgoto não pega (SewerHazard lê isso)
var airborne: bool:
	get:
		return dodge_component.airborne
	set(value):
		dodge_component.airborne = value

var input_vector: Vector2 = Vector2.ZERO # Vector2 é parecido com std::pair<float, float>

var is_reloading: bool = false
var can_move: bool = true

# ==============================================================================
# NÓS
# ==============================================================================
@onready var sprite: DirectionalSprite = $Sprite
@onready var weapon_manager: WeaponManager = $WeaponManager
@onready var reload_bar: TextureProgressBar = $ReloadBar
@onready var weapon_pivot: Node2D = $WeaponPivot
@onready var inventory: Inventory = get_node_or_null("Inventory") as Inventory

# ==============================================================================
# SIGNALS
# ==============================================================================
signal dodge_started
signal dodge_ended

# ==============================================================================
# CICLO DE VIDA
# ==============================================================================
func _enter_tree() -> void:
	# adiciona uma etiqueta no nodo quando ele entra na scene tree
	# torna mais fácil pra nodos filhos encontrarem a referência e se conectar aos signals emitidos
	add_to_group("player")

func _ready() -> void:
	super() # conecta o signal do died no método
	dodge_component.ended.connect(_on_dodge_ended)
	weapon_manager.weapon_changed.connect(_on_weapon_changed)
	_on_weapon_changed(weapon_manager.get_weapon())
	
func _process(delta: float) -> void:
	# travado (menu do lobo): a arma não segue o mouse, que está comandando o lobo
	if not is_dead and can_move and weapon_manager.get_weapon() != null:
		weapon_manager.aim_at(get_global_mouse_position())
	
	_handle_weapon_input()
	_update_reloadBar(delta)


# ==============================================================================
# Dano
# ==============================================================================
# sobrescreve o do Character: sem dano durante as i-frames
func take_damage(amount: int) -> void:
	if is_invincible:
		return
	super(amount)
	
# ==============================================================================
# MOVIMENTO
# ==============================================================================
func _update_movement(delta: float) -> void:
	if is_stunned(): # respeita o invencibility frame pq nunca é setado se ta invencível
		if is_dodging:
			_end_dodge()
		move_velocity = Vector2.ZERO
		sprite.pause()
		return
		
	if is_dead or not can_move:
		move_velocity = Vector2.ZERO
		sprite.pause()
		if not is_dead:
			state = State.MOVE # travado não conta como sprint
		return
	
	# movimento WASD
	# get_action_strength retorna um valor entre [0, 1] se a tecla estiver pressionada
	input_vector.x = Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
	input_vector.y = Input.get_action_strength("move_down") - Input.get_action_strength("move_up") # -y = cima, +y = baixo
	input_vector = input_vector.normalized()
	
	# tem q ta segurando sprint E se movendo E ter stamina pra drenar
	var sprinting := (not is_dodging
		and Input.is_action_pressed("sprint")
		and input_vector != Vector2.ZERO
		and stamina.drain(sprint_cost, delta))
	
	if not is_dodging:
		state = State.SPRINT if sprinting else State.MOVE
		
	move_velocity = input_vector * get_speed() * (sprint_mult if sprinting else 1.0)
		
	_process_dodge(delta)
	_update_animation()

# ==============================================================================
# ESQUIVA
# ==============================================================================
# não ter i-frames é uma decisão de mecânica. Pelo menos por enquanto (21/08/26)
func _process_dodge(delta: float) -> void:
	# só é possível esquivar enquanto se move
	if input_vector != Vector2.ZERO:
		if Input.is_action_just_pressed("dodge") and dodge_component.can_start():
			if not stamina.spend(dodge_cost): 
				# confere o custo da esquiva, se for falso, n tem stamina ent n processa o dodge
				return 
				
			_start_dodge()
		
	if is_dodging:
		# fica imune ao hazard durante um momento do roll (janelas no DodgeComponent)
		var dodge_velocity := dodge_component.step(delta)
		# só aplica a velocidade da rolagem enquanto ela dura (sem frame extra no final)
		if dodge_component.is_dodging:
			move_velocity = dodge_velocity

func _start_dodge() -> void:
	if not dodge_component.start(input_vector):
		return
	dodge_started.emit()
	weapon_manager.set_weapon_visibility(false)
	
	state = State.DODGE
	sprite.facing = _get_dodge_animation_direction(input_vector)
	
	# estica/encolhe a animação pra caber exatamente na duração da rolagem
	var anim := "dodge_" + sprite.facing
	if sprite.sprite_frames.has_animation(anim):
		var anim_length := sprite.sprite_frames.get_frame_count(anim) / sprite.sprite_frames.get_animation_speed(anim)
		sprite.speed_scale = anim_length / dodge_component.duration

# encerra a rolagem agora (stun, troca de chunk, queda no esgoto). O fim natural também
# passa por _on_dodge_ended, que é quem restaura o player
func _end_dodge() -> void:
	dodge_component.stop()

func _on_dodge_ended() -> void:
	if state == State.DODGE:
		state = State.MOVE
	dodge_ended.emit()
	weapon_manager.set_weapon_visibility(true)
	sprite.speed_scale = 1.0

func _get_dodge_animation_direction(dir: Vector2) -> String:
	# avalia primeiro a direção X, então rolagens na diagonal usam essa animação
	if dir.x != 0:
		return "right" if dir.x > 0 else "left"
	
	# se só está se movendo em y, retorna cima ou baixo pra disparar essa animação
	return "down" if dir.y > 0 else "up"

# ==============================================================================
# ARMAS / RECARGA
# ==============================================================================

func _handle_weapon_input() -> void:
	# o próprio dono da arma gerencia os blocks do atk com as suas ações
	# ao invés de fazer a arma bloquear via signal igual tava antes.
	if is_dead or is_dodging or not can_move or is_stunned(): # not can move garante q o player n atira enquanto o menu lobo estiver aberto
		return
	if inventory and inventory.blocks_fire(): # o clique escolhe o item na roda, não atira
		return
	var weapon := weapon_manager.get_weapon()
	if weapon == null:
		return
	var wants_attack := Input.is_action_pressed("fire") if weapon.automatic else Input.is_action_just_pressed("fire")
	if wants_attack:
		weapon.try_attack()
	if Input.is_action_just_pressed("reload") and weapon is RangedWeapon:
		weapon.try_reload()

# marca _w como privado pq n vai usar o atributo aqui
func _on_weapon_changed(w: Weapon) -> void:
	_hide_reload_bar()
	if not w is RangedWeapon: # arma corpo a corpo (ou nenhuma) não recarrega
		return
	if not w.reload_started.is_connected(_reload_started):
		w.reload_started.connect(_reload_started)
	if not w.reload_finished.is_connected(_hide_reload_bar):
		w.reload_finished.connect(_hide_reload_bar)
	if not w.reload_cancelled.is_connected(_hide_reload_bar):
		w.reload_cancelled.connect(_hide_reload_bar)

# TODO (L2): a barra conta o tempo por conta própria. Se a recarga for cancelada
# (troca de arma), barra e arma dessincronizam. Quando a arma emitir um signal de
# fim/cancelamento da recarga, conectar em _hide_reload_bar() no lugar de contar delta
func _reload_started(reload_time: float) -> void:
	reload_bar.value = 0
	reload_bar.min_value = 0
	reload_bar.max_value = reload_time
	reload_bar.visible = true
	is_reloading = true
	
func _update_reloadBar(delta: float) -> void:
	if is_reloading:
		reload_bar.value += delta
		
func _hide_reload_bar() -> void:
	is_reloading = false
	reload_bar.visible = false


# ==============================================================================
# ANIMAÇÃO
# ==============================================================================
func _update_animation() -> void:
	if is_dodging:
		sprite.play_action("dodge")
	else:
		if can_move: # travado (menu do lobo): continua olhando pra onde estava
			sprite.update_facing(get_global_mouse_position() - global_position)

		# arma atrás do corpo só quando mirando para cima (sem mexer em z_index)
		weapon_pivot.show_behind_parent = (sprite.facing == "up")

		sprite.play_move(input_vector != Vector2.ZERO)

# ==============================================================================
# API PÚBLICA (chamada por outros sistemas)
# ==============================================================================
func set_can_move(value: bool) -> void:
	can_move = value
	if not value and is_dodging:
		# travar movimento cancela a rolagem
		_end_dodge()

# a rolagem pode ser imune a empurrão: DodgeComponent.ignore_knockback (Character.apply_knockback)

# ==============================================================================
# MORTE
# ==============================================================================
func _on_died() -> void:
	if is_dodging: _end_dodge()
	state = State.DEAD
	sprite.pause()
	_hide_reload_bar()
	move_velocity = Vector2.ZERO
	weapon_pivot.process_mode = Node.PROCESS_MODE_DISABLED # desabilita a gerência de armas
	weapon_manager.process_mode = Node.PROCESS_MODE_DISABLED

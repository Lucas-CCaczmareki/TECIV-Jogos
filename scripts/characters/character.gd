extends CharacterBody2D
class_name Character

# Base de Player, Companion e Enemy (TDD 05). Junta o que todo personagem tem:
# vida e stamina (componentes filhos), Hurtbox, empurrão (knockback), stun, efeitos
# visuais (CharacterFX), modificadores e a navegação pela malha (só quem anda sozinho).
# Os filhos definem o movimento em _update_movement() e PRECISAM chamar super() no _ready.

# ==============================================================================
# AJUSTES (editáveis no Inspector)
# ==============================================================================
@export var base_speed: float = 200.0
@export var knockback_friction: float = 600.0 # atrito c/ o chao. pesado move -, leve move +
@export_range (0.0, 1.0) var knockback_resistance: float = 0.0   # 0 = 0% = normal, 1 = 100% = imune (bosses).

@export_group("Damage Flash")
@export var damage_flash_target: CanvasItem
@export var damage_flash_duration: float = 0.4
@export var damage_flash_color: Color = Color(1.0, 0.15, 0.15)
@export var stun_fade_duration: float = 0.2
## Força do amarelo do stun (0-1)
@export_range(0.0, 1.0) var stun_visual_strength: float = 0.6

# Navegação pela malha: usada por quem anda sozinho (inimigos e lobo). O Player não usa
@export_group("Navegação")
@export var path_refresh: float = 0.2 # de quanto em quanto tempo (s) recalcula a rota
@export var repath_distance: float = 8.0
# Sons (E13): vazios até ter os arquivos. Os das ações (ataque, esquiva, uivo...) ficam no
# DirectionalSprite (action_sounds)
@export_group("Sons")
@export var hurt_sfx: SoundFx
@export var death_sfx: SoundFx
@export var footstep_sfx: SoundFx
## Segundos entre passos andando
@export var footstep_interval := 0.32
@export_group("")

# Máscara de luz dos personagens (camada 2D render 2, "Personagens"). O cenário fica na 1.
# O escurecimento do menu do lobo é uma luz que só afeta a camada 1, então personagens não
# escurecem, mas continuam recebendo as outras luzes (tochas, sol): basta a luz incluir a camada 2.
# Vale pra todo CanvasItem do personagem, inclusive os que entram depois (ex: armas)
const CHARACTER_LIGHT_MASK := 2

# ==============================================================================
# ESTADO
# ==============================================================================
var move_velocity: Vector2 = Vector2.ZERO # por padrão, vem sem movimento. Ai a classe especializada sobreescreve
var knockback_velocity: Vector2 = Vector2.ZERO

var modifiers: Dictionary = {
	"ammo_mult": 1.0,
	"cooldown_mult": 1.0,
	"speed_mult": 1.0,
	"bond_mult": 1.0,
	"infinite_ammo": false,
	"infinite_stamina": false,
}

# efeitos visuais (dano, stun, congelado...): todos pelo shader character_fx (CharacterFX)
var fx: CharacterFX
var _last_health: int = 0
var _character_stun_timer: float = 0.0
# lentidão temporária (Zona Congelada do boss). Separada do speed_mult, que é dos power-ups
var _slow_mult: float = 1.0
var _slow_timer: float = 0.0
var _footstep_timer := 0.0

var nav_agent: NavigationAgent2D
var _nav_anchor: Node2D # ponto que navega: os pés, não a origem do nó
var _has_path_target: bool = false
var _path_timer: float = 0.0

# ==============================================================================
# NÓS
# ==============================================================================
@onready var health: HealthComponent = $HealthComponent
@onready var stamina: StaminaComponent = $StaminaComponent
@onready var hurtbox: Hurtbox = get_node_or_null("Hurtbox") # opcional: o Slime (script antigo) ainda não tem. Quem tem precisa chamar o nó de "Hurtbox"
@onready var dodge_component: DodgeComponent = get_node_or_null("DodgeComponent") # opcional: quem esquiva (Player, lobo)

# ==============================================================================
# CICLO DE VIDA
# ==============================================================================
func _ready() -> void:
	# os filhos vão ser obrigados a chamar o super() aqui
	health.died.connect(_on_died)
	health.died.connect(func(): Audio.play_2d(death_sfx, global_position, Audio.BUS_CHARACTERS))

	# o componente avisa por signal, o dono (pai) é quem reage
	if hurtbox:
		hurtbox.damaged.connect(take_damage)
		hurtbox.knockback_requested.connect(apply_knockback)
		hurtbox.stun_requested.connect(stun)

	_last_health = health.health
	health.health_changed.connect(_on_health_changed)

	fx = CharacterFX.new(damage_flash_target) # aplica o shader de efeitos no sprite

	_use_character_light_mask(self)

func _physics_process(delta: float) -> void:
	var was_stunned := is_stunned() # guarda o estado antes de atualizar o timer
	_character_stun_timer = maxf(_character_stun_timer - _stun_delta(delta), 0.0)
	if was_stunned and not is_stunned():
		_end_stun_visual()

	_path_timer -= delta
	_slow_timer = maxf(_slow_timer - delta, 0.0)
	_update_movement(delta) # filhos usam isso pra definir move_velocity
	_decay_knockback(delta)
	velocity = move_velocity + knockback_velocity # combina direçãos do vet de movimento e knockback (podem se anular ou somar)
	move_and_slide()
	_tick_footsteps(delta)

func _tick_footsteps(delta: float) -> void:
	if footstep_sfx == null or move_velocity.length() < 20.0 or is_stunned():
		_footstep_timer = 0.0
		return
	_footstep_timer -= delta
	if _footstep_timer <= 0.0:
		_footstep_timer = footstep_interval
		Audio.play_2d(footstep_sfx, global_position, Audio.BUS_CHARACTERS)

func _use_character_light_mask(node: Node) -> void:
	if node is CanvasItem:
		(node as CanvasItem).light_mask = CHARACTER_LIGHT_MASK
	if not node.child_entered_tree.is_connected(_use_character_light_mask):
		node.child_entered_tree.connect(_use_character_light_mask)
	for child in node.get_children():
		_use_character_light_mask(child)

# ==============================================================================
# MÉTODOS VIRTUAIS (os filhos sobrescrevem)
# ==============================================================================
# método virtual, deve ser implementado pelos filhos
func _update_movement(_delta: float) -> void:
	pass

# define "método virtual" que as classes filhas devem sobre-escrever
func _on_died() -> void:
	push_warning("does nothing. must be overwritten")

func _update_animation() -> void:
	push_error("animation method must be overwritten on enemy")

# quanto o stun avança neste frame (o lobo conta em tempo real com o menu aberto)
func _stun_delta(delta: float) -> float:
	return delta

# quanto o tempo da esquiva corre (DodgeComponent): 1 = tempo de jogo.
# O lobo esquiva em tempo real com o menu aberto (câmera lenta)
func _dodge_time_factor() -> float:
	return 1.0

# ==============================================================================
# NAVEGAÇÃO
# ==============================================================================
# cria o agente de navegação. Chamar no _ready de quem anda pela malha
func _setup_navigation() -> void:
	# deslizar pelas paredes em qualquer ângulo (o padrão trava em batidas quase de frente)
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	wall_min_slide_angle = 0.0

	nav_agent = NavigationAgent2D.new()
	nav_agent.path_desired_distance = 3.0 # diz o quao perto do ponto da rota conta como ter chegado
	nav_agent.target_desired_distance = 8.0
	#nav_agent.debug_enabled = true

	# O agente calcula a rota a partir do pai. Quem colide com a parede são os pés (FeetShape),
	# que ficam bem abaixo da origem; se a rota partisse da origem, perto de uma parede a origem
	# já estaria "do outro lado" e o inimigo ficava empurrando a parede sem sair do lugar.
	_nav_anchor = self
	var feet := get_node_or_null("FeetShape") as Node2D
	if feet != null:
		_nav_anchor = Node2D.new()
		_nav_anchor.name = "NavAnchor"
		_nav_anchor.position = feet.position
		add_child(_nav_anchor)
	_nav_anchor.add_child(nav_agent)

# velocidade pra seguir a rota da malha até pos (zero se chegou ou se a malha não está pronta)
func _nav_velocity(pos: Vector2, speed: float) -> Vector2:
	# 1o frame: o mapa de navegação ainda não sincronizou, fica parado.
	if nav_agent == null or NavigationServer2D.map_get_iteration_id(nav_agent.get_navigation_map()) == 0:
		return Vector2.ZERO

	# Só recalcula se o alvo mudou suficientemente de posição, ou se a rota acabou longe do
	# alvo (ex: uma porta fechada cortava o caminho e depois abriu)
	if not _has_path_target or _path_timer <= 0.0:
		var stopped_short := nav_agent.is_navigation_finished() \
			and _nav_anchor.global_position.distance_to(pos) > nav_agent.target_desired_distance * 2.0
		if not _has_path_target or stopped_short or nav_agent.target_position.distance_to(pos) >= repath_distance:
			nav_agent.target_position = pos
			_has_path_target = true

		_path_timer = path_refresh

	var next_pos := nav_agent.get_next_path_position()

	if nav_agent.is_navigation_finished():
		return Vector2.ZERO

	var offset := next_pos - _nav_anchor.global_position
	var delta := get_physics_process_delta_time()

	return (offset / delta).limit_length(speed)

# ==============================================================================
# VIDA E DANO
# ==============================================================================
func take_damage(amount: int) -> void:
	health.take_damage(amount) # repassa pro componente de vida

func _on_health_changed(current: int, _maximum: int) -> void:
	# Só aplica o efeito quando a vida diminui
	if current < _last_health:
		_flash_damage()
		if current > 0:
			Audio.play_2d(hurt_sfx, global_position, Audio.BUS_CHARACTERS)

	_last_health = current

# Aplica o vermelho imediatamente e retorna gradualmente à cor original.
# Um dano novo cancela o flash anterior (o CharacterFX troca o tween)
func _flash_damage() -> void:
	fx.flash(damage_flash_color, damage_flash_duration)

# ==============================================================================
# KNOCKBACK
# ==============================================================================
### Sistema de KNOCKBACK
func apply_knockback(impulse: Vector2) -> void:
	if dodge_component and dodge_component.blocks_knockback():
		return # esquivando com ignore_knockback: o empurrão não pega
	# 1.0 (100%) - o quanto diminui(X% ex 40%)
	# se fizesse direto * o qnt diminui, ele moveria 40% só, não 60%.
	knockback_velocity = impulse * (1.0 - knockback_resistance)

# helper
func _decay_knockback(delta: float) -> void:
	## de.move_toward(para, passo)
	# quer ir pro 0,0 por que é um empurrao que para em algum momento
	# delta faz isso ser por frames.
	knockback_velocity = knockback_velocity.move_toward(Vector2.ZERO, knockback_friction * delta)

# ==============================================================================
# STUN
# ==============================================================================
func stun(duration: float) -> void:
	if duration <= 0.0:
		return

	var was_stunned := is_stunned()
	_character_stun_timer = maxf(_character_stun_timer, duration)

	# Só inicia o efeito visual quando entra em Stun
	if not was_stunned:
		_start_stun_visual()

func is_stunned() -> bool:
	return _character_stun_timer > 0.0

func _start_stun_visual() -> void:
	# Cancela qualquer fade anterior (o CharacterFX troca o tween do efeito)
	fx.set_effect(CharacterFX.STUN, stun_visual_strength)

func _end_stun_visual() -> void:
	# Retorna suavemente à cor original
	fx.set_effect(CharacterFX.STUN, 0.0, stun_fade_duration)

# ==============================================================================
# API PÚBLICA
# ==============================================================================
# getter que retorna o valor efetivo da speed
func get_speed() -> float:
	var slow := _slow_mult if _slow_timer > 0.0 else 1.0
	return base_speed * modifiers["speed_mult"] * slow

## Deixa lento por um tempo (mult < 1). Chamar de novo renova; vale o mais forte ativo
func apply_slow(mult: float, duration: float) -> void:
	_slow_mult = minf(_slow_mult, mult) if _slow_timer > 0.0 else mult
	_slow_timer = maxf(_slow_timer, duration)

# TODAS modificações (pra aplicar e pra voltar pro padrão) devem passar pelo set_modifier
# isso garante que os efeitos dos powerups são repassados pros componentes (nodos filhos)
func set_modifier(key: String, value) -> void:
	if not modifiers.has(key): # se a key colocada n existe
		push_warning("Modificador desconhecido: " + key)
		return

	modifiers[key] = value #seta o valor do modificar com o valor de entrada
	# avisa os filhos que são responsáveis por alguma lógica afetada pelo mod
	# ex: estamina infinita. Quando esse mod tá on tem que avisar o StaminaComponent
	match key:
		"infinite_stamina":
			# se o filho tem stamina (NOT NULL), atualiza
			if stamina: stamina.infinite = value
		# ir acoplando os novos casos aqui

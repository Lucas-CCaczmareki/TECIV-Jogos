extends Node2D
class_name ShieldBubble

# Bolha do Proteger (GDD 09): fica sobre o personagem enquanto o escudo do HealthComponent
# durar. Some quando o escudo quebra (com um flash) ou quando o tempo acaba.
# Também serve pra esfera do Sacerdote (attach_guard): segue a proteção total do Hurtbox
# (set_guarded) e pisca a cada golpe bloqueado.
# Visual procedural: troque o _draw por um sprite quando houver arte.

const COLOR := Color(0.5, 0.93, 1.0)

var radius := 60.0 # px na tela
var color := COLOR
var _health: HealthComponent
var _hurtbox: Hurtbox # esfera do Sacerdote: segue a proteção do Hurtbox, não o escudo de vida
var _flash := 0.0

## Uma bolha por personagem: reaproveita a que já existe (Proteger de novo só renova)
static func attach(character: Character) -> ShieldBubble:
	var existing := character.get_node_or_null("ShieldBubble") as ShieldBubble
	if existing:
		return existing
	var bubble := ShieldBubble.new()
	bubble.name = "ShieldBubble"
	bubble._health = character.health
	_fit(bubble, character)
	character.add_child(bubble)
	return bubble

## Esfera da proteção total do Hurtbox (Sacerdote). Some quando a proteção acaba
static func attach_guard(character: Character, bubble_color: Color) -> ShieldBubble:
	var existing := character.get_node_or_null("GuardBubble") as ShieldBubble
	if existing:
		return existing
	var bubble := ShieldBubble.new()
	bubble.name = "GuardBubble"
	bubble._hurtbox = character.hurtbox
	bubble.color = bubble_color
	_fit(bubble, character)
	character.add_child(bubble)
	return bubble

# centro e raio pela HurtShape do personagem
static func _fit(bubble: ShieldBubble, character: Character) -> void:
	var hurt_shape := character.get_node_or_null("Hurtbox/HurtShape") as CollisionShape2D
	if hurt_shape:
		# soma a posição do nó Hurtbox (no Tank ele fica no meio do corpo, não nos pés)
		bubble.position = (hurt_shape.get_parent() as Node2D).position + hurt_shape.position
		var rect := hurt_shape.shape as RectangleShape2D
		if rect:
			bubble.radius = rect.size.length() * 0.5 * character.global_scale.x + 8.0

func _ready() -> void:
	Lighting.unshaded_tree(self) # informação de jogo: visível no escuro
	z_index = 5
	scale = Vector2.ONE / get_parent().global_scale.abs() # raio em px da tela
	if _health:
		_health.shield_changed.connect(_on_shield_changed)
	if _hurtbox:
		_hurtbox.guard_changed.connect(_on_guard_changed)
		_hurtbox.hit_blocked.connect(_on_hit_blocked)
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.15)

func _process(delta: float) -> void:
	_flash = maxf(_flash - delta * 5.0, 0.0)
	queue_redraw() # pulso

func _draw() -> void:
	var pulse := 1.0 + sin(Time.get_ticks_msec() / 200.0) * 0.03
	draw_circle(Vector2.ZERO, radius * pulse, Color(color, 0.12 + _flash * 0.3))
	draw_arc(Vector2.ZERO, radius * pulse, 0.0, TAU, 64, Color(color, 0.8), 3.0 + _flash * 3.0, true)

func _on_shield_changed(current: int) -> void:
	if current > 0:
		return
	_health.shield_changed.disconnect(_on_shield_changed)
	_break()

func _on_guard_changed(active: bool) -> void:
	if active:
		return
	_hurtbox.guard_changed.disconnect(_on_guard_changed)
	_hurtbox.hit_blocked.disconnect(_on_hit_blocked)
	_break()

func _on_hit_blocked(_hit_dir: Vector2) -> void:
	_flash = 1.0

func _break() -> void:
	name = "ShieldBubbleBreaking" # um Proteger novo cria outra bolha
	SkillFX.burst(get_parent().get_parent(), global_position, color, 24, 200.0)
	var tween := create_tween().set_parallel()
	tween.tween_property(self, "scale", scale * 1.3, 0.2)
	tween.tween_property(self, "modulate:a", 0.0, 0.2)
	tween.chain().tween_callback(queue_free)

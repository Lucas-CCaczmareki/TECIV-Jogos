extends Area2D
class_name WeaponPickup

@export var weapon_scene: PackedScene
## Som de pegar (E13)
@export var pickup_sfx: SoundFx = preload("res://resources/sfx/weapon_pickup.tres")
## Pega com o botão de interagir (mostra o prompt, como o baú). Desligado: pega só de encostar
@export var require_interact := true
## Somem junto quando a arma é pega (ex.: o brilho de tesouro posto em cima)
@export var hide_with: Array[Node] = []

var _player: Node2D
var _input_down := false

@onready var _prompt: InteractionPrompt = get_node_or_null("InteractionPrompt") as InteractionPrompt

func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	if _prompt:
		_prompt.set_shown(false)

func _unhandled_input(event: InputEvent) -> void:
	if not require_interact:
		return
	if event.is_action_pressed("interact") and not event.is_echo():
		if not _input_down:
			_input_down = true
			if _player != null:
				_pick(_player)
				get_viewport().set_input_as_handled()
	elif event.is_action_released("interact"):
		_input_down = false

func _on_body_entered(body: Node2D) -> void:
	if not body.is_in_group("player"):
		return
	if not require_interact:
		_pick(body)
		return
	_player = body
	if _prompt:
		_prompt.set_shown(true)

func _on_body_exited(body: Node2D) -> void:
	if body == _player:
		_player = null
		if _prompt:
			_prompt.set_shown(false)

func _pick(body: Node2D) -> void:
	if weapon_scene == null:
		push_error("WeaponPickup '%s' não tem uma cena de arma configurada." % name)
		return

	var weapon_manager := body.get_node_or_null("WeaponManager") as WeaponManager
	if weapon_manager == null:
		push_error("WeaponPickup '%s' não encontrou o WeaponManager do jogador." % name)
		return

	if weapon_manager.grant_weapon(weapon_scene):
		Audio.play_2d(pickup_sfx, global_position)
		set_deferred("monitoring", false)
		if _prompt:
			_prompt.set_shown(false)
		for node in hide_with:
			if is_instance_valid(node):
				node.queue_free()
		queue_free()

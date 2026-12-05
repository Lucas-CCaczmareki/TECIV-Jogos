extends Area2D
class_name Chest

signal collected(actor: Node, reward_type: RewardType, reward_id: StringName, amount: float)

enum RewardType {WEAPON, POWER_UP}

@export var reward_type: RewardType = RewardType.WEAPON
@export var reward_id: StringName
@export var amount: float = 1.0
@export var open_animation: StringName = &"open"

var is_collected := false
var _player: Node2D
var _input_down := false
var _id: StringName

@onready var _animated_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var _prompt: InteractionPrompt = $InteractionPrompt

func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	_prompt.set_shown(false)

	_id = Game.persistent_id(self)
	if Game.is_consumed(_id): # já foi aberto: não volta
		is_collected = true
		queue_free()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("interact") and not event.is_echo():
		if not _input_down:
			_input_down = true
			if _player != null and not is_collected:
				_collect()
				get_viewport().set_input_as_handled()
	elif event.is_action_released("interact"):
		_input_down = false

func _collect() -> void:
	if not is_instance_valid(_player):
		return

	var actor := _player # guarda a referência antes de desativar a colisão

	is_collected = true
	_prompt.set_shown(false)

	collected.emit(actor, reward_type, reward_id, amount)
	Events.object_consumed.emit(_id)
	set_deferred("monitoring", false)

	if _animated_sprite.sprite_frames.has_animation(open_animation):
		_animated_sprite.play(open_animation)
		await _animated_sprite.animation_finished

	queue_free()

func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("player") and not is_collected:
		_player = body
		_prompt.set_shown(true)

func _on_body_exited(body: Node2D) -> void:
	if body == _player:
		_player = null
		_prompt.set_shown(false)

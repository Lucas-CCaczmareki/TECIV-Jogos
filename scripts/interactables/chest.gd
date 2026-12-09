extends Area2D
class_name Chest

signal collected(actor: Node, reward_type: RewardType, reward_id: StringName, amount: float)

enum RewardType {WEAPON, POWER_UP}

@export var reward_type: RewardType = RewardType.WEAPON
@export var reward_id: StringName
@export var amount: float = 1.0
@export var open_animation: StringName = &"open"
## Som de abrir (E13)
@export var open_sfx: SoundFx = preload("res://resources/sfx/chest_open.tres")
@export_group("Recompensa")
## Arma dada ao abrir (Revolver, Shotgun, Smg, Sniper em scenes/combat/weapons). Vazio: nenhuma
@export var weapon_scene: PackedScene
@export var weapon_name := "" # mostrado no aviso
## Power-up permanente dado ao abrir: arraste um de resources/items (cartucheira, coldre_extra,
## elo_reforcado, runa_extra). Pode vir junto com a arma. Vazio: nenhum
@export var item: ItemData # só permanentes
## Habilidade do lobo liberada ao abrir (entra num slot vazio, se houver)
@export_enum("nenhuma", "swap", "taunt", "restrain", "protect") var wolf_skill: String = "nenhuma"
@export_group("")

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
	Audio.play_2d(open_sfx, global_position)

	_grant(actor) # antes do signal: quem salva checkpoint ao abrir já leva a recompensa
	collected.emit(actor, reward_type, reward_id, amount)
	Events.object_consumed.emit(_id)
	set_deferred("monitoring", false)

	if _animated_sprite.sprite_frames.has_animation(open_animation):
		_animated_sprite.play(open_animation)
		await _animated_sprite.animation_finished

	queue_free()

func _grant(actor: Node) -> void:
	if weapon_scene != null:
		var weapon_manager := actor.get_node_or_null("WeaponManager") as WeaponManager
		if weapon_manager == null:
			push_error("Chest '%s' não encontrou o WeaponManager do jogador." % name)
		elif weapon_manager.grant_weapon(weapon_scene):
			Events.progress_notice.emit("Nova arma: %s" % weapon_name)
	if wolf_skill != "nenhuma" and wolf_skill != "":
		var skill := Game.get_wolf_skill(StringName(wolf_skill))
		Game.unlock_wolf_skill(StringName(wolf_skill))
		if skill:
			Events.progress_notice.emit("Habilidade do lobo: %s" % skill.display_name)
	if item != null:
		if item.type != ItemData.Type.PERMANENT:
			push_warning("Chest '%s': só power-up permanente vem de baú." % name)
			return
		Game.add_permanent(item.id)
		Events.progress_notice.emit("Power-up permanente: %s" % item.display_name)

func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("player") and not is_collected:
		_player = body
		_prompt.set_shown(true)

func _on_body_exited(body: Node2D) -> void:
	if body == _player:
		_player = null
		_prompt.set_shown(false)

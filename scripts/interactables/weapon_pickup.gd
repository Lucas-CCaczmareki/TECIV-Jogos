extends Area2D
class_name WeaponPickup

@export var weapon_scene: PackedScene
## Som de pegar (E13)
@export var pickup_sfx: SoundFx = preload("res://resources/sfx/weapon_pickup.tres")
func _ready() -> void:
	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node2D) -> void:
	if not body.is_in_group("player"):
		return
	if weapon_scene == null:
		push_error("WeaponPickup '%s' não tem uma cena de arma configurada." % name)
		return

	var weapon_manager := body.get_node_or_null("WeaponManager") as WeaponManager
	if weapon_manager == null:
		push_error("WeaponPickup '%s' não encontrou o WeaponManager do jogador." % name)
		return

	if weapon_manager.grant_weapon(weapon_scene):
		Audio.play_2d(pickup_sfx, global_position)
		queue_free()

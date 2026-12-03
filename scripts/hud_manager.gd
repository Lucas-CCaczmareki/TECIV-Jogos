extends CanvasLayer

@export var ammo_hud_scene: PackedScene
@export var character_hud_scene: PackedScene
@export var player_portrait: Texture2D
@export var companion_portrait: Texture2D
## Mostra os valores nas barras (debug). Em jogo, F3 alterna.
@export var show_numbers := false

@export var crosshair_texture: Texture2D

var ammo_hud: Control
var player_hud: CharacterHUD
var companion_hud: CharacterHUD
var _weapon: Weapon

func _ready() -> void:
	if crosshair_texture:
		# o ponto de clique é o centro da mira
		Input.set_custom_mouse_cursor(crosshair_texture, Input.CURSOR_ARROW, crosshair_texture.get_size() / 2.0)
	ammo_hud = ammo_hud_scene.instantiate()
	add_child(ammo_hud)

	var row := HBoxContainer.new()
	row.position = Vector2(20, 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 36)
	add_child(row)
	player_hud = _create_character_hud(row, player_portrait)
	companion_hud = _create_character_hud(row, companion_portrait, Color(0.2, 0.62, 0.86), Color(0.5, 0.93, 1.0))
	companion_hud.hide() # só aparece quando o lobo entra no jogo

func _create_character_hud(parent: Node, portrait: Texture2D, stamina_color := Color(0.25, 0.47, 0.22), accent := Color(0.95, 0.82, 0.45)) -> CharacterHUD:
	var hud := character_hud_scene.instantiate() as CharacterHUD
	hud.portrait_texture = portrait
	hud.stamina_color = stamina_color
	hud.accent_color = accent
	parent.add_child(hud)
	hud.set_show_numbers(show_numbers)
	return hud

# devolve o cursor normal ao sair do jogo (ex: voltar pro menu)
func _exit_tree() -> void:
	Input.set_custom_mouse_cursor(null)

func bind_player(player: Character) -> void:
	player_hud.bind(player.health, player.stamina)

func bind_companion(companion: Character) -> void:
	companion_hud.bind(companion.health, companion.stamina)
	companion.command_cooldown_started.connect(companion_hud.start_cooldown)
	companion_hud.show()

func _unhandled_key_input(event: InputEvent) -> void:
	if event.pressed and not event.echo and event.keycode == KEY_F3:
		show_numbers = not show_numbers
		player_hud.set_show_numbers(show_numbers)
		companion_hud.set_show_numbers(show_numbers)

func _process(delta: float) -> void:
	pass
	
func bind_weapon(w: Weapon) -> void:
	# essa função é chamada através do sinal de troca de arma
	# quando troca, desconecta o sinal da instancia de arma anterior da hud
	# e conecta o signal da nova arma
	if _weapon != null and is_instance_valid(_weapon) and _weapon.ammo_changed.is_connected(ammo_hud._update_ammo):
		_weapon.ammo_changed.disconnect(ammo_hud._update_ammo)
	if _weapon != null and is_instance_valid(_weapon) and _weapon is RangedWeapon:
		_weapon.reload_started.disconnect(player_hud.start_cooldown)
		_weapon.reload_finished.disconnect(player_hud.stop_cooldown)
		_weapon.reload_cancelled.disconnect(player_hud.stop_cooldown)
	player_hud.stop_cooldown()
	
	_weapon = w
	if _weapon == null:
		ammo_hud.hide()
		return

	ammo_hud.show()
	w.ammo_changed.connect(ammo_hud._update_ammo)
	if w is RangedWeapon:
		w.reload_started.connect(player_hud.start_cooldown)
		w.reload_finished.connect(player_hud.stop_cooldown)
		w.reload_cancelled.connect(player_hud.stop_cooldown)
	ammo_hud._update_ammo(w.ammo, w.capacity)
	(ammo_hud.get_node("VBoxContainer/WeaponImg")).texture = (w.get_node("Sprite2D")).texture

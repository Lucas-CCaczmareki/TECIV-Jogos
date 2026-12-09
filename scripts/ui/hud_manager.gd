extends CanvasLayer

# Contém todas as telas sobrepostas do jogo (TDD 02/12): HUD, pause, controles,
# inventário e game over. Também decide quando o jogo pausa por causa delas.

@export var ammo_hud_scene: PackedScene
@export var character_hud_scene: PackedScene
@export var pause_screen_scene: PackedScene
@export var controls_screen_scene: PackedScene
@export var sound_screen_scene: PackedScene
@export var inventory_screen_scene: PackedScene
@export var game_over_screen_scene: PackedScene
@export var wolf_menu_hud_scene: PackedScene
@export var player_portrait: Texture2D
@export var companion_portrait: Texture2D
## Mostra os valores nas barras (debug). Em jogo, F3 alterna.
@export var show_numbers := false

@export var crosshair_texture: Texture2D

@export_group("Avisos (checkpoint e progresso)")
@export var checkpoint_text := "Checkpoint salvo"
@export var checkpoint_notice_time := 1.8 # tempo inteiro na tela, sem contar os fades
@export_group("")

const CONSUMABLE_HUD := preload("res://scenes/ui/ConsumableHUD.tscn")

var ammo_hud: AmmoHUD
var consumable_hud: ConsumableHUD
var item_wheel: ItemWheel # roda de itens (segurar o E)
var _inventory: Inventory
var player_hud: CharacterHUD
var companion_hud: CharacterHUD
var pause_screen: PauseScreen
var controls_screen: ControlsScreen
var sound_screen: SoundScreen
var inventory_screen: InventoryScreen
var game_over_screen: GameOverScreen
var wolf_menu_hud: WolfMenuHUD
var dialogue_screen: DialogueScreen
var _dialogue_open := false
var _game_hud: Control # tudo que some quando o inventário abre
var _checkpoint_label: Label
var _progress_label: Label # abaixo do de checkpoint: o último totem mostra os dois
var _notice_tweens := {} # Label -> Tween
var _weapon: Weapon
var _weapon_manager: WeaponManager
var _game_over := false
var _wolf_menu_open := false
var _game_hud_tween: Tween
## Brilho da HUD de jogo com o menu do lobo aberto (GDD: visível, porém escurecida)
@export var wolf_menu_hud_dim := Color(0.55, 0.55, 0.55)

func _ready() -> void:
	# as telas precisam funcionar com o jogo pausado; a HUD de jogo não (ex: cooldown do retrato)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_game_hud = Control.new()
	_game_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_game_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_game_hud.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_game_hud)

	ammo_hud = ammo_hud_scene.instantiate()
	_game_hud.add_child(ammo_hud)
	consumable_hud = CONSUMABLE_HUD.instantiate()
	_game_hud.add_child(consumable_hud)

	var row := HBoxContainer.new()
	row.position = Vector2(20, 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 36)
	_game_hud.add_child(row)
	player_hud = _create_character_hud(row, player_portrait)
	companion_hud = _create_character_hud(row, companion_portrait, Color(0.2, 0.62, 0.86), Color(0.5, 0.93, 1.0))
	companion_hud.hide() # só aparece quando o lobo entra no jogo
	_game_hud.add_child(BossBar.new()) # some sozinha até um boss começar (Events.boss_started)
	# dicas de controle: fora da HUD de jogo pra não escurecer junto no menu do lobo
	add_child(TutorialPopup.new())
	item_wheel = ItemWheel.new()
	add_child(item_wheel)

	# por cima da HUD de jogo (que fica escurecida) e por baixo das telas
	wolf_menu_hud = wolf_menu_hud_scene.instantiate()
	wolf_menu_hud.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(wolf_menu_hud)

	pause_screen = pause_screen_scene.instantiate()
	add_child(pause_screen)
	pause_screen.resume_pressed.connect(_resume)
	pause_screen.controls_pressed.connect(_open_controls)
	pause_screen.sound_pressed.connect(_open_sound)
	pause_screen.restart_pressed.connect(Game.restart.bind(true))
	pause_screen.quit_pressed.connect(Game.go_to_menu)

	inventory_screen = inventory_screen_scene.instantiate()
	add_child(inventory_screen)

	game_over_screen = game_over_screen_scene.instantiate()
	add_child(game_over_screen)
	game_over_screen.continue_pressed.connect(Game.respawn)
	game_over_screen.menu_pressed.connect(Game.go_to_menu)

	# conversas e cutscenes no meio do jogo (Events.dialogue_requested)
	dialogue_screen = DialogueScreen.new()
	add_child(dialogue_screen)
	Events.dialogue_requested.connect(_on_dialogue_requested)

	# por último: fica por cima e recebe o ESC antes do pause
	controls_screen = controls_screen_scene.instantiate()
	add_child(controls_screen)
	controls_screen.closed.connect(pause_screen.focus_default)
	sound_screen = sound_screen_scene.instantiate()
	add_child(sound_screen)
	sound_screen.closed.connect(pause_screen.focus_default)

	Events.run_failed.connect(_on_run_failed)
	_create_notices()
	Events.checkpoint_saved.connect(_show_checkpoint_notice)
	Events.progress_notice.connect(_show_progress_notice)
	_set_crosshair(true)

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

# mira só durante a gameplay; nas telas, a seta normal
func _set_crosshair(value: bool) -> void:
	if value and crosshair_texture:
		# o ponto de clique é o centro da mira
		Input.set_custom_mouse_cursor(crosshair_texture, Input.CURSOR_ARROW, crosshair_texture.get_size() / 2.0)
	else:
		Input.set_custom_mouse_cursor(null)

# mira de skill do lobo sobre um alvo válido: a mira fica na cor do Vínculo
var _valid_crosshair: Texture2D

func _set_aim_cursor(valid: bool) -> void:
	if not valid or crosshair_texture == null:
		_set_crosshair(true)
		return
	if _valid_crosshair == null:
		var image := crosshair_texture.get_image()
		if image.is_compressed():
			image.decompress()
		image.convert(Image.FORMAT_RGBA8)
		for y in image.get_height():
			for x in image.get_width():
				var c := image.get_pixel(x, y)
				image.set_pixel(x, y, Color(0.5, 0.93, 1.0, c.a))
		_valid_crosshair = ImageTexture.create_from_image(image)
	Input.set_custom_mouse_cursor(_valid_crosshair, Input.CURSOR_ARROW, _valid_crosshair.get_size() / 2.0)

func bind_player(player: Character) -> void:
	player_hud.bind(player.health, player.stamina)
	_weapon_manager = player.get_node_or_null("WeaponManager") as WeaponManager
	_inventory = player.get_node_or_null("Inventory") as Inventory
	consumable_hud.bind(_inventory)
	item_wheel.bind(_inventory)

func bind_companion(companion: Character) -> void:
	companion_hud.bind(companion.health, companion.stamina)
	companion.command_cooldown_started.connect(companion_hud.start_cooldown)
	companion_hud.show()

	var controller := companion.get_node("WolfCommandController") as WolfCommandController
	wolf_menu_hud.bind(companion.stamina, companion.equipped_skill_info())
	wolf_menu_hud.set_dodge_cost(companion.dodge_cost)
	companion.skills_changed.connect(func(): wolf_menu_hud.bind(companion.stamina, companion.equipped_skill_info()))
	controller.opened.connect(_on_wolf_menu_opened)
	controller.closed.connect(_on_wolf_menu_closed)
	controller.open_failed.connect(wolf_menu_hud.show_warning.bind("Vínculo insuficiente"))
	controller.action_failed.connect(wolf_menu_hud.show_warning)
	controller.aim_started.connect(wolf_menu_hud.show_aim)
	controller.aim_ended.connect(wolf_menu_hud.hide_aim)
	controller.aim_target_changed.connect(_set_aim_cursor)
	controller.context_changed.connect(wolf_menu_hud.set_context)
	wolf_menu_hud.skill_pressed.connect(controller.use_skill)
	wolf_menu_hud.close_pressed.connect(controller.close)

func _on_wolf_menu_opened() -> void:
	_wolf_menu_open = true
	wolf_menu_hud.open()
	_fade_game_hud(wolf_menu_hud_dim)

func _on_wolf_menu_closed() -> void:
	_wolf_menu_open = false
	wolf_menu_hud.close()
	_fade_game_hud(Color.WHITE)

func _fade_game_hud(color: Color) -> void:
	if _game_hud_tween:
		_game_hud_tween.kill()
	_game_hud_tween = create_tween().set_ignore_time_scale(true)
	_game_hud_tween.tween_property(_game_hud, "modulate", color, 0.15)

# ==============================================================================
# AVISOS (checkpoint salvo e progresso de puzzle)
# ==============================================================================
func _create_notices() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 6 # acima do fade da troca de mapa (ChunkManager usa 5)
	add_child(layer)
	_checkpoint_label = _create_notice_label(layer, checkpoint_text, 20.0)
	_progress_label = _create_notice_label(layer, "", 48.0)

func _create_notice_label(layer: CanvasLayer, text: String, top: float) -> Label:
	var label := Label.new()
	label.text = text
	label.modulate.a = 0.0
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_color", Color(0.95, 0.82, 0.45))
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	layer.add_child(label)
	# canto superior direito (o esquerdo tem as barras); cresce pra esquerda se o texto mudar
	label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 20)
	label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	label.offset_top = top
	label.offset_bottom = top
	return label

func _show_checkpoint_notice() -> void:
	Audio.play_ui(Audio.checkpoint_saved)
	_show_notice(_checkpoint_label)

func _show_progress_notice(text: String) -> void:
	_progress_label.text = text
	_show_notice(_progress_label)
	Audio.play_ui(Audio.notice)

func _show_notice(label: Label) -> void:
	if _notice_tweens.has(label):
		_notice_tweens[label].kill()
	var tween := create_tween().set_ignore_time_scale(true)
	tween.tween_property(label, "modulate:a", 1.0, 0.2)
	tween.tween_interval(checkpoint_notice_time)
	tween.tween_property(label, "modulate:a", 0.0, 0.5)
	_notice_tweens[label] = tween

# ==============================================================================
# TELAS
# ==============================================================================
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_on_back()
	elif event.is_action_pressed("inventory"):
		get_viewport().set_input_as_handled()
		if inventory_screen.visible:
			_close_inventory()
		else:
			_open_inventory()

func _unhandled_key_input(event: InputEvent) -> void:
	if event.pressed and not event.echo and event.keycode == KEY_F3:
		show_numbers = not show_numbers
		player_hud.set_show_numbers(show_numbers)
		companion_hud.set_show_numbers(show_numbers)

# ESC: fecha a tela de cima; sem nenhuma aberta, pausa
func _on_back() -> void:
	if _game_over or _dialogue_open:
		return
	if inventory_screen.visible:
		_close_inventory()
	elif pause_screen.visible:
		_resume()
	else:
		_open_pause()

# telas que pausam fecham a roda de itens (e devolvem a velocidade do jogo)
func _close_item_wheel() -> void:
	if is_instance_valid(_inventory) and _inventory.wheel_open:
		_inventory.close_wheel(false)

func _open_pause() -> void:
	_close_item_wheel()
	get_tree().paused = true
	_set_crosshair(false)
	Audio.play_ui(Audio.ui_open)
	pause_screen.open(Game.objective)

func _resume() -> void:
	Audio.play_ui(Audio.ui_close)
	pause_screen.hide()
	get_tree().paused = false
	_set_crosshair(true)

func _open_controls() -> void:
	controls_screen.open()

func _open_sound() -> void:
	sound_screen.open()

func _open_inventory() -> void:
	if _game_over or get_tree().paused or _wolf_menu_open or _dialogue_open:
		return
	_close_item_wheel()
	get_tree().paused = true
	_set_crosshair(false)
	_game_hud.hide() # mockup do GDD: vida/stamina e armas somem com o inventário
	Audio.play_ui(Audio.ui_open)
	inventory_screen.open(_weapon_manager)

func _close_inventory() -> void:
	Audio.play_ui(Audio.ui_close)
	inventory_screen.hide()
	_game_hud.show()
	get_tree().paused = false
	_set_crosshair(true)

# ==============================================================================
# DIÁLOGO
# ==============================================================================
func _on_dialogue_requested(data: Resource, tag: StringName) -> void:
	var dialogue := data as DialogueData
	if dialogue == null or _game_over:
		return
	while dialogue_screen.visible: # uma de cada vez (inclusive dica do lobo): espera a atual fechar
		await dialogue_screen.visibility_changed
	if _game_over:
		return
	var pauses := dialogue.pause_game
	_dialogue_open = pauses
	if pauses:
		_close_item_wheel()
		get_tree().paused = true
		_set_crosshair(false)
		_game_hud.hide()
	var choice := await dialogue_screen.play(dialogue)
	if pauses:
		_dialogue_open = false
		_game_hud.show()
		if not _game_over:
			get_tree().paused = false
			_set_crosshair(true)
	Events.dialogue_finished.emit(tag, choice)

func _on_run_failed(reason: StringName) -> void:
	_game_over = true
	Audio.play_ui(Audio.game_over)
	pause_screen.hide()
	inventory_screen.hide()
	controls_screen.hide()
	get_tree().paused = true
	_set_crosshair(false)
	wolf_menu_hud.close()
	game_over_screen.open(reason)

# ==============================================================================
# ARMA
# ==============================================================================
func bind_weapon(w: Weapon) -> void:
	# essa função é chamada através do sinal de troca de arma
	# quando troca, desconecta o sinal da instancia de arma anterior da hud
	# e conecta o signal da nova arma (a AmmoHUD cuida dos dela)
	if _weapon != null and is_instance_valid(_weapon) and _weapon is RangedWeapon:
		_weapon.reload_started.disconnect(player_hud.start_cooldown)
		_weapon.reload_finished.disconnect(player_hud.stop_cooldown)
		_weapon.reload_cancelled.disconnect(player_hud.stop_cooldown)
	player_hud.stop_cooldown()

	_weapon = w
	ammo_hud.bind_weapon(w)
	if w is RangedWeapon:
		w.reload_started.connect(player_hud.start_cooldown)
		w.reload_finished.connect(player_hud.stop_cooldown)
		w.reload_cancelled.connect(player_hud.stop_cooldown)

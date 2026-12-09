extends Node

# Autoload Audio (E13): toca os efeitos sonoros e a música. Não guarda estado de jogo, só toca o
# que pedem (chamada direta, como o Game). Os sons do mundo vêm de um pool de
# AudioStreamPlayer2D (pausam com o jogo); os da interface e a música não pausam.
#
# Mixagem (default_bus_layout.tres): Master > Music, Ambience, SFX > (Weapons, Characters, World, UI).
# Os sons globais da interface ficam nos exports desta cena (scenes/core/Audio.tscn).

const BUS_MUSIC := &"Music"
const BUS_AMBIENCE := &"Ambience"
const BUS_WEAPONS := &"Weapons"
const BUS_CHARACTERS := &"Characters"
const BUS_WORLD := &"World"
const BUS_UI := &"UI"
const BUS_MASTER := &"Master"
const BUS_SFX := &"SFX"

## Buses que o jogador ajusta no menu de som (Geral, Música, Ambiente, Efeitos)
const VOLUME_BUSES: Array[StringName] = [BUS_MASTER, BUS_MUSIC, BUS_AMBIENCE, BUS_SFX]
const SETTINGS_PATH := "user://settings.cfg"

@export var pool_size_2d := 32
@export var pool_size_ui := 8
@export var music_fade := 1.0

@export_group("Interface")
@export var ui_click: SoundFx
@export var ui_hover: SoundFx
@export var ui_open: SoundFx ## pause, inventário, controles
@export var ui_close: SoundFx
@export var dialogue_open: SoundFx
@export var dialogue_blip: SoundFx ## letra da máquina de escrever (toca a cada poucas letras)
@export var notice: SoundFx ## aviso no canto (item enviado pro inventário, progresso)
@export var wolf_menu_open: SoundFx ## menu do lobo: tempo desacelerando
@export var wolf_menu_close: SoundFx
@export var game_over: SoundFx
@export var checkpoint_saved: SoundFx ## checkpoint salvo (tocado pelo HudManager)
@export_group("")

var _pool_2d: Array[AudioStreamPlayer2D] = []
var _pool_ui: Array[AudioStreamPlayer] = []
var _started := {} # player -> tempo em que começou (o mais antigo é reaproveitado)
var _music: AudioStreamPlayer
var _ambience: AudioStreamPlayer
var _base_db := {} # bus -> volume da mixagem (default_bus_layout.tres); o slider soma em cima
var _volumes := {} # bus -> volume escolhido pelo jogador (0..1)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var world_sounds := Node.new()
	world_sounds.name = "World"
	world_sounds.process_mode = Node.PROCESS_MODE_PAUSABLE # pausa junto com o jogo
	add_child(world_sounds)
	for i in pool_size_2d:
		var p := AudioStreamPlayer2D.new()
		world_sounds.add_child(p)
		_pool_2d.append(p)
	for i in pool_size_ui:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool_ui.append(p)
	_music = _make_loop_player(BUS_MUSIC)
	_ambience = _make_loop_player(BUS_AMBIENCE)
	_load_volumes()
	# clique e hover de todos os botões do jogo, sem precisar ligar um por um
	get_tree().node_added.connect(_on_node_added)

## Som no mundo, com posição (atenua com a distância da câmera)
func play_2d(sfx: SoundFx, at: Vector2, default_bus := BUS_WORLD) -> void:
	if not _valid(sfx):
		return
	var p := _take(_pool_2d, sfx) as AudioStreamPlayer2D
	p.global_position = at
	p.max_distance = sfx.max_distance
	_start(p, sfx, default_bus)

## Som da interface (não pausa, sem posição)
func play_ui(sfx: SoundFx) -> void:
	if not _valid(sfx):
		return
	_start(_take(_pool_ui, sfx), sfx, BUS_UI)

## Troca a música com fade (null para)
func play_music(stream: AudioStream) -> void:
	_crossfade(_music, stream)

func play_ambience(stream: AudioStream) -> void:
	_crossfade(_ambience, stream)

# ==============================================================================
# VOLUME (menu de som)
# ==============================================================================
## Volume escolhido pelo jogador para o bus (0..1). 1 = a mixagem padrão do jogo
func get_volume(bus: StringName) -> float:
	return _volumes.get(bus, 1.0)

## Muda o volume do bus (0..1, por cima da mixagem padrão) e salva em user://settings.cfg
func set_volume(bus: StringName, value: float, save := true) -> void:
	var idx := AudioServer.get_bus_index(bus)
	if idx < 0:
		return
	value = clampf(value, 0.0, 1.0)
	_volumes[bus] = value
	AudioServer.set_bus_volume_db(idx, _base_db.get(bus, 0.0) + linear_to_db(maxf(value, 0.0001)))
	AudioServer.set_bus_mute(idx, value <= 0.0)
	if save:
		_save_volumes()

func _load_volumes() -> void:
	for bus in VOLUME_BUSES:
		var idx := AudioServer.get_bus_index(bus)
		if idx >= 0:
			_base_db[bus] = AudioServer.get_bus_volume_db(idx)
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH) # sem arquivo: tudo em 1
	for bus in VOLUME_BUSES:
		set_volume(bus, cfg.get_value("audio", String(bus), 1.0), false)

func _save_volumes() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH) # mantém outras seções que existirem
	for bus in _volumes:
		cfg.set_value("audio", String(bus), _volumes[bus])
	cfg.save(SETTINGS_PATH)

func _valid(sfx: SoundFx) -> bool:
	return sfx != null and sfx.stream != null

# player livre; sem livre (ou com o som no limite de vozes), o mais antigo
func _take(pool: Array, sfx: SoundFx) -> Node:
	var same: Array = pool.filter(func(p): return p.playing and p.stream == sfx.stream)
	if same.size() >= sfx.max_voices:
		return _oldest(same)
	for p in pool:
		if not p.playing:
			return p
	return _oldest(pool)

func _oldest(players: Array) -> Node:
	var best: Node = players[0]
	for p in players:
		if _started.get(p, 0) < _started.get(best, 0):
			best = p
	return best

func _start(p: Node, sfx: SoundFx, default_bus: StringName) -> void:
	p.stream = sfx.stream
	p.volume_db = sfx.volume_db
	p.pitch_scale = 1.0 + randf_range(-sfx.pitch_variation, sfx.pitch_variation)
	p.bus = sfx.bus if sfx.bus != &"" else default_bus
	_started[p] = Time.get_ticks_msec()
	p.play()

func _make_loop_player(bus: StringName) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p

func _crossfade(p: AudioStreamPlayer, stream: AudioStream) -> void:
	if p.stream == stream and (p.playing or stream == null):
		return
	var fade := create_tween()
	if p.playing:
		fade.tween_property(p, "volume_db", -40.0, music_fade)
	fade.tween_callback(func():
		p.stop()
		p.stream = stream
		p.volume_db = -40.0
		if stream:
			p.play())
	if stream:
		fade.tween_property(p, "volume_db", 0.0, music_fade)

# ao fechar o jogo: solta a música tocando (senão o stream vaza no fim)
func _exit_tree() -> void:
	for p in [_music, _ambience]:
		if p:
			p.stop()
			p.stream = null

func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		var button := node as BaseButton
		button.pressed.connect(func(): play_ui(ui_click))
		button.mouse_entered.connect(func(): if not button.disabled: play_ui(ui_hover))

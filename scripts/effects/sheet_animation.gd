@tool
extends Sprite2D
class_name SheetAnimation

# Decoração animada a partir de uma folha de quadros em grade (efeitos de ambiente, tochas...).
# Anima também no editor. Cada cena em scenes/props/ já vem com a folha e os números certos:
# é só arrastar pra chunk. Começa num quadro aleatório pra várias tochas não piscarem juntas.

## Quadros de verdade na folha (a última linha pode ter células vazias)
@export var frame_count := 1:
	set(value):
		frame_count = maxi(value, 1)
		_apply_grid()
## Colunas da grade (PVFX: 8; tiras do Dungeon Pack: o nº de quadros)
@export var columns := 8:
	set(value):
		columns = maxi(value, 1)
		_apply_grid()
## Duração de cada quadro (ms)
@export var frame_ms := 80.0
@export var playing := true
## Toca uma vez e some (pegar a chave, abrir o cadeado...): play() recomeça
@export var one_shot := false
## Começa num quadro aleatório (não sincroniza com as iguais)
@export var random_start := true
## Brilha no escuro (não recebe luz): fogo, cristal, portal, brasas. Um suporte de metal
## (castiçal, tocha de parede com haste) fica desligado e é iluminado pela própria luz filha
@export var unshaded := false:
	set(value):
		unshaded = value
		if value:
			material = Lighting.UNSHADED
		elif material == Lighting.UNSHADED:
			material = null
@export_group("Pausa entre ciclos")
## > 0: depois de cada ciclo some por um tempo aleatório entre min e max (ex.: goteira)
@export var pause_min := 0.0
@export var pause_max := 0.0

signal finished

var _time := 0.0
var _pause := 0.0

## Cria um efeito de uso único em `at` (posição global), que se apaga ao terminar
static func spawn_once(scene: PackedScene, parent: Node, at: Vector2) -> SheetAnimation:
	var fx := scene.instantiate() as SheetAnimation
	fx.one_shot = true
	fx.random_start = false
	fx.finished.connect(fx.queue_free)
	parent.add_child(fx)
	fx.global_position = at
	fx.play()
	return fx

func play() -> void:
	frame = 0
	_time = 0.0
	playing = true
	show()

func _ready() -> void:
	_apply_grid()
	if random_start and not one_shot and not Engine.is_editor_hint():
		frame = randi() % frame_count
		if pause_max > 0.0:
			_pause = randf_range(0.0, pause_max)

func _apply_grid() -> void:
	hframes = columns
	vframes = ceili(float(frame_count) / columns)
	frame = mini(frame, frame_count - 1)

func _process(delta: float) -> void:
	if not playing or frame_count <= 1:
		return
	if _pause > 0.0:
		_pause -= delta
		self_modulate.a = 0.0
		return
	self_modulate.a = 1.0
	_time += delta * 1000.0
	while _time >= frame_ms:
		_time -= frame_ms
		if frame + 1 >= frame_count:
			if one_shot and not Engine.is_editor_hint():
				playing = false
				hide()
				finished.emit()
				return
			frame = 0
			if pause_max > 0.0 and not Engine.is_editor_hint():
				_pause = randf_range(pause_min, pause_max)
				return
		else:
			frame += 1

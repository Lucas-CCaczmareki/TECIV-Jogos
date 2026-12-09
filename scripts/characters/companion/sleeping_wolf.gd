extends Area2D
class_name SleepingWolf

# O lobo antes de se aliar (Chunk1): dorme preso na cela (sala de cima, porta Puzzle_2/CellGate). Não é o Companion: só o
# sprite de dormir e a conversa. Fora de combate, perto dele aparece "Conversar [F]".
# Conversa (DialogueData, via Events): falas + "Aliar-se ao Lobo?" SIM/NÃO.
#   SIM com a chave da cela (Game.has_cell_key): cutscene do lobo e joined (a chunk abre a cela
#   e troca este nó pelo Companion de verdade)
#   SIM sem a chave: o lobo avisa que precisa dela
#   NÃO: fecha. Conversar de novo vai direto pra pergunta
# Área (Area2D): onde o jogador precisa estar pra conversar (passa das grades da cela).

## O lobo aceitou e a cela tem chave: a chunk solta o lobo aqui (posição global dos pés)
signal joined(at: Vector2)

const TAG := &"wolf_cell"
const TAG_NO_KEY := &"wolf_cell_no_key"
const TAG_JOIN := &"wolf_cell_join"
const PROMPT_SCENE := preload("res://scenes/ui/InteractionPrompt.tscn")

## Cena do Companion: o sprite de dormir vem dela
@export var companion_scene: PackedScene
## Primeira conversa: falas e a pergunta
@export var intro: DialogueData
## Conversar de novo: só a pergunta
@export var ask_again: DialogueData
## SIM sem a chave
@export var no_key: DialogueData
## SIM com a chave: cutscene antes de o lobo entrar no jogo
@export var join: DialogueData
## Escala do sprite na tela (a do Companion: 4 × 1.2)
@export var sprite_scale := 4.8
## Quadro de dormir (um só: alternar os dois do sheet trocava a pose, deitado/enrolado)
@export var sleep_animation: StringName = &"sleep_left_2"
## Duração de uma respiração (o sprite infla e desinfla de leve)
@export var breath_time := 1.6

var _sprite: AnimatedSprite2D
var _prompt: InteractionPrompt
var _player: Node2D
var _alerted := {} # inimigos em alerta (Events): em combate não dá pra conversar
var _talked := false
var _busy := false

func _ready() -> void:
	collision_layer = 0
	collision_mask = 2 # player
	_sprite = AnimatedSprite2D.new()
	_sprite.sprite_frames = _sleep_frames()
	add_child(_sprite)
	_sprite.scale = Vector2.ONE * sprite_scale / global_scale.x
	_sprite.position = Vector2(0, -12) / global_scale.x * sprite_scale / 4.8
	if _sprite.sprite_frames.has_animation(sleep_animation):
		_sprite.play(sleep_animation)
	var base := _sprite.scale
	var breath := create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	breath.tween_property(_sprite, "scale", base * Vector2(1.0, 1.04), breath_time / 2.0)
	breath.tween_property(_sprite, "scale", base, breath_time / 2.0)

	_prompt = PROMPT_SCENE.instantiate() as InteractionPrompt
	_prompt.text = "Conversar"
	_prompt.position = Vector2(0, -120) / global_scale.x
	add_child(_prompt)

	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	Events.enemy_alerted.connect(func(id: int): _alerted[id] = true; _update_prompt())
	Events.enemy_calmed.connect(func(id: int): _alerted.erase(id); _update_prompt())
	Events.dialogue_finished.connect(_on_dialogue_finished)

# só os quadros: o Companion não entra na árvore (não vira "companion" nem nasce a HUD dele)
func _sleep_frames() -> SpriteFrames:
	if companion_scene == null:
		return SpriteFrames.new()
	var wolf := companion_scene.instantiate()
	var sprite := wolf.get_node_or_null("Sprite") as AnimatedSprite2D
	var frames: SpriteFrames = sprite.sprite_frames if sprite else SpriteFrames.new()
	wolf.free()
	return frames

func can_talk() -> bool:
	return is_instance_valid(_player) and _alerted.is_empty() and not _busy

func _update_prompt() -> void:
	if is_instance_valid(_prompt):
		_prompt.set_shown(can_talk())

func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("player"):
		_player = body
		_update_prompt()

func _on_body_exited(body: Node2D) -> void:
	if body == _player:
		_player = null
		_update_prompt()

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("interact") or event.is_echo() or not is_instance_valid(_player):
		return
	if not _alerted.is_empty():
		return # em combate: nada de conversa
	get_viewport().set_input_as_handled()
	talk()

## Começa a conversa (a 1ª tem as falas; depois, direto a pergunta)
func talk() -> void:
	if _busy:
		return
	_busy = true
	_update_prompt()
	Events.dialogue_requested.emit(ask_again if _talked and ask_again else intro, TAG)

func _on_dialogue_finished(tag: StringName, choice: int) -> void:
	match tag:
		TAG:
			_talked = true
			if choice != 0:
				_done() # NÃO
			elif Game.has_cell_key:
				Events.dialogue_requested.emit.call_deferred(join, TAG_JOIN)
			else:
				Events.dialogue_requested.emit.call_deferred(no_key, TAG_NO_KEY)
		TAG_NO_KEY:
			_done()
		TAG_JOIN:
			joined.emit(global_position)

func _done() -> void:
	_busy = false
	_update_prompt()

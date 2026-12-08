# directional_sprite.gd (no nó AnimatedSprite2D de cada um)
extends AnimatedSprite2D
class_name DirectionalSprite

# Ação travada (lock): enquanto toca, o play_move não sobrescreve a animação.
# A animação da ação precisa estar SEM loop no SpriteFrames, senão nunca termina
signal action_finished(action: String)

## Som de cada ação (E13), pelo nome dela: "attack", "dodge", "dash", "howl"... Vazio: sem som
@export var action_sounds: Dictionary[String, SoundFx] = {}

var facing: String = "down"
var _locked_action := "" # ação travada em andamento ("" = nenhuma)
var _sounded_action := "" # ação que já tocou o som (o Player chama play_action todo frame da esquiva)

func _ready() -> void:
	animation_finished.connect(_on_animation_finished)

# aim = pra onde o personagem olha (mouse no Player, movimento no lobo)
func update_facing(aim: Vector2) -> void:
	if aim == Vector2.ZERO:
		return
	if abs(aim.y) >= abs(aim.x):
		facing = "up" if aim.y < 0 else "down"
	else:
		facing = "right" if aim.x > 0 else "left"

# Movimento: na diagonal prefere os sprites laterais (mesma lógica do
# Player._get_dodge_animation_direction). min_lateral: fração mínima de X (direção normalizada)
# pra contar como lateral, assim o "quase reto" do caminho da navegação não vira lado
func update_facing_lateral(dir: Vector2, min_lateral := 0.2) -> void:
	if dir == Vector2.ZERO:
		return
	var n := dir.normalized()
	if absf(n.x) > min_lateral:
		facing = "right" if n.x > 0 else "left"
	else:
		facing = "down" if n.y > 0 else "up"

# Só esquerda/direita (quem não tem sprites de cima/baixo, ex.: Investida, Bomber). Andando
# reto pra cima/baixo (|x| da direção normalizada até min_x) mantém o último lado
func update_facing_horizontal(dir: Vector2, min_x := 0.05) -> void:
	var n := dir.normalized()
	if absf(n.x) > min_x:
		facing = "right" if n.x > 0 else "left"
	elif facing != "left" and facing != "right":
		facing = "left" # começa em "down": sem lado ainda, usa a esquerda

# running só vale pra quem tem as animações run_* (hoje, o lobo)
func play_move(moving: bool, running := false) -> void:
	if is_acting():
		return # a ação travada termina primeiro
	var prefix := "idle_"
	if moving:
		prefix = "run_" if running else "walk_"
	play(prefix + facing)
	_sounded_action = ""

# lock: a ação não é cortada pelo play_move até terminar (ou até cancel_action)
func play_action(action: String, lock := false) -> void:   # "dodge", "attack", "dash", "howl"...
	_locked_action = action if lock else ""
	play(action + "_" + facing)
	if action != _sounded_action:
		_sounded_action = action
		if action_sounds.has(action):
			Audio.play_2d(action_sounds[action], global_position, Audio.BUS_CHARACTERS)

func is_acting() -> bool:
	return _locked_action != ""

func cancel_action() -> void:
	_locked_action = ""
	_sounded_action = ""

func _on_animation_finished() -> void:
	_sounded_action = ""
	if _locked_action == "":
		return
	var action := _locked_action
	_locked_action = ""
	action_finished.emit(action)

extends Path2D
class_name MovingPlatform

# Plataforma de madeira do canal de esgoto (puzzle 1). Estrutura da cena:
#   MovingPlatform (Path2D, este script)
#   └ PathFollow2D
#     └ Body (AnimatableBody2D: permite a colisão e carrega o jogador)
#       ├ CollisionShape2D (forma física da plataforma)
#       ├ Polygon2D        (visual placeholder)
#       └ RideZone (Area2D) detecta quem está em cima
#
# Como o jogo é top-down e o CharacterBody2D do jogador não é carregado sozinho,
# a plataforma soma o próprio deslocamento a quem está na RideZone (jogador, lobo e inimigos).
# O SewerHazard pergunta `carries(body)` pra saber se o jogador está seguro.
#
# Desenhe o trajeto editando a curva do Path2D no editor (pontos A e B).
# Várias plataformas no mesmo trilho (platform_count): cópias do Body em fila, a platform_spacing
# uma da outra na direção do trajeto. Andam juntas (mesmo PathFollow2D), então nunca se sobrepõem.

@export var speed: float = 40.0
@export var end_pause: float = 0.6 # espera nas pontas, ajuda o jogador a embarcar
## Quantas plataformas andam juntas neste trilho
@export var platform_count: int = 1
## Distância entre os centros delas (na direção do trajeto, unidades locais)
@export var platform_spacing: float = 80.0

@onready var _follow: PathFollow2D = $PathFollow2D
@onready var _body: AnimatableBody2D = $PathFollow2D/Body
@onready var _ride_zone: Area2D = $PathFollow2D/Body/RideZone

var _direction := 1.0
var _pause_left := 0.0
var _ride_zones: Array[Area2D] = []

func _ready() -> void:
	add_to_group("sewer_platforms")
	_follow.loop = false
	_follow.rotates = false
	if curve == null or curve.point_count < 2:
		# trajeto padrão se esquecerem de desenhar: 96 px na horizontal
		curve = Curve2D.new()
		curve.add_point(Vector2.ZERO)
		curve.add_point(Vector2(96, 0))
	_ride_zones = [_ride_zone]
	# as outras plataformas: cópias do Body na fila, depois da primeira
	var along := curve.get_point_position(0).direction_to(curve.get_point_position(curve.point_count - 1))
	if absf(along.x) >= absf(along.y):
		along = Vector2(signf(along.x) if along.x != 0.0 else 1.0, 0.0)
	else:
		along = Vector2(0.0, signf(along.y))
	# a fila sempre cresce pro lado positivo do eixo (trilho indo pra esquerda: as cópias ficam à
	# direita da primeira, dentro do trajeto desenhado)
	var row_dir := along.abs()
	for i in range(1, platform_count):
		var copy := _body.duplicate() as AnimatableBody2D
		_follow.add_child(copy)
		copy.position = _body.position + row_dir * platform_spacing * i
		_ride_zones.append(copy.get_node("RideZone") as Area2D)

func _physics_process(delta: float) -> void:
	if _pause_left > 0.0:
		_pause_left -= delta
		return

	var length := curve.get_baked_length()
	if length <= 0.0:
		return

	var before := _body.global_position
	_follow.progress = clampf(_follow.progress + _direction * speed * delta, 0.0, length)
	var moved := _body.global_position - before

	if is_zero_approx(_follow.progress) or is_equal_approx(_follow.progress, length):
		_direction = -_direction
		_pause_left = end_pause

	if moved != Vector2.ZERO:
		_carry_riders(moved)

func _carry_riders(moved: Vector2) -> void:
	var carried := {}
	for zone in _ride_zones:
		for body in zone.get_overlapping_bodies():
			if body is CharacterBody2D and not carried.has(body):
				carried[body] = true # em cima de duas da fila: carrega uma vez só
				body.global_position += moved

## true se o corpo está em cima de alguma plataforma deste trilho
func carries(body: Node2D) -> bool:
	for zone in _ride_zones:
		if zone.overlaps_body(body):
			return true
	return false

## Retângulos (globais) das plataformas agora (testes e validação dos saltos)
func platform_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for body in _follow.get_children():
		var shape_node := body.get_node_or_null("CollisionShape2D") as CollisionShape2D
		if shape_node == null or not shape_node.shape is RectangleShape2D:
			continue
		var r: Rect2 = shape_node.shape.get_rect()
		var xf := shape_node.global_transform
		rects.append(Rect2(xf * r.position, xf.basis_xform(r.size)).abs())
	return rects

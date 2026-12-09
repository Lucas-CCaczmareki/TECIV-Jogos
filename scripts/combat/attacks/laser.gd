extends AtkScene
class_name Laser

# Tiro da Sniper (jogador e SniperEnemy): hitscan que vai até max_range (somando os trechos) e
# ricocheteia nas paredes até max_bounces vezes. Atravessa obstáculos baixos (low_obstacle).
# Acerta tudo no caminho, cada alvo uma vez só (_hit_targets da AtkScene).
# trace_path() é estático: a mira e o aviso do SniperEnemy usam o mesmo caminho do tiro.

@onready var ray: RayCast2D = $RayCast2D

# TODO: projetar sistema de max_range/lifetime pra bullets
@export var thickness: float = 7.5
## Quantas vezes o tiro ricocheteia nas paredes (0 = para na 1ª parede)
@export var max_bounces: int = 2
## Camadas que refletem o tiro (world)
@export_flags_2d_physics var bounce_mask: int = 1
## Som de cada ricochete (toca no ponto onde o tiro bate na parede). Vazio: sem som
@export var bounce_sfx: SoundFx = preload("res://resources/sfx/ricochet.tres")

var length: float = 0.0 # soma dos trechos
var points := PackedVector2Array() # caminho (global): cano, ricochetes, fim
var _segment_dirs: Array[Vector2] = []

func _ready() -> void:
	super() # WeaponPivot já rotaciona em direção ao mouse, e direction pega esse vetor de rotação
	# o tiro vai até o alcance (não para no cursor) e ricocheteia nas paredes
	points = trace_path(get_world_2d().direct_space_state, global_position, direction, max_range, max_bounces, bounce_mask, low_obstacle_rids(get_tree()))
	_build_segments()
	# pontos do meio do caminho são os ricochetes
	for i in range(1, points.size() - 1):
		Audio.play_2d(bounce_sfx, points[i], Audio.BUS_WEAPONS)

	# tween faz uma interpolação de um valor a outro, ou espera um intervalo pra fazer alguma coisa
	## Desligar a colisão (janela curta de tempo, simula hitscan)
	var tween_colision = create_tween()
	tween_colision.tween_interval(0.1)
	tween_colision.tween_callback(_disable_shapes)

	## Fadeout do tiro
	var tween_fade = create_tween()
	tween_fade.tween_property(self, "modulate:a", 0.0, 0.2)
	tween_fade.tween_callback(self.queue_free)

# um sprite esticado e uma área retangular por trecho (coordenadas locais do Laser)
func _build_segments() -> void:
	var sprite_size: Vector2 = sprite.texture.get_size()
	length = 0.0
	_segment_dirs.clear()
	for i in points.size() - 1:
		var a := to_local(points[i])
		var b := to_local(points[i + 1])
		var seg_len := a.distance_to(b)
		length += seg_len
		_segment_dirs.append(points[i].direction_to(points[i + 1]))
		var mid := (a + b) / 2.0
		var angle := (b - a).angle()

		var seg_sprite: Sprite2D = sprite if i == 0 else sprite.duplicate() as Sprite2D
		if i > 0:
			collision.add_child(seg_sprite)
		seg_sprite.centered = true
		seg_sprite.position = mid
		seg_sprite.rotation = angle
		# a regra é: comprimento = sprite_size.x * scale
		seg_sprite.scale = Vector2(maxf(seg_len, 1.0) / sprite_size.x, thickness / sprite_size.y)

		var shape := RectangleShape2D.new()
		shape.size = Vector2(maxf(seg_len, 1.0), thickness)
		var seg_shape: CollisionShape2D = col_shape if i == 0 else CollisionShape2D.new()
		if i > 0:
			collision.add_child(seg_shape)
		seg_shape.shape = shape
		seg_shape.position = mid
		seg_shape.rotation = angle

func _disable_shapes() -> void:
	for child in collision.get_children():
		if child is CollisionShape2D:
			child.set_deferred("disabled", true)

# empurra na direção do trecho que passou mais perto do alvo (depois do ricochete muda)
func _hit_direction(target: Node2D) -> Vector2:
	if _segment_dirs.is_empty():
		return direction
	var best := 0
	var best_dist := INF
	for i in _segment_dirs.size():
		var closest := Geometry2D.get_closest_point_to_segment(target.global_position, points[i], points[i + 1])
		var dist := closest.distance_to(target.global_position)
		if dist < best_dist:
			best_dist = dist
			best = i
	return _segment_dirs[best]

# a bala "laser" não se move
func _physics_process(_delta: float) -> void:
	pass

func _on_hit(_target: Node2D) -> void:
	pass

## Caminho do tiro (global): de from na direção dir, até somar length, refletindo nas paredes
## (mask) até bounces vezes. exclude: RIDs ignorados (obstáculos baixos)
static func trace_path(space: PhysicsDirectSpaceState2D, from: Vector2, dir: Vector2, total_length: float, bounces: int, mask: int, exclude: Array[RID] = []) -> PackedVector2Array:
	var result := PackedVector2Array([from])
	var pos := from
	var d := dir.normalized()
	var remaining := total_length
	for i in bounces + 1:
		var to := pos + d * remaining
		var query := PhysicsRayQueryParameters2D.create(pos, to, mask, exclude)
		query.collide_with_areas = false
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			result.append(to)
			break
		var p: Vector2 = hit["position"]
		result.append(p)
		remaining -= pos.distance_to(p)
		if i == bounces or remaining <= 1.0:
			break
		var normal: Vector2 = hit["normal"]
		d = d.bounce(normal).normalized()
		pos = p + normal * 0.5 # sai de dentro da parede
	return result

## RIDs dos obstáculos baixos (o tiro passa por cima)
static func low_obstacle_rids(tree: SceneTree) -> Array[RID]:
	var rids: Array[RID] = []
	for node in tree.get_nodes_in_group("low_obstacle"):
		if node is CollisionObject2D:
			rids.append((node as CollisionObject2D).get_rid())
	return rids

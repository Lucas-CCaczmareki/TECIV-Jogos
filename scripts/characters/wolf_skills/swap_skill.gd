extends WolfSkill
class_name SwapSkill

# Trocar posição (GDD 09, TDD 08): o protagonista e o lobo trocam de lugar.
# Troca pelos pés (FeetShape), não pela origem: cada um pisa onde o outro pisava.
# As duas posições são validadas na malha de navegação. Room trancada nunca separa os dois
# (o lobo é levado pra dentro quando a sala começa), então não há regra extra pra isso.

## Distância máxima (px) entre o destino e a malha; um pouco mais perto da parede é ajustado
@export var nav_tolerance: float = 40.0

func check_use(wolf: Companion, target: Node2D) -> String:
	var player := wolf.player as Character
	if not is_instance_valid(player) or player.health.health <= 0:
		return "Sem jogador"
	if _feet(player).distance_to(_feet(wolf)) < 24.0:
		return "Já estão juntos"
	if _destination(wolf, _feet(wolf)) == null or _destination(wolf, _feet(player)) == null:
		return "Posição inválida"
	if _in_chunk_exit(wolf, _feet(wolf)):
		return "Posição inválida" # o jogador iria trocar de chunk
	return super(wolf, target)

func use(wolf: Companion, _target: Node2D) -> bool:
	var player := wolf.player as Character
	var player_feet := _feet(player)
	var wolf_feet := _feet(wolf)
	var player_dest = _destination(wolf, wolf_feet)
	var wolf_dest = _destination(wolf, player_feet)
	if player_dest == null or wolf_dest == null:
		return false

	var fx_parent := wolf.get_parent()
	SkillFX.burst(fx_parent, player_feet)
	SkillFX.burst(fx_parent, wolf_feet)

	player.global_position += player_dest - player_feet
	wolf.global_position += wolf_dest - wolf_feet
	for character in [player, wolf]:
		character.knockback_velocity = Vector2.ZERO
		character.move_velocity = Vector2.ZERO
		SkillFX.flash(character.damage_flash_target)
	wolf.mark_moved_in_command() # foi parar longe: ao fechar o menu, fica ali (HOLD)
	return true

func _feet(character: Node2D) -> Vector2:
	var feet := character.get_node_or_null("FeetShape") as Node2D
	return feet.global_position if feet else character.global_position

## Ponto onde os pés vão parar (o próprio ponto, ou o mais próximo na malha); null se longe demais
func _destination(wolf: Companion, point: Vector2) -> Variant:
	if wolf.nav_agent == null:
		return point
	var map := wolf.nav_agent.get_navigation_map()
	if NavigationServer2D.map_get_iteration_id(map) == 0:
		return point # malha ainda não montou (1º frame)
	var closest := NavigationServer2D.map_get_closest_point(map, point)
	if closest.distance_to(point) > nav_tolerance:
		return null
	return closest if closest.distance_to(point) > 1.0 else point

func _in_chunk_exit(wolf: Companion, point: Vector2) -> bool:
	for node in wolf.get_tree().root.find_children("*", "ChunkExit", true, false):
		for shape_node in node.find_children("*", "CollisionShape2D", false, false):
			var rect_shape := (shape_node as CollisionShape2D).shape as RectangleShape2D
			if rect_shape == null:
				continue
			var local: Vector2 = shape_node.global_transform.affine_inverse() * point
			if Rect2(-rect_shape.size / 2.0, rect_shape.size).has_point(local):
				return true
	return false

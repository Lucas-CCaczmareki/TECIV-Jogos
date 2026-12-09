extends WolfSkill
class_name TauntSkill

# Atrair inimigos (GDD 09, TDD 08): o lobo uiva. Inimigos dentro do raio e com linha de visão
# até ele (Enemy._can_see) passam a mirá-lo (taunt_target) por tempo limitado.
# No menu é uma skill de destino (aims_point): a mira mostra quem está no raio e o clique escolhe
# pra onde o lobo corre depois de uivar. Entra na fila e roda quando o menu fecha.

## Raio do uivo, a partir do lobo
@export var taunt_radius: float = 650.0
## Quanto tempo (de jogo) os inimigos ficam atraídos
@export var taunt_duration: float = 5.0

## Destino: ponto da malha perto do clique (o lobo precisa conseguir chegar)
func pick_point(wolf: Companion, point: Vector2) -> Variant:
	if super(wolf, point) == null:
		return null
	if not wolf._nav_ready():
		return point
	var closest := NavigationServer2D.map_get_closest_point(wolf.nav_agent.get_navigation_map(), point)
	return closest if closest.distance_to(point) <= 48.0 else null

func check_point(wolf: Companion, point: Vector2) -> String:
	var reason := super(wolf, point)
	if reason != "":
		return reason
	if wolf._nav_ready():
		var closest := NavigationServer2D.map_get_closest_point(wolf.nav_agent.get_navigation_map(), point)
		if closest.distance_to(point) > 48.0:
			return "Destino fora do caminho"
	return ""

func area_radius() -> float:
	return taunt_radius

func affected_nodes(wolf: Companion) -> Array[Node2D]:
	var result: Array[Node2D] = []
	result.append_array(affected_enemies(wolf))
	return result

func use(wolf: Companion, _target: Node2D) -> bool:
	wolf.sprite.play_action("howl", true)
	var fx_parent := wolf.get_parent()
	SkillFX.ring(fx_parent, wolf.global_position, taunt_radius)
	SkillFX.burst(fx_parent, wolf.global_position, SkillFX.SPECTRAL, 20, 120.0)
	for enemy in affected_enemies(wolf):
		enemy.taunt(wolf, taunt_duration)
	# o que não é inimigo mas segue alvo (Orbes Perseguidores do boss) também é redirecionado
	for node in wolf.get_tree().get_nodes_in_group("tauntable"):
		var tauntable := node as Node2D
		if tauntable and tauntable.global_position.distance_to(wolf.global_position) <= taunt_radius:
			tauntable.call("taunt", wolf, taunt_duration)
	return true # o uivo acontece mesmo sem ninguém por perto

## Inimigos que o uivo alcança agora (a HUD contextual também usa)
func affected_enemies(wolf: Companion) -> Array[Enemy]:
	var result: Array[Enemy] = []
	for node in wolf.get_tree().get_nodes_in_group("enemy"):
		var enemy := node as Enemy
		if enemy == null or enemy.state == Enemy.State.DEAD:
			continue
		if enemy.global_position.distance_to(wolf.global_position) > taunt_radius:
			continue
		if enemy._can_see(wolf):
			result.append(enemy)
	return result

extends Resource
class_name WolfSkill

# Base das skills do lobo (TDD 03 e 08). Cada skill é um .tres em resources/wolf_skills/.
# O WolfCommandController valida, cobra o Vínculo e chama use(); a skill só aplica o efeito.
#
# Skills com alvo (needs_target) entram em modo de mira no menu: clique esquerdo ou a mesma
# tecla confirma, botão direito (wolf_cancel) cancela sem custo. O Vínculo só sai na confirmação.

@export var id: StringName
@export var display_name: String
## O que a skill faz (tooltip do menu do lobo e do inventário)
@export_multiline var description := ""
@export var icon: Texture2D
## Custo em Vínculo (ajustado no playtest)
@export var cost: float = 100.0
## Precisa de um alvo escolhido na mira
@export var needs_target := false
## Alcance da mira, a partir do lobo (0 = sem limite). Vale com needs_target e aims_point
@export var max_range: float = 0.0
## A mira escolhe um destino (ponto no chão), não um alvo. A skill entra na fila de ordens e só
## roda depois que o menu fecha (o lobo aplica o efeito onde está e corre até o destino)
@export var aims_point := false

## Motivo pra não poder usar agora ("" = pode). target é null nas skills sem alvo.
## As filhas sobrescrevem pra checar o que é delas e chamam super() no fim
func check_use(wolf: Companion, target: Node2D) -> String:
	if not needs_target:
		return ""
	if not is_instance_valid(target):
		return "Sem alvo"
	if max_range > 0.0 and wolf.global_position.distance_to(target.global_position) > max_range:
		return "Fora do alcance"
	return ""

## Pra HUD contextual: motivo pra skill estar indisponível agora, sem olhar o Vínculo ("" = ok).
## Skills com alvo: precisa existir pelo menos um alvo válido no alcance
func check_available(wolf: Companion) -> String:
	if not needs_target:
		return check_use(wolf, null)
	for node in wolf.get_tree().get_nodes_in_group("enemy"):
		var target := pick_target(wolf, node as Node2D)
		if target != null and check_use(wolf, target) == "":
			return ""
	return "Sem alvo no alcance"

## Escolhe o alvo da mira a partir do que está sob o cursor (o controller passa target_at()).
## Padrão: o próprio nó; quem só aceita um tipo (ex: Restringir, inimigos) filtra aqui
func pick_target(_wolf: Companion, candidate: Node2D) -> Node2D:
	return candidate

## Skills de destino: o ponto de chegada válido perto de point (null = inválido)
func pick_point(wolf: Companion, point: Vector2) -> Variant:
	if check_point(wolf, point) != "":
		return null
	return point

## Skills de destino: motivo pra point não servir ("" = serve)
func check_point(wolf: Companion, point: Vector2) -> String:
	if max_range > 0.0 and wolf.global_position.distance_to(point) > max_range:
		return "Fora do alcance"
	return ""

## Raio do efeito em volta do lobo (a mira desenha; 0 = sem área)
func area_radius() -> float:
	return 0.0

## Quem o efeito pega agora (a mira destaca)
func affected_nodes(_wolf: Companion) -> Array[Node2D]:
	return []

## Aplica o efeito. Retorna false se não deu (o controller devolve o Vínculo)
func use(_wolf: Companion, _target: Node2D) -> bool:
	push_warning("WolfSkill '%s' sem use() implementado" % id)
	return false

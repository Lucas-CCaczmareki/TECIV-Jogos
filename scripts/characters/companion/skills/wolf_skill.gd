extends Resource
class_name WolfSkill

# Base das skills do lobo (TDD 03 e 08). Cada skill é um .tres em resources/wolf_skills/.
# O WolfCommandController valida, cobra o Vínculo e chama use(); a skill só aplica o efeito.
#
# Skills com alvo (needs_target) entram em modo de mira no menu: clique esquerdo ou a mesma
# tecla confirma, botão direito (wolf_cancel) cancela sem custo. O Vínculo só sai na confirmação.

@export var id: StringName
@export var display_name: String
@export var icon: Texture2D
## Custo em Vínculo (ajustado no playtest)
@export var cost: float = 100.0
## Precisa de um alvo escolhido na mira
@export var needs_target := false
## Alcance da mira, a partir do lobo (0 = sem limite). Só vale com needs_target
@export var max_range: float = 0.0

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

## Aplica o efeito. Retorna false se não deu (o controller devolve o Vínculo)
func use(_wolf: Companion, _target: Node2D) -> bool:
	push_warning("WolfSkill '%s' sem use() implementado" % id)
	return false

extends Resource
class_name ItemData

# Dados de um item (TDD 10). O mundo só tem pickups que apontam pra um destes.
# Por enquanto só as curas; power-ups temporários e permanentes entram nas próximas etapas.

enum Type { HEAL, CONSUMABLE, PERMANENT }

@export var id: StringName
@export var display_name: String
@export_multiline var description: String
@export var type: Type = Type.HEAL
@export var color: Color = Color.WHITE # ícone provisório, até ter arte

@export_group("Cura (fração da vida máxima)")
@export_range(0.0, 1.0, 0.01) var heal_player := 0.0
@export_range(0.0, 1.0, 0.01) var heal_companion := 0.0

## Serve pra alguém agora? (cura com a vida cheia fica no chão)
func can_apply(player: Character, companion: Character) -> bool:
	return (heal_player > 0.0 and missing(player) > 0.0) \
		or (heal_companion > 0.0 and missing(companion) > 0.0)

func apply(player: Character, companion: Character) -> void:
	if heal_player > 0.0 and player != null:
		player.health.heal_percent(heal_player)
	if heal_companion > 0.0 and companion != null:
		companion.health.heal_percent(heal_companion)

## Fração da vida que falta (0 a 1)
static func missing(character: Character) -> float:
	if character == null:
		return 0.0
	return 1.0 - float(character.health.health) / float(character.health.max_health)

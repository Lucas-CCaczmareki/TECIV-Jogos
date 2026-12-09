extends Resource
class_name DropEntry

# funciona basicamente como um pair <item, % de drop>
@export var pickup_scene: PackedScene
@export var weight: float = 1.0
## Peso extra quando o jogador ou o lobo está com pouca vida: peso × (1 + bônus × aperto),
## com aperto de 0 (vida ok) a 1 (quase morto). Ver DropTable.low_health_threshold
@export var low_health_bonus: float = 0.0

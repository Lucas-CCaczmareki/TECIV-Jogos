extends Area2D
class_name NoTeleportZone

# Trecho onde o lobo não pode ser teleportado pro jogador (C e início de sala): ele tem
# que passar andando (ex.: espinhos da Chunk1, que baixam com uma placa). Vale com o lobo
# ou o jogador dentro. O anti-prender e a queda no esgoto continuam teleportando.
# Desenhe a área com CollisionShape2D filhos (qualquer formato).

## Aviso mostrado quando o C não teleporta por causa desta zona (vazio = sem aviso)
@export_multiline var blocked_notice := "O lobo precisa de um caminho: pise na placa"

func _ready() -> void:
	add_to_group(&"wolf_no_teleport")
	monitorable = false
	collision_layer = 0
	collision_mask = 2 | 8 # player e companion

## Zona que segura o teleporte entre esses dois corpos (null = pode teleportar)
static func blocking(tree: SceneTree, a: Node2D, b: Node2D) -> NoTeleportZone:
	for zone in tree.get_nodes_in_group(&"wolf_no_teleport"):
		var z := zone as NoTeleportZone
		if z != null and z.monitoring and ((a != null and z.overlaps_body(a)) or (b != null and z.overlaps_body(b))):
			return z
	return null

extends WolfSkill
class_name ShieldSkill

# Proteger aliados (GDD 09, TDD 08): uma barreira no protagonista e outra no lobo, cada uma
# absorvendo dano equivalente a shield_percent da vida máxima de quem a recebe.
# Dura até quebrar ou até shield_duration (HealthComponent.add_shield).

@export_range(0.0, 1.0, 0.01) var shield_percent: float = 0.15
## Tempo (de jogo) máximo da barreira
@export var shield_duration: float = 8.0

func check_use(wolf: Companion, target: Node2D) -> String:
	if not is_instance_valid(wolf.player):
		return "Sem jogador"
	return super(wolf, target)

func use(wolf: Companion, _target: Node2D) -> bool:
	wolf.sprite.play_action("howl", true)
	for character in [wolf.player as Character, wolf as Character]:
		if character == null or character.health.health <= 0:
			continue
		character.health.add_shield(roundi(character.health.max_health * shield_percent), shield_duration)
		ShieldBubble.attach(character)
		SkillFX.flash(character.damage_flash_target)
	return true

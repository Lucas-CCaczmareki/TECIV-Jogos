extends BossAttack

# Leque de Estilhaços (GDD 05, ataque comum): levanta o braço e dispara balas em leque na
# direção do alvo. Um passo lateral ou cobertura resolve.
# Fase 1: 1 leque. Fase 2: 2 em sequência. Fase 3: 3, com ângulo variável.

## Leques por fase (fase 1, 2, 3)
@export var fans_by_phase: Array[int] = [1, 2, 3]
## Variação aleatória (graus) da mira de cada leque, por fase
@export var jitter_by_phase: Array[float] = [0.0, 0.0, 15.0]
@export var bullets_per_fan := 5
## Abertura total do leque (graus)
@export var spread_deg := 60.0
## Aviso antes do primeiro leque (s)
@export var windup := 0.55
## Entre um leque e outro (s)
@export var fan_interval := 0.35
## Parado depois de atirar (s)
@export var recovery := 0.4

@export_group("Balas")
@export var bullet_speed := 550.0
@export var bullet_damage := 20.0
@export var bullet_knockback := 250.0
@export var bullet_lifetime := 4.0
@export var bullet_tint := Color(0.8, 0.45, 1.8)
@export_group("")

func _perform() -> void:
	var aim := boss.aim_target()
	if aim == null:
		return
	var origin := boss.muzzle_position()
	boss.telegraph(origin, origin + origin.direction_to(aim.global_position) * 1100.0, 140.0, windup)
	boss.windup_pose(windup)
	if not (await wait(windup)):
		return
	boss.end_telegraph()
	boss.release_pose()

	var fans: int = by_phase(fans_by_phase)
	var jitter: float = by_phase(jitter_by_phase)
	for i in fans:
		aim = boss.aim_target()
		if aim == null:
			break
		origin = boss.muzzle_position()
		var angle := origin.direction_to(aim.global_position).angle() + deg_to_rad(randf_range(-jitter, jitter))
		_fire_fan(origin, angle)
		if i < fans - 1 and not (await wait(fan_interval)):
			return
	await wait(recovery)

func _fire_fan(origin: Vector2, angle: float) -> void:
	for i in bullets_per_fan:
		var t := 0.5 if bullets_per_fan == 1 else float(i) / (bullets_per_fan - 1)
		var bullet_angle := angle + deg_to_rad(lerpf(-spread_deg / 2.0, spread_deg / 2.0, t))
		spawn_bullet(origin, bullet_angle, bullet_speed, bullet_damage, bullet_knockback, bullet_lifetime, bullet_tint)

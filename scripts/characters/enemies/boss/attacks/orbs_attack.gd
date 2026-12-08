extends BossAttack

# Orbes Perseguidores (GDD 05, ataque comum): orbes lentos seguem o alvo por alguns segundos e
# explodem ao tocar nele ou numa parede. Podem ser destruídos ou redirecionados com Atrair.
# Fase 1: 2 lentos. Fase 2: 2 mais rápidos. Fase 3: 3. O comportamento fica no HomingOrb.

## Orbes por fase (fase 1, 2, 3)
@export var count_by_phase: Array[int] = [2, 2, 3]
## Velocidade dos orbes por fase (px do mundo/s)
@export var speed_by_phase: Array[float] = [180.0, 260.0, 260.0]
## Abertura (graus) entre os orbes ao sair: eles fazem a curva até o alvo
@export var launch_spread_deg := 140.0
@export var windup := 0.6
@export var recovery := 0.6

@export_group("Orbe")
@export var orb_lifetime := 5.0
@export var orb_turn_rate := 2.2
@export var orb_damage := 30.0
@export var orb_knockback := 350.0
@export var orb_explosion_radius := 110.0
## Vida do orbe (tiros e mordida destroem)
@export var orb_health := 30
@export_group("")

func _perform() -> void:
	var origin := boss.muzzle_position()
	boss.telegraph(origin, origin, 0.0, windup)
	boss.windup_pose(windup)
	if not (await wait(windup)):
		return
	boss.end_telegraph()
	boss.release_pose()

	var aim := boss.aim_target()
	origin = boss.muzzle_position()
	var base := origin.direction_to(aim.global_position) if aim else Vector2.DOWN
	var count: int = by_phase(count_by_phase)
	for i in count:
		var side := 0.0 if count == 1 else lerpf(-0.5, 0.5, float(i) / (count - 1))
		var dir := base.rotated(deg_to_rad(launch_spread_deg) * side)
		var orb := HomingOrb.spawn(boss.fx_parent(), origin + dir * 70.0, dir, aim, by_phase(speed_by_phase))
		orb.lifetime = orb_lifetime
		orb.turn_rate = orb_turn_rate
		orb.damage = orb_damage
		orb.knockback = orb_knockback
		orb.explosion_radius = orb_explosion_radius
		orb.health = orb_health
	await wait(recovery)

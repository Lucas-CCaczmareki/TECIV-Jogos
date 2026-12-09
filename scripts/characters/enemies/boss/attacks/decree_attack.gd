extends BossAttack

# Decreto da Coroa (GDD 05, especial da fase 1, continua nas seguintes): a coroa brilha e
# lança um anel de balas lentas com uma brecha. Ler a brecha e usar cobertura; o Proteger do
# lobo absorve (é escudo no HealthComponent).

## Anéis por fase (fase 1, 2, 3). Cada anel tem a brecha num lugar diferente
@export var rings_by_phase: Array[int] = [1, 1, 2]
@export var bullets_per_ring := 24
## Quantas balas faltam na brecha
@export var gap_size := 3
## Brilho da coroa antes do anel (s)
@export var windup := 0.8
@export var ring_interval := 0.7
@export var recovery := 0.5
@export var glow_color := Color(2.0, 1.75, 0.7)

@export_group("Balas")
@export var bullet_speed := 280.0
@export var bullet_damage := 20.0
@export var bullet_knockback := 200.0
@export var bullet_lifetime := 9.0
@export var bullet_tint := Color(1.6, 1.3, 0.5)
@export_group("")

func _perform() -> void:
	var origin := boss.muzzle_position()
	boss.telegraph(origin, origin, 0.0, windup)
	boss.fx.flash(glow_color, windup)
	boss.windup_pose(windup)
	if not (await wait(windup)):
		return
	boss.end_telegraph()
	boss.release_pose()

	var rings: int = by_phase(rings_by_phase)
	for i in rings:
		_fire_ring(boss.muzzle_position())
		if i < rings - 1 and not (await wait(ring_interval)):
			return
	await wait(recovery)

func _fire_ring(origin: Vector2) -> void:
	var gap_start := randi() % bullets_per_ring
	var offset := randf() * TAU / bullets_per_ring
	for i in bullets_per_ring:
		if posmod(i - gap_start, bullets_per_ring) < gap_size:
			continue
		var angle := offset + TAU * i / bullets_per_ring
		spawn_bullet(origin, angle, bullet_speed, bullet_damage, bullet_knockback, bullet_lifetime, bullet_tint)

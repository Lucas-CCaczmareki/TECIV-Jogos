extends BossAttack

# Relógio (GDD 05, especial da fase 2, continua na 3): o Rei para e um ponteiro-laser varre a
# arena, com dano contínuo. Paredes e pilares cortam o laser: é atrás deles que se esconde.
# O Proteger do lobo segura parte (escudo no HealthComponent). Durante a varredura o boss fica
# parado e continua vulnerável.

## Aviso: o ponteiro aparece fino no ângulo inicial (s)
@export var windup := 0.9
## Tempo da volta completa, por fase (fase 1, 2, 3; só entra a partir da 2)
@export var sweep_time_by_phase: Array[float] = [7.0, 7.0, 5.5]
## Quanto o ponteiro gira (graus); 360 = uma volta
@export var sweep_deg := 360.0
@export var length := 2600.0
@export var beam_width := 28.0
## Dano em quem cruza o laser; parado nele, repete a cada tick (s)
@export var damage_per_tick := 25.0
@export var tick := 0.25
@export var recovery := 0.6
@export var beam_color := Color(1.0, 0.35, 0.85, 0.9)
@export var warning_color := Color(1.0, 0.35, 0.85, 0.35)

var _beam: Line2D
var _angle := 0.0
var _turn_dir := 1.0
var _speed := 0.0 # rad/s
var _turned := 0.0
var _time := 0.0
var _last_hit := {} # id da hurtbox -> _time do último dano
var _sweeping := false

func _perform() -> void:
	var aim := boss.aim_target()
	if aim == null:
		return
	_ensure_beam()
	_turn_dir = 1.0 if randf() < 0.5 else -1.0
	# começa um pouco antes do jogador: dá tempo de ler o sentido e correr pra trás de um pilar
	_angle = boss.muzzle_position().direction_to(aim.global_position).angle() - _turn_dir * deg_to_rad(70.0)
	_beam.width = 5.0
	_beam.default_color = warning_color
	_beam.visible = true
	_update_beam()
	boss.telegraph(boss.global_position, boss.global_position, 0.0, windup)
	boss.windup_pose(windup)
	if not (await wait(windup)):
		return
	boss.end_telegraph()

	_beam.width = beam_width
	_beam.default_color = beam_color
	_speed = deg_to_rad(sweep_deg) / maxf(by_phase(sweep_time_by_phase), 0.1)
	_turned = 0.0
	_time = 0.0
	_last_hit.clear()
	_sweeping = true
	set_physics_process(true)
	while _sweeping:
		if not (await wait(0.05)):
			return
	_beam.visible = false
	boss.release_pose()
	await wait(recovery)

func _physics_process(delta: float) -> void:
	if not _sweeping:
		set_physics_process(false)
		return
	var step := _speed * delta
	_angle += step * _turn_dir
	_turned += step
	_time += delta
	# todo frame: o ponteiro gira rápido e passaria por cima de quem está longe entre um tick e outro
	_damage_along(boss.muzzle_position(), _update_beam())
	if _turned >= deg_to_rad(sweep_deg):
		_sweeping = false
		set_physics_process(false)

# desenha do peito até a primeira parede; devolve a ponta
func _update_beam() -> Vector2:
	var from := boss.muzzle_position()
	var to := from + Vector2.RIGHT.rotated(_angle) * length
	var hit := boss.get_world_2d().direct_space_state.intersect_ray(PhysicsRayQueryParameters2D.create(from, to, 1))
	if not hit.is_empty():
		to = hit["position"]
	_beam.points = PackedVector2Array([from, to])
	return to

func _damage_along(from: Vector2, to: Vector2) -> void:
	var segment := SegmentShape2D.new()
	segment.a = from
	segment.b = to
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = segment
	query.collision_mask = HIT_MASK
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var push := Vector2.RIGHT.rotated(_angle + PI / 2.0 * _turn_dir) # empurra no sentido do giro
	for result in boss.get_world_2d().direct_space_state.intersect_shape(query, 8):
		var hurtbox := result["collider"] as Hurtbox
		if hurtbox == null or not hurtbox.monitorable: # esquivando (i-frames): não pega
			continue
		var id := hurtbox.get_instance_id()
		if _last_hit.has(id) and _time - _last_hit[id] < tick:
			continue
		_last_hit[id] = _time
		hurtbox.receive_hit(damage_per_tick, push)

func cancel() -> void:
	super()
	_sweeping = false
	if _beam:
		_beam.visible = false

func _exit_tree() -> void:
	if is_instance_valid(_beam):
		_beam.queue_free()

func _ensure_beam() -> void:
	if _beam:
		return
	_beam = Line2D.new()
	_beam.z_index = 15
	_beam.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_beam.end_cap_mode = Line2D.LINE_CAP_ROUND
	_beam.visible = false
	boss.fx_parent().add_child(_beam)

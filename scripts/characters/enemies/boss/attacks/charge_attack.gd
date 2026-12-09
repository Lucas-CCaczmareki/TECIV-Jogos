extends BossAttack

# Investida do Cavaleiro (GDD 05, especial da fase 1, continua nas seguintes): o Rei carrega em
# linha reta e fica atordoado se bater na parede (ou num pilar): a principal janela de dano
# (Boss.stagger_damage_mult). Mira quem estiver mais perto, então o lobo serve de isca com
# Mover ou Ficar parado. Segue o modelo do Charger: faixa no chão durante o aviso, dano por
# contato (Hitbox) e as colisões do move_and_slide decidem como a carga termina.

## Aviso (faixa no chão) antes de carregar (s)
@export var windup := 0.8
@export var charge_speed := 1400.0
## Distância máxima da carga (px do mundo)
@export var max_distance := 2200.0
## Atordoado ao bater na parede (s)
@export var stagger_time := 2.5
## Parado depois de uma carga que não bateu em parede (s)
@export var recovery := 0.6
@export var damage := 40.0
@export var knockback := 900.0
## Meia largura da faixa de perigo (px do mundo)
@export var lane_radius := 90.0
@export var lane_color := Color(1.0, 0.85, 0.3, 0.55)

var _hitbox: Hitbox
var _lane: Line2D
var _dir := Vector2.ZERO
var _traveled := 0.0
var _charging := false
var _hit_wall := false

func _perform() -> void:
	var aim := boss.charge_target()
	if aim == null:
		return
	_ensure_nodes()
	_dir = boss.global_position.direction_to(aim.global_position)
	if _dir == Vector2.ZERO:
		_dir = Vector2.DOWN
	var from := boss.global_position
	var to := _lane_end(from)
	_lane.points = PackedVector2Array([from, to])
	_lane.visible = true
	boss.telegraph(from, to, lane_radius, windup)
	boss.windup_pose(windup)
	if not (await wait(windup)):
		return
	boss.end_telegraph()
	boss.release_pose()
	_lane.visible = false

	_traveled = 0.0
	_charging = true
	_hitbox.enable()
	boss.attack_velocity = _dir * charge_speed
	set_physics_process(true)
	while _charging: # quem termina a carga é o _physics_process
		if not (await wait(0.05)):
			return
	if _hit_wall:
		_hit_wall = false
		boss.stagger(stagger_time) # cancela este ataque; o boss fica atordoado
		return
	await wait(recovery)

# roda depois do move_and_slide do boss (os filhos processam depois do pai)
func _physics_process(delta: float) -> void:
	if not _charging:
		set_physics_process(false)
		return
	_traveled += charge_speed * delta
	for i in boss.get_slide_collision_count():
		var collider := boss.get_slide_collision(i).get_collider() as Node
		if collider == null:
			continue
		if collider.is_in_group("player") or collider.is_in_group("companion"):
			_hitbox.hit_overlapping_areas(false) # encostou de lado: garante o golpe (sem acertar 2x)
			_stop_charge(false)
			return
		if collider is Enemy:
			_stop_charge(false)
			return
		_stop_charge(true) # parede, pilar, porta
		return
	if _traveled >= max_distance:
		_stop_charge(false)

func _stop_charge(wall: bool) -> void:
	_charging = false
	_hit_wall = wall
	boss.attack_velocity = Vector2.ZERO
	_hitbox.disable()
	set_physics_process(false)
	if wall:
		SkillFX.burst(boss.fx_parent(), boss.global_position, Color(1.0, 0.85, 0.4), 24, 300.0)

func cancel() -> void:
	super()
	_charging = false
	_hit_wall = false
	if _hitbox:
		_hitbox.disable()
	if _lane:
		_lane.visible = false

# a faixa fica no "projectiles" do World: sai junto com o boss
func _exit_tree() -> void:
	if is_instance_valid(_lane):
		_lane.queue_free()

# onde a carga bateria: corta a faixa na primeira parede no caminho
func _lane_end(from: Vector2) -> Vector2:
	var to := from + _dir * max_distance
	var query := PhysicsRayQueryParameters2D.create(from, to, 1)
	var hit := boss.get_world_2d().direct_space_state.intersect_ray(query)
	return hit["position"] if not hit.is_empty() else to

func _ensure_nodes() -> void:
	if _hitbox == null:
		_hitbox = Hitbox.new()
		_hitbox.collision_layer = 128 # enemy_hitbox
		_hitbox.collision_mask = HIT_MASK
		_hitbox.damage = damage
		_hitbox.knockback = knockback
		var shape := RectangleShape2D.new()
		shape.size = Vector2(44, 52) # unidades locais do boss (o corpo inteiro)
		var node := CollisionShape2D.new()
		node.shape = shape
		_hitbox.add_child(node)
		_hitbox.position = Vector2(0, -27)
		boss.add_child(_hitbox)
	if _lane == null:
		_lane = Line2D.new()
		Lighting.unshaded(_lane) # aviso: visível no escuro
		_lane.width = lane_radius * 2.0
		_lane.default_color = lane_color
		_lane.z_index = -1
		_lane.visible = false
		boss.fx_parent().add_child(_lane)

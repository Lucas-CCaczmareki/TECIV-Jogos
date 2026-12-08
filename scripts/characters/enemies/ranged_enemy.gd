extends Enemy
class_name RangedEnemy

# Base de quem atira de longe (TDD 09): Soldado B e Sniper.
# Tem uma RangedWeapon no WeaponManager (mesma classe das armas do jogador) e helpers pra
# escolher pontos da malha a uma distância do alvo, com ou sem linha de visão (posição de
# tiro, cobertura). Cada tipo decide quando atirar e pra onde ir.
# A cena precisa de: AnimatedSprite2D (DirectionalSprite), WeaponManager (+ WeaponPivot) e
# FeetShape. O target_mask do WeaponManager inclui "world", pra bala parar na parede.

# ==============================================================================
# AJUSTES (editáveis no Inspector)
# ==============================================================================
@export_group("Distância do alvo")
## Distância (px) mínima que tenta manter do alvo
@export var preferred_min: float = 350.0
## Distância (px) máxima pra atirar
@export var preferred_max: float = 600.0
## Quantos pontos da malha testa ao procurar uma posição
@export var spot_samples: int = 18
## Desiste de chegar numa posição depois desse tempo (s)
@export var spot_timeout: float = 3.0
## Chegou na posição quando os pés estão a menos disso (px)
@export var spot_arrival: float = 24.0
@export_group("")

# ==============================================================================
# NÓS E ESTADO INTERNO
# ==============================================================================
@onready var weapon_manager: WeaponManager = $WeaponManager
@onready var sprite: DirectionalSprite = $AnimatedSprite2D

var weapon: RangedWeapon
var _spot := Vector2.INF # posição (dos pés) pra onde está indo; INF = nenhuma
var _spot_timer := 0.0

# ==============================================================================
# CICLO DE VIDA
# ==============================================================================
func _ready() -> void:
	super()
	weapon = weapon_manager.get_weapon() as RangedWeapon
	if weapon == null:
		push_error("%s: nenhuma RangedWeapon equipada." % name)
		return
	# as armas de fogo são do tamanho do jogador (escala 1). O inimigo herda a escala da chunk
	# (5): sem isso a arma fica 5x maior. (As armas melee já têm a escala própria pra inimigo)
	weapon.scale = Vector2.ONE / global_scale.abs()

# ==============================================================================
# POSIÇÕES (malha)
# ==============================================================================
## Pés -> origem do corpo (as rotas da malha são dos pés)
func _body_offset() -> Vector2:
	return global_position - _nav_anchor.global_position if _nav_anchor else Vector2.ZERO

func _feet() -> Vector2:
	return _nav_anchor.global_position if _nav_anchor else global_position

## Procura um ponto da malha (pés) entre min_d e max_d de center. need_los: o corpo naquele
## ponto vê look_at (true) ou tem parede no meio (false, cobertura). look_at padrão = center.
## Só pontos alcançáveis. Escolhe o de maior _score_spot. INF se nenhum servir
func _find_spot(center: Vector2, min_d: float, max_d: float, need_los: bool, look_at := Vector2.INF) -> Vector2:
	var map := nav_agent.get_navigation_map()
	if NavigationServer2D.map_get_iteration_id(map) == 0:
		return Vector2.INF
	if not look_at.is_finite():
		look_at = center
	var best := Vector2.INF
	var best_score := -INF
	var offset := _body_offset()
	var start := _feet()
	var rings := 3
	for i in spot_samples * rings:
		# anéis (perto, meio, longe) com ângulos espalhados e um pouco de sorteio
		var ring := i % rings
		var angle := TAU * (float(i / rings) + randf() * 0.8) / float(spot_samples)
		var radius := lerpf(min_d, max_d, (float(ring) + randf()) / float(rings))
		var wanted := center + Vector2.RIGHT.rotated(angle) * radius
		var point := NavigationServer2D.map_get_closest_point(map, wanted)
		if point.distance_to(wanted) > 60.0:
			continue # caiu longe do desejado (parede, fora do mapa)
		var dist := point.distance_to(center)
		if dist < min_d * 0.8 or dist > max_d * 1.1:
			continue
		if _line_clear(point + offset, look_at) != need_los:
			continue
		var path := NavigationServer2D.map_get_path(map, start, point, true)
		if path.is_empty() or path[path.size() - 1].distance_to(point) > 12.0:
			continue # sem caminho até lá
		if not _accept_path(path, center):
			continue
		var score := _score_spot(point, look_at)
		if score > best_score:
			best_score = score
			best = point
	return best

## Virtual: nota de um ponto candidato. Padrão: o mais perto de onde está (anda menos)
func _score_spot(point: Vector2, _center: Vector2) -> float:
	return -_feet().distance_to(point)

## Virtual: recusa um caminho candidato (ex.: o Sniper não aceita rota que chegue perto do alvo).
## Padrão: aceita todos
func _accept_path(_path: PackedVector2Array, _center: Vector2) -> bool:
	return true

## Sem parede (camada world) entre from e to
func _line_clear(from: Vector2, to: Vector2) -> bool:
	var ray := PhysicsRayQueryParameters2D.create(from, to, vision_ray.collision_mask)
	return get_world_2d().direct_space_state.intersect_ray(ray).is_empty()

# a perseguição da base (Enemy, estado CHASE) roda antes da classe filha decidir o movimento:
# indo pra uma posição, a rota tem que ser a mesma (senão as duas brigam pelo NavigationAgent)
func _chase_destination() -> Vector2:
	return _spot if _has_spot() else super()

func _go_to_spot(point: Vector2) -> void:
	_spot = point
	_spot_timer = spot_timeout
	_has_path_target = false

func _clear_spot() -> void:
	_spot = Vector2.INF
	_has_path_target = false

func _has_spot() -> bool:
	return _spot.is_finite()

## Anda até a posição escolhida. true quando chegou (ou desistiu)
func _move_to_spot(delta: float) -> bool:
	if not _has_spot():
		return true
	_spot_timer -= delta
	if _spot_timer <= 0.0 or _feet().distance_to(_spot) <= spot_arrival:
		_clear_spot()
		move_velocity = Vector2.ZERO
		return true
	move_velocity = _avoid_enemies(_nav_velocity(_spot, get_speed()))
	return false

# ==============================================================================
# TIRO
# ==============================================================================
func _muzzle() -> Vector2:
	return weapon.tip.global_position if weapon and is_instance_valid(weapon.tip) else global_position

## Distância do alvo dentro da faixa de tiro e com linha de visão
func _can_shoot_target() -> bool:
	if not is_instance_valid(target) or weapon == null:
		return false
	var dist := global_position.distance_to(target.global_position)
	return dist <= preferred_max * 1.1 and _can_see(target)

## Aviso do disparo: cápsula do cano até o alvo (e um pouco além). O dano chega depois do
## aviso mais o tempo da bala no ar (speed da AtkScene)
func _telegraph_shot(radius: float, duration := -1.0, bullet_speed := 0.0) -> void:
	var from := _muzzle()
	var to := target.global_position
	var dir := from.direction_to(to)
	var dist := from.distance_to(to)
	var travel := dist / bullet_speed if bullet_speed > 0.0 else 0.0
	_start_telegraph(from, to + dir * 60.0, radius, duration, travel)

func _aim_at_target() -> void:
	if is_instance_valid(target):
		weapon_manager.aim_at(target.global_position)

# ==============================================================================
# ANIMAÇÃO
# ==============================================================================
func _update_animation() -> void:
	var moving := move_velocity.length_squared() > 1.0 and state != State.DEAD
	if moving:
		sprite.update_facing(move_velocity)
	elif is_instance_valid(target) and state != State.IDLE:
		sprite.update_facing(target.global_position - global_position)
	sprite.play_move(moving)

extends Resource
class_name ItemData

# Dados de um item (TDD 10). O mundo só tem pickups que apontam pra um destes.
# apply() liga o efeito; remove() desfaz os modificadores quando o tempo acaba.
# Os permanentes não usam apply(): quem lê os campos é o Inventory (jogador) e o lobo,
# a partir dos equipados em Game.

enum Type { HEAL, CONSUMABLE, PERMANENT }

@export var id: StringName
@export var display_name: String
@export_multiline var description: String
@export var type: Type = Type.HEAL
@export var color: Color = Color.WHITE # ícone provisório, até ter arte
## Quantos cabem na bolsa (curas e temporários; permanentes não usam). 0 = sem limite
@export var stack_max := 0

@export_group("Cura (fração da vida máxima)")
@export_range(0.0, 1.0, 0.01) var heal_player := 0.0
@export_range(0.0, 1.0, 0.01) var heal_companion := 0.0

@export_group("Power-up temporário")
@export var duration := 0.0 # segundos de jogo
@export var infinite_stamina := false
@export var speed_mult := 1.0
@export var infinite_ammo := false # também completa o pente das armas equipadas
@export var cooldown_mult := 1.0 # espera entre disparos
@export_range(0.0, 1.0, 0.01) var shield_percent := 0.0 # escudo nos dois, fração da vida máxima

@export var pulse_damage := 0.0 # Pulso temporal: dano nos inimigos visíveis na tela

@export_group("Power-up permanente")
@export var ammo_mult := 1.0 # tamanho do pente (arredonda pra cima)
@export var bond_mult := 1.0 # barra de Vínculo do lobo
@export var extra_weapon_slot := false # 3ª arma equipada
@export var extra_skill_slot := false # 3ª skill do lobo
## Som de usar (E13)
@export var use_sfx: SoundFx

## Serve pra alguém agora? (cura com a vida cheia fica no chão)
func can_apply(player: Character, companion: Character) -> bool:
	return (heal_player > 0.0 and missing(player) > 0.0) \
		or (heal_companion > 0.0 and missing(companion) > 0.0)

func apply(player: Character, companion: Character) -> void:
	if heal_player > 0.0 and player != null:
		player.health.heal_percent(heal_player)
	if heal_companion > 0.0 and companion != null:
		companion.health.heal_percent(heal_companion)
	if pulse_damage > 0.0 and player != null:
		_pulse(player)
	if shield_percent > 0.0:
		_shield(player)
		_shield(companion)
	if player != null:
		_set_modifiers(player, true)

func remove(player: Character) -> void:
	_set_modifiers(player, false)

# só mexe no que este item altera, pra um efeito não desligar o outro
func _set_modifiers(player: Character, on: bool) -> void:
	if infinite_stamina:
		player.set_modifier("infinite_stamina", on)
	if speed_mult != 1.0:
		player.set_modifier("speed_mult", speed_mult if on else 1.0)
	if cooldown_mult != 1.0:
		player.set_modifier("cooldown_mult", cooldown_mult if on else 1.0)
	if infinite_ammo:
		player.set_modifier("infinite_ammo", on)
		if on:
			_refill_weapons(player)

func _refill_weapons(player: Character) -> void:
	var weapon_manager := player.get_node_or_null("WeaponManager") as WeaponManager
	if weapon_manager == null:
		return
	for weapon in weapon_manager.slots:
		if weapon is RangedWeapon:
			weapon.refill()

# dano em todo inimigo que aparece na tela
func _pulse(player: Character) -> void:
	var viewport := player.get_viewport()
	var screen := viewport.get_canvas_transform().affine_inverse() * viewport.get_visible_rect()
	for node in player.get_tree().get_nodes_in_group("enemy"):
		var enemy := node as Enemy
		if enemy != null and screen.has_point(enemy.global_position):
			SkillFX.burst(enemy.get_parent().get_parent(), enemy.global_position, color, 24, 200.0)
			var amount := roundi(pulse_damage)
			if enemy.has_method("pulse_damage_cap"): # boss: GDD limita a ~5% da vida
				amount = mini(amount, enemy.pulse_damage_cap())
			enemy.take_damage(amount)

# mesmo escudo da skill Proteger (o HealthComponent conta a duração)
func _shield(character: Character) -> void:
	if character == null:
		return
	character.health.add_shield(roundi(character.health.max_health * shield_percent), duration)
	ShieldBubble.attach(character)

## Fração da vida que falta (0 a 1)
static func missing(character: Character) -> float:
	if character == null:
		return 0.0
	return 1.0 - float(character.health.health) / float(character.health.max_health)

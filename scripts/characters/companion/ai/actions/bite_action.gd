extends WolfAction
class_name BiteAction

# Morder: escolhe um inimigo em alerta e vai morder (o mesmo golpe da ordem do menu, mas
# de graça). Prefere quem está perto do lobo e quem está atacando o jogador.
# Entre uma mordida e outra espera cooldown: a mordida paga do menu continua imediata.

## Tempo (s) entre mordidas da IA
@export var cooldown: float = 1.2
## Só considera inimigos até esta distância (px) dos pés do lobo
@export var max_distance: float = 650.0
## Bônus (multiplica) pra quem está com o jogador como alvo
@export var targets_player_bonus: float = 1.5
## Bônus (multiplica) pro alvo já escolhido: o lobo continua a luta com o mesmo inimigo
@export var focus_bonus: float = 1.5
## Com a vida (fração) abaixo disso o lobo evita morder (Recuar cuida dele)
@export_range(0.0, 1.0) var low_health: float = 0.3
## Desiste de alcançar o alvo depois de tanto tempo (s)
@export var give_up_time: float = 2.5

var _ready_at := 0.0 # brain.clock em que pode morder de novo
var _target: Enemy
var _started := false

func score(brain: WolfBrain) -> float:
	if brain.clock < _ready_at or brain.health_ratio(brain.wolf) < low_health:
		return 0.0
	if brain.current != self and not brain.threats_at(brain.wolf_feet(), 24.0).is_empty():
		return 0.0 # golpe avisado vindo: não começa a morder (a mordida não é interrompida)
	var best := _pick_target(brain)
	if best.is_empty():
		return 0.0
	return weight * best["value"]

func start(brain: WolfBrain) -> void:
	_target = _pick_target(brain).get("enemy")
	_started = _target != null and brain.wolf.ai_bite(_target, give_up_time)
	if _started:
		brain.focus_target = _target # escolheu: fica nessa luta (RegroupAction)

func update(brain: WolfBrain, _delta: float) -> bool:
	if not _started:
		return false
	return brain.wolf.is_ai_attacking() # o Companion volta pro FOLLOW quando o golpe acaba

func stop(brain: WolfBrain) -> void:
	if _started:
		_ready_at = brain.clock + cooldown
		if brain.wolf.is_ai_attacking():
			brain.wolf.ai_cancel_attack()
	_started = false
	_target = null

# no meio do golpe não troca de ação (indo até o alvo, troca: ex. esquivar)
func can_interrupt(brain: WolfBrain) -> bool:
	return not brain.wolf.is_swinging()

# nota de cada inimigo: perto do lobo vale mais; atacando o jogador, mais ainda
func _pick_target(brain: WolfBrain) -> Dictionary:
	var best := {}
	var wolf_feet := brain.wolf_feet()
	var focus: Enemy = brain.focus_target if brain.has_focus() else null
	for enemy in brain.reachable_enemies(): # ilha/água: não tenta morder quem não alcança
		var feet := brain.feet_of(enemy)
		var dist := wolf_feet.distance_to(feet)
		if dist > max_distance or brain.leash_ratio(feet) > 1.0:
			continue
		if enemy.is_telegraphing and enemy.target == brain.wolf:
			continue # avisando um golpe no lobo: correr pra cima dele é tomar o golpe
		# avisando um golpe no jogador: vale a mordida (o stun dela cancela o golpe)
		if enemy.state == Enemy.State.FREEZE:
			continue # preso pela Restringir: o stun da mordida soltaria ele
		if enemy.ai_priority <= 0.0:
			continue # prioridade 0: não morde (Bomber: explodiria do lado do lobo)
		if enemy.hurtbox and (not enemy.hurtbox.monitorable or enemy.hurtbox.is_guarded()):
			continue # intocável agora (Investida na carga, esfera do Sacerdote)
		if enemy is Tank and (enemy as Tank).is_shielded_from(wolf_feet):
			continue # Tank de frente: o Flanquear leva o lobo pras costas dele
		var value := 1.0 - dist / max_distance * 0.7 # longe ainda vale um pouco
		value *= enemy.ai_priority # alvos prioritários (Sniper, Sacerdote)
		if enemy.target == brain.player:
			value *= targets_player_bonus
		if enemy == focus:
			value *= focus_bonus
		if best.is_empty() or value > best["value"]:
			best = {"enemy": enemy, "value": value}
	return best

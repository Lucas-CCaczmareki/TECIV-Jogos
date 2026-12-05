extends WolfAction
class_name DodgeAction

# Esquivar: um inimigo avisou um ataque (telegraph) e os pés do lobo estão na zona de
# perigo. O lobo esquiva de lado (DodgeComponent, de graça: a IA não gasta Vínculo).
# Precisa de tempo pra reagir: golpe que acerta antes de min_reaction não dá pra esquivar.

## Folga (px) somada ao raio da zona de perigo (o corpo do lobo não é um ponto)
@export var body_margin: float = 24.0
## Só esquiva se o golpe ainda vai demorar pelo menos isso (s)
@export var min_reaction: float = 0.05
## Espera o golpe chegar até faltar isso (s) pra esquivar: cedo demais, a esquiva acaba antes
## do golpe sair. O padrão cabe nas i-frames da esquiva do lobo
@export var react_window: float = 0.2
## Tempo (s) entre esquivas da IA
@export var cooldown: float = 0.5

var _ready_at := 0.0
var _dodging := false

func score(brain: WolfBrain) -> float:
	if brain.clock < _ready_at or not brain.wolf.can_ai_dodge():
		return 0.0
	for threat in brain.threats_at(brain.wolf_feet(), body_margin):
		var time_left: float = threat["hit_time"] - brain.clock
		if time_left >= min_reaction and time_left <= react_window:
			return weight
	return 0.0

func start(brain: WolfBrain) -> void:
	var threats := brain.threats_at(brain.wolf_feet(), body_margin)
	_dodging = not threats.is_empty() and brain.wolf.ai_dodge(_pick_direction(brain, threats[0]))

func update(brain: WolfBrain, _delta: float) -> bool:
	return _dodging and brain.wolf.is_dodging

func stop(brain: WolfBrain) -> void:
	if _dodging:
		_ready_at = brain.clock + cooldown
	_dodging = false

func can_interrupt(brain: WolfBrain) -> bool:
	return not brain.wolf.is_dodging

# de lado em relação ao golpe (pra longe da linha dele), sem parede no caminho, dentro da
# coleira e fora de outras zonas de perigo. Sem opção boa: pra trás, pra longe de quem ataca
func _pick_direction(brain: WolfBrain, threat: Dictionary) -> Vector2:
	var feet := brain.wolf_feet()
	var from: Vector2 = threat["from"]
	var to: Vector2 = threat["to"]
	var away := (feet - from).normalized() if feet != from else Vector2.DOWN
	var axis := (to - from).normalized() if from.distance_to(to) > 1.0 else away
	# perpendicular à linha do golpe, pro lado em que o lobo já está
	var perpendicular := axis.orthogonal()
	var off_line := feet - Geometry2D.get_closest_point_to_segment(feet, from, to)
	if off_line.dot(perpendicular) < 0.0:
		perpendicular = -perpendicular
	var reach := brain.wolf.dodge_component.distance
	for dir: Vector2 in [perpendicular, (perpendicular + away).normalized(), -perpendicular, away]:
		var end := feet + dir * reach
		if brain.wolf.test_move(brain.wolf.global_transform, dir * reach):
			continue # parede (ou outro corpo) no caminho
		if brain.leash_ratio(end) > 1.0 or not brain.threats_at(end, body_margin).is_empty():
			continue
		return dir
	return away

extends Hurtbox
class_name ShieldedHurtbox

# Hurtbox com escudo frontal (Tank, TDD 09): golpes que chegam pela frente são bloqueados.
# "Frente" = facing, que o dono atualiza todo frame (chama pra baixo). Golpe sem direção
# (Character.take_damage direto, como o Pulso temporal) não passa por aqui e não é bloqueado.

## Abertura (graus) do escudo, centrada no facing. 180 = toda a metade da frente
@export_range(0.0, 360.0) var shield_arc_deg: float = 180.0
## Liga/desliga o escudo (ex: quebrado, atordoado)
@export var shield_enabled := true

var facing := Vector2.LEFT # direção pra onde o dono olha (normalizada)

func blocks_hit(hit_dir: Vector2) -> bool:
	if super(hit_dir):
		return true
	if not shield_enabled or hit_dir.is_zero_approx():
		return false
	# o golpe vem DE -hit_dir: bloqueia se essa origem está dentro do arco da frente
	var from_dir := -hit_dir.normalized()
	return from_dir.dot(facing) >= cos(deg_to_rad(shield_arc_deg) * 0.5) - 0.0001

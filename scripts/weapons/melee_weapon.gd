
extends Weapon
class_name MeleeWeapon

signal attack_started
signal attack_finished

@export var max_combo: int = 1
@export var combo_window: float = 0.75
@export var attack_duration: float = 0.3 # duração do ataque, independente do cooldown

var combo_count: int = 1
var comboTimer: float = 0.0
var in_combo: bool = false

var is_attacking: bool = false
var _attack_timer: float = 0.0 # controla quanto tempo o dono fica executando o ataque


func _ready() -> void:
	super()
	automatic = false # 1 clique por ataque
	sprite = $Sprite2D


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	_atk_cooldown(delta) # 'delta' is the elapsed time since the previous frame.

	# O fim do ataque é independente do fim do cooldown
	if is_attacking:
		_attack_timer -= delta

		if _attack_timer <= 0.0:
			_finish_attack()

	if in_combo:
		comboTimer -= delta

		if comboTimer <= 0:
			combo_count = 1
			comboTimer = 0
			in_combo = false


func _atk_cooldown(delta: float) -> void:
	# Reutiliza a lógica de cooldown da classe Weapon
	# a AtkScene se destrói pelo próprio lifetime.
	# A MeleeWeapon controla somente o ataque e o cooldown.
	super._atk_cooldown(delta)

func _can_atk() -> bool:
	# Não permite outro ataque enquanto o atual estiver acontecendo
	# Também respeita os bloqueios definidos em Weapon
	return super._can_atk() and not is_attacking

func _combo_count() -> void:
	# se entrou aqui significa que acertou um hit
	# TODO: atualmente o combo avança ao executar o ataque,
	# não necessariamente quando acerta um alvo.
	comboTimer = combo_window # inicia o timer
	in_combo = true

	if combo_count < max_combo:
		combo_count += 1
	else:
		combo_count = 1 #começa em 1, 3 hits diferentes


func set_combo_count(value: int) -> void:
	combo_count = clampi(value, 1, maxi(1, max_combo))


func try_attack() -> void:
	# O dono solicita o ataque, a arma verifica se pode executar
	if not _can_atk():
		return

	# Inicia a duração do ataque
	is_attacking = true
	_attack_timer = maxf(attack_duration, 0.0)

	# Inicia o cooldown independentemente da duração do ataque
	blocked_by_cooldown = true
	atk_cooldownTimer = maxf(atk_cooldown, 0.0)

	# Avisa o dono que o ataque começou
	attack_started.emit()

	# A implementação especializada instancia a AtkScene
	atk()
	_combo_count()

	if _attack_timer <= 0.0:
		_finish_attack()


func _finish_attack() -> void:
	if not is_attacking:
		return

	is_attacking = false
	_attack_timer = 0.0

	# Avisa o dono que o ataque terminou
	attack_finished.emit()

func interrupt_attack() -> void:
	# Utilizado quando o ataque é interrompido por STUN/FREEZE
	if not is_attacking:
		return

	# Se a AtkScene ainda existir, interrompe também o golpe
	if is_instance_valid(atkInstance):
		if not atkInstance.is_queued_for_deletion():
			atkInstance.queue_free()
	
	# O cooldown não é cancelado.
	# Assim, uma interrupção não permite atacar imediatamente de novo.
	_finish_attack()

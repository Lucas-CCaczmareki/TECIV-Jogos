extends Node

# Esse script/node é um barramento global de evento
# SOMENTE signals, n vai ter estado nem lógica
# Os signals vão carregar dados, e não referências à nós (pra algo acessar o dado)

@warning_ignore("unused_signal")
signal camera_bounds_changed(bounds: Rect2)

@warning_ignore("unused_signal")
signal chunk_changed(chunk_id: int) # pode mudar o argumento depois, caso prefira usar ids igual o nome. ex: (1, 1) (1, 0)

@warning_ignore("unused_signal")
signal room_started(room_id: StringName)

@warning_ignore("unused_signal")
signal room_cleared(room_id: StringName)

# a partida falhou (player morreu, ou o lobo com vidas conectadas). reason: &"player" / &"companion"
@warning_ignore("unused_signal")
signal run_failed(reason: StringName)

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

# percepção dos inimigos: um inimigo passou a perseguir (viu alguém) / voltou a ficar calmo ou saiu.
# Vai o id (get_instance_id), não o nó. Quem precisa saber se há combate conta os ids (ex: o lobo)
@warning_ignore("unused_signal")
signal enemy_alerted(enemy_id: int)

@warning_ignore("unused_signal")
signal enemy_calmed(enemy_id: int)

# aviso de ataque (telegraph, padrão do Enemy): o golpe vai acertar a "cápsula" de from até to
# com raio radius daqui a delay segundos. from == to: círculo. Quem ouve: a IA do lobo (esquiva)
@warning_ignore("unused_signal")
signal enemy_attack_telegraphed(enemy_id: int, from: Vector2, to: Vector2, radius: float, delay: float)

# o golpe avisado acabou ou foi cancelado (stun, freeze, morte): a zona de perigo some
@warning_ignore("unused_signal")
signal enemy_attack_ended(enemy_id: int)

# menu de comandos do lobo (TDD 04): pra quem não tem relação com o lobo (ex: música)
@warning_ignore("unused_signal")
signal wolf_menu_opened

@warning_ignore("unused_signal")
signal wolf_menu_closed

# skills do lobo liberadas/equipadas mudaram (estado em Game; o lobo e a HUD releem)
@warning_ignore("unused_signal")
signal wolf_skills_changed

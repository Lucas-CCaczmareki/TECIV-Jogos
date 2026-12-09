extends Node

# Esse script/node é um barramento global de evento
# SOMENTE signals, n vai ter estado nem lógica
# Os signals vão carregar dados, e não referências à nós (pra algo acessar o dado)

@warning_ignore("unused_signal")
signal camera_bounds_changed(bounds: Rect2)

@warning_ignore("unused_signal")
# dica de controle (TutorialPopup na HUD). id: move, shoot, switch, wolf, item
signal tutorial_requested(id: StringName)

@warning_ignore("unused_signal")
# zoom da câmera do jogador (a Room do chefe pede mais aberto). zoom <= 0: volta ao normal
signal camera_zoom_requested(zoom: float)
## A câmera puxa o centro pra perto de um ponto do mundo (weight 0 = solta, 0.5 = meio do caminho)
signal camera_focus_requested(point: Vector2, weight: float)

@warning_ignore("unused_signal")
# ambiente (luz geral) de um trecho: a AmbientZone avisa, a ChunkManager aplica. id = instance id da zona
signal ambient_zone_entered(zone_id: int, color: Color, fade_time: float)
signal ambient_zone_exited(zone_id: int, fade_time: float)
signal chunk_changed(chunk_id: int) # pode mudar o argumento depois, caso prefira usar ids igual o nome. ex: (1, 1) (1, 0)

@warning_ignore("unused_signal")
signal room_started(room_id: StringName)

@warning_ignore("unused_signal")
signal room_cleared(room_id: StringName)

# um puzzle (com latch) foi concluído. O Game guarda o id pra ele voltar resolvido
@warning_ignore("unused_signal")
signal puzzle_solved(puzzle_id: StringName)

# algo foi concluído (puzzle, sala, troca de mapa): salvar o checkpoint, renascendo em `position`.
# Só o World escuta, é ele quem sabe o estado da partida
@warning_ignore("unused_signal")
signal checkpoint_requested(position: Vector2)

# o World salvou o checkpoint (a HUD mostra o aviso)
@warning_ignore("unused_signal")
signal checkpoint_saved

# baú aberto, inimigo do mapa derrotado ou totem que fica aceso. O Game guarda o id pro estado não voltar
@warning_ignore("unused_signal")
signal object_consumed(object_id: StringName)

# progresso de um puzzle (ex.: "Totens 2/4"), mostrado pela HUD
@warning_ignore("unused_signal")
signal progress_notice(text: String)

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

# mesmo aviso, mas a zona é um caminho com vários trechos (tiro que ricocheteia): cada trecho
# points[i] → points[i + 1] é uma cápsula de raio radius
@warning_ignore("unused_signal")
signal enemy_attack_telegraphed_path(enemy_id: int, points: PackedVector2Array, radius: float, delay: float)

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

# power-ups permanentes obtidos/equipados mudaram (estado em Game; jogador e lobo reaplicam)
@warning_ignore("unused_signal")
signal permanents_changed

# boss (TDD 09): a HUD mostra a barra e as falas; o World encerra a demonstração na vitória
@warning_ignore("unused_signal")
signal boss_started(boss_name: String, max_health: int)

@warning_ignore("unused_signal")
signal boss_health_changed(current: int, max_health: int)

# fase nova (2 ou 3). Quem ouve: HUD (e a música, quando houver)
@warning_ignore("unused_signal")
signal boss_phase_changed(phase: int)

# fala curta e quebrada do Rei durante a luta (GDD: a revelação acontece no combate)
@warning_ignore("unused_signal")
signal boss_line(text: String)

@warning_ignore("unused_signal")
signal boss_defeated

# ==============================================================================
# DIÁLOGO (TDD 13)
# ==============================================================================
# alguém do mundo quer uma conversa (DialogueData) na tela. tag identifica a resposta
@warning_ignore("unused_signal")
signal dialogue_requested(data: Resource, tag: StringName)
# a conversa acabou. choice: índice da opção escolhida (-1 = sem pergunta)
@warning_ignore("unused_signal")
signal dialogue_finished(tag: StringName, choice: int)

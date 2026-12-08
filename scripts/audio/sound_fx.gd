extends Resource
class_name SoundFx

# Um efeito sonoro (E13) com os ajustes de mixagem dele. Quem toca: Audio.play_2d / Audio.play_ui.
# Os pontos do jogo que têm som exportam um SoundFx vazio: sem stream, não toca nada.
# Variações (vários arquivos pro mesmo som): use um AudioStreamRandomizer como stream.

@export var stream: AudioStream
@export_range(-40.0, 12.0, 0.5) var volume_db := 0.0
## Variação aleatória do pitch (0.1 = entre 0.9 e 1.1)
@export_range(0.0, 0.5, 0.01) var pitch_variation := 0.05
## Bus da mixagem. Vazio: o padrão de quem toca (Weapons, Characters, World ou UI)
@export var bus: StringName = &""
## Quantas cópias desse som tocam ao mesmo tempo (a mais antiga é cortada)
@export_range(1, 16) var max_voices := 4
## Só 2D: distância (px) em que o som some
@export var max_distance := 2400.0

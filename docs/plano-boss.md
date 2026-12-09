# Plano de implementação: batalha do boss (Rei Corrompido) no Chunk2

## Contexto
O Chunk2 termina numa sala vazia (só o `Marker2D` `BossSpawn` em (664,1784)), aberta pela porta `Puzzle_Boss/Porta_Boss` depois dos 4 totens. O boss não existe em código. O GDD define o **Rei Corrompido**:
- 3 fases;
- 3 ataques comuns que escalam por fase;
- especiais por fase (Decreto, Investida, Relógio, Zona Congelada, Cristais, Eco).

O TDD manda herdar de `Enemy`, trocar de fase pelo `health_changed`, sortear ataques por peso e emitir `boss_started`/`boss_defeated`.

A sala atual (18×16 tiles, 1440×1280 px de mundo) cabe quase inteira na tela (zoom 0.5). Por isso precisa crescer antes de tudo.

## Andamento
- [x] Etapa 1: sala maior com pilares
- [x] Etapa 2: boss base, arena, fases, barra e vitória
- [x] Etapa 3: ataques comuns
- [x] Etapa 4: especiais da fase 1
- [x] Etapa 5: especiais da fase 2
- [x] Etapa 6: Cristais de Ancoragem
- [x] Etapa 7: balanceamento e documentação (Eco do Rei cortado pelo usuário)

**Decisões do usuário:**
- Sala de 29×26 com 4 pilares.
- Todos os ataques, em etapas.
- Fase 3 **sem** inimigos extras.
- Vitória: libera a sala, salva o checkpoint e mostra a tela "Fim da demonstração", depois volta ao menu.

**Como executar:** uma etapa por vez. Ao fim de cada uma: verificar, mostrar, **esperar o usuário testar** e só então commitar. Commit em português, uma linha, minúscula, sem ponto final e **sem coautor** (CLAUDE.md). Marcar a etapa em "Andamento" quando o usuário aprovar. Editar `.tscn` com a cena fechada no editor.

## Fatos do projeto que a implementação usa
- **Chunk2:** escala 5, tile = 16 px locais, local = tile × 16 + 8. Camadas `Ground` e `Walls` (TileMapLayer). A malha de navegação é gerada por `scripts/world/chunk.gd`.
- **Inimigo:** `Enemy` (`scripts/characters/enemies/enemy.gd`).
  - Nós obrigatórios: `HealthComponent`, `StaminaComponent`, `Hurtbox`, `FeetShape`, `AnimatedSprite2D` (`directional_sprite.gd`), `EnemyHealthBar`. Raiz com layer 32 e mask 43.
  - Já existem `knockback_resistance`, `restrain_immune`, `stun()`, `freeze()`, `_start_telegraph()`/`_on_telegraph_finished()` e `Events.enemy_attack_telegraphed`/`enemy_attack_ended` (a IA do lobo usa para esquivar).
  - Bons modelos: `tank.gd` (cria `AtkScene` sem arma), `charger.gd` (carga, faixa de aviso, stun na parede), `bomber.gd` + `Explosion.spawn()` (`scripts/combat/attacks/explosion.gd`) e `Bullet.tscn`.
  - Máscara de alvo dos ataques do boss: `512 | 1024` (hurtbox do player e do lobo), mais `1` para os projéteis pararem na parede.
- **Sala:** `Room` (`scripts/puzzles/room.gd`) tranca `entry_doors` ao entrar, roda ondas de `RoomSpawn`, abre ao limpar e emite `checkpoint_requested`. Sala limpa fica salva em `Game`. O respawn reconstrói o World, então **morrer na luta recomeça a luta** do `checkpoint_boss`.
- **Fluxo de telas:** `Main` (`scripts/core/main.gd`) troca menu, cutscene e World. `Game._with_main()` (`scripts/core/game.gd`) pede essas trocas. `CutsceneScreen` + `CutsceneData` (`assets/cutscenes/opening.tres` como exemplo).
- **IA do lobo:** `wolf_brain.gd` guarda **uma ameaça por id**. Para vários círculos simultâneos, emitir o telegraph com um id por círculo (`get_instance_id()` do círculo).
- **Mordida do lobo:** dá `stun_duration 0.4`. O boss precisa ignorar stun externo.
- **Sprite:** `assets/sprites/characters/enemies/boss/boss.png`, quadros de 64×64, 6 colunas × 8 linhas.
  - Linhas 0/1: idle (4 quadros) e walk (6) de frente.
  - Linhas 2/3: de costas.
  - Linhas 4/5: de lado, olhando para a direita.
  - Linhas 6/7: de lado. Conferir se olham para a esquerda; se forem iguais às 4/5, usar `flip_h`.
  - Não há animação de ataque nem de fase: usar tween (escala/brilho) e `modulate` por fase.

---

## Etapa 1: sala maior com pilares
- Editar o `tile_map_data` de `Ground` e `Walls` em `scenes/world/Chunk2.tscn` com um script Python no scratchpad. Ele decodifica o base64 (cabeçalho de 2 bytes, depois 12 bytes por célula: x, y, source, atlas x, atlas y, alternativa), altera as células e recodifica só esses dois arrays (diff mínimo).
  - Interior novo: tiles **x 34–62 × y 101–126** (29×26). Paredes: coluna 33 (estende para baixo), coluna 63 (nova) e linha 127 (nova). Remover a parede antiga da coluna 52 (y 101–116) e da linha 117 (x 33–52).
  - A coluna 63 fica a 1 tile do bloco vizinho (parede em x 65, y ≤ 106): conferir no mapa decodificado que não encosta.
  - Cada tile novo copia o atlas de um tile existente na mesma posição relativa: chão do interior atual, laterais das colunas 33/52, cantos e base da linha 117. Topo da linha 100 à direita do corredor: estender o padrão de x 42–51.
  - **4 pilares de 2×2** em `Walls`: (38–39, 105–106), (57–58, 105–106), (38–39, 121–122) e (57–58, 121–122). Copiar o visual de um bloco de parede solto já existente no salão do castelo. A coluna da porta (x 41) fica livre.
- Mover `BossSpawn` para o centro: tile (48,113), local **(776,1816)**.
- **Feito:** pilares de **2×3** (o mesmo desenho dos blocos do salão, atlas (1|3, 1/4/5)), em (38–39, 105–107), (57–58, 105–107), (38–39, 120–122) e (57–58, 120–122).
- **Pronto quando:**
  - O decode mostra a sala fechada, sem buraco, com a porta em x 41.
  - O Godot importa sem erro.
  - No jogo, os pilares bloqueiam o jogador e os tiros, e a malha contorna os pilares.
  - Renascer no `checkpoint_boss` não mostra a água: a regra x > 500 e y > 1000 de `water_divider.gd` continua valendo, porque a sala começa em x 544.

## Etapa 2: boss base, arena, fases, barra e vitória
- **Sinais novos** em `scripts/core/events.gd` (só dados, nunca nós):
  - `boss_started(boss_name: String, max_health: int)`
  - `boss_health_changed(current: int, max_health: int)`
  - `boss_phase_changed(phase: int)`
  - `boss_line(text: String)`: falas curtas do Rei
  - `boss_defeated`
- **`scripts/characters/enemies/boss/boss.gd`** (`class_name Boss extends Enemy`).
  - Exports:
    - `max_health` (início em ~2400, a ajustar);
    - `phase_thresholds := [0.66, 0.33]`;
    - `move_speed`, `rest_time_by_phase`;
    - `phase_lines: Array[String]`;
    - `phase_tints: Array[Color]`, `phase_scale`.
  - `knockback_resistance = 1`, `restrain_immune = true`, `detection_range` cobrindo a sala.
  - **Ciclo:** `IDLE_BETWEEN` (anda até uma distância média do alvo via `_move_toward`, por `rest_time`) → sorteia um ataque → `ATTACKING` → volta.
  - **Fase:** em `_on_health_changed`, quando a vida cruza um limiar:
    - cancela o ataque em curso;
    - ~1,5 s invulnerável (`hurtbox.set_detectable(false)`), com tween de escala e brilho;
    - troca o `modulate` e a escala;
    - emite `boss_phase_changed` e `boss_line`.
  - **`stun()` sobrescrito:** ignora stun externo (mordida). Um `_stagger(duração)` interno é usado pela Investida.
  - Pulso temporal: localizar como ele causa dano e limitar a 5% da vida máxima no boss (GDD).
  - `_ready` emite `boss_started`. `health_changed` repassa para `boss_health_changed`. `_on_died` emite `boss_defeated` antes do `super()`. Sem `persist_id` próprio: quem guarda a vitória é a Room.
- **Ataques como nós:** `scripts/characters/enemies/boss/boss_attack.gd` (`class_name BossAttack extends Node`).
  - Exports `min_phase`, `weight`, `cooldown`.
  - `func run(boss: Boss) -> void` (corrotina) e `func cancel()`.
  - Os ataques ficam como filhos de `Attacks` na cena do boss, editáveis no Inspector. O boss sorteia por peso entre os que têm `min_phase <= phase` e estão fora do cooldown. Nunca repete o mesmo duas vezes seguidas.
  - Nesta etapa, nenhum ataque: o boss só anda.
- **`scenes/characters/enemies/Boss.tscn`:**
  - Nós obrigatórios do `Enemy`.
  - `SpriteFrames` com `idle_/walk_` × `down/up/left/right` a partir do `boss.png`.
  - Escala para ficar com ~2,5× a altura do player (conferir comparando com o Tank).
  - Hurtbox no corpo. `EnemyHealthBar` escondida (a barra é a da HUD).
- **Arena em `Chunk2.tscn`:** nó `Sala_Boss`, instância de `scenes/puzzles/Room.tscn`.
  - Shape da área cobrindo o interior **a partir da linha 104**, para a porta não fechar com o jogador no vão.
  - `room_id = &"c2_boss"`, `entry_doors = [Porta_Boss]`, `checkpoint_point = checkpoint_boss`, `enemy_container` próprio.
  - Um `RoomSpawn` (`scene = Boss.tscn`, `wave 0`) **no lugar do `BossSpawn`**, renomeado para `BossSpawn`.
  - Os `SpawnPoints` da Room em pontos afastados da entrada.
- **Barra do boss na HUD** (`scripts/ui/hud_manager.gd` e `World.tscn`): barra larga no rodapé com nome e marcas dos limiares.
  - Aparece em `boss_started`, atualiza em `boss_health_changed` e some em `boss_defeated`.
  - `boss_line` mostra o texto em itálico abaixo da barra por ~2,5 s.
- **Vitória:**
  - `Main` ganha `@export var ending_cutscene: CutsceneData` e `show_ending()`: toca a cutscene e, no `finished`, `show_menu()`.
  - `Game.finish_demo()` chama `_with_main(main.show_ending)`.
  - Criar `assets/cutscenes/ending.tres` com 1 ou 2 páginas de texto ("Fim da demonstração", agradecimento). O usuário troca o texto e as imagens depois.
  - O World escuta `boss_defeated`: espera ~2,5 s (a Room já abriu a porta e salvou o checkpoint) e chama `Game.finish_demo()`.
- **Feito:**
  - `Boss.tscn` com escala 1.1 (cerca de 3× a altura do jogador), `max_health = 2400` e `base_speed = 120`. `SpriteFrames` em `assets/sprites/characters/enemies/boss/boss_frames.tres`: linhas 4/5 olham para a direita e 6/7 para a esquerda (espelhadas).
  - A barra de cima da cabeça fica transparente (`self_modulate`): só serve de referência para o "!" e o losango do Atrair.
  - `Sala_Boss/Room` em (776,1848), área de 464×368 a partir da linha 104. O `RoomSpawn` `BossSpawn` fica em (776,1816) e os inimigos vão para `Sala_Boss/Inimigos`.
  - `BossAttack.wait()` usa um Timer próprio: a corrotina não volta com o boss já liberado.
  - `Boss.force_attack(nome)` serve para testar ataques.
  - Pulso temporal: `item_data.gd` respeita `pulse_damage_cap()` (5% = 120).
  - `World.ending_delay = 3.0` e `assets/cutscenes/ending.tres` (texto provisório, sem imagens), ligado em `Main.tscn`.
- **Pronto quando:**
  - Entrar na sala fecha e tranca a porta e o boss nasce no centro.
  - A barra aparece, as fases trocam em 66% e 33% com fala e tint.
  - Matar o boss abre a porta, salva o checkpoint, mostra o fim e volta ao menu.
  - Morrer na luta recomeça do `checkpoint_boss` com o boss de vida cheia.
  - Depois de vencer, o respawn volta com a sala limpa e sem boss.

## Etapa 3: ataques comuns (escalam por fase)
Cada ataque tem um script em `scripts/characters/enemies/boss/attacks/` e um nó em `Boss.tscn`, com os valores por fase em arrays exportados.

**Leque de Estilhaços** (`fan_attack.gd`)
- Aviso de ~0,5 s: marcador "!" e boss levantando o braço (tween).
- Dispara 5 `Bullet` em leque de ~60° na direção do alvo, com máscara `1 | 512 | 1024` e velocidade de ~550.
- Por fase:

| Fase | Leques | Detalhe |
|---|---|---|
| 1 | 1 | — |
| 2 | 2 | 0,35 s entre eles |
| 3 | 3 | ângulo variando ±15° |

**Chuva de Escombros** (`debris_attack.gd`)
- Quantidade de círculos por fase: 3, depois 4, depois 5.
- Posições:
  - um sobre o jogador;
  - um sobre o lobo, se estiver na sala;
  - o resto sorteado perto do jogador e dentro da malha.
- Novo `scripts/effects/danger_circle.gd`: círculo que se preenche durante ~1,0 s, com z -1.
- Emite o telegraph para o lobo com o id do próprio círculo.
- Ao fim, `Explosion.spawn(..., mask 512|1024)` em todos juntos.

**Orbes Perseguidores**
- Novo `scenes/combat/attacks/HomingOrb.tscn` + `scripts/combat/attacks/homing_orb.gd`.
- Orbe lento que gira em direção ao alvo, com curva limitada:

| Fase | Orbes | Velocidade |
|---|---|---|
| 1 | 2 | ~180 |
| 2 | 2 | ~260 |
| 3 | 3 | ~260 |

- Vida útil de ~5 s.
- Explode (`Explosion.spawn` pequena) ao tocar a hurtbox do player ou do lobo, ou uma parede (layer 1).
- **Destrutível:** `Hurtbox` + `HealthComponent` pequenos na layer 2048, então as balas do player acertam.
- **Atrair:** ver como `taunt_skill` encontra os alvos. O orbe expõe `taunt(source, duration)` e passa a seguir o lobo.

**Feito:**
- Nós `LequeEstilhacos` (peso 1.2), `ChuvaEscombros` (peso 1, cooldown 3 s) e `OrbesPerseguidores` (peso 0.8, cooldown 7 s) em `Boss/Attacks`. Valores por fase em arrays exportados.
- **Alvo do boss:** o jogador, e não o mais próximo como nos inimigos comuns. Sem isso, o lobo colado mordendo puxava todos os ataques. O Atrair continua valendo, e `nearest_target()` fica para a Investida (lobo como isca). A Chuva mira o lobo também.
- **Balas do boss:** `Bullet.tscn` com escala 2.5, z 1 e tom roxo, nascendo 60 px à frente do peito. Sem isso ficavam escondidas atrás do sprite.
- **Orbe:** explode só no alvo que persegue (jogador, ou lobo depois do Atrair) ou na parede; a explosão pega quem estiver perto. Ao fim do tempo só se desfaz. O Atrair alcança o grupo `tauntable` (`taunt_skill.gd`).
- Helpers do boss para os ataques: `telegraph()`, `end_telegraph()`, `muzzle_position()`, `aim_target()`, `windup_pose()` e `release_pose()`.

**Pronto quando:** os três aparecem nas três fases com as quantidades da tabela do GDD, a IA do lobo esquiva dos círculos e os orbes podem ser destruídos e atraídos.

## Etapa 4: especiais da fase 1 (`min_phase = 1`)
**Decreto da Coroa** (`decree_attack.gd`)
- A coroa brilha por ~0,8 s (flash do sprite).
- Dispara um anel de ~24 balas lentas (~280) com uma brecha de 3 balas num ângulo sorteado.
- O Proteger absorve naturalmente, porque é um escudo no `HealthComponent`.

**Investida do Cavaleiro** (`charge_attack.gd`, segue o `charger.gd`)
- Mira o alvo do `_pick_target()` (pode ser o lobo, que serve de isca) e mostra uma faixa `Line2D` por ~0,8 s.
- Carrega em linha reta com uma `Hitbox` de contato (máscara 1536).
- **Bateu em parede ou pilar:** `_stagger(2.5)`, com estrelas ou flash. Durante o stagger, recebe dano ×1,5 (a "principal janela de dano").
- **Não bateu:** para depois da distância máxima.

**Feito:**
- `DecretoCoroa` (peso 0.9, cooldown 6 s): 24 balas douradas a 280 px/s com brecha de 3. Anéis por fase: 1, 1, 2 (o GDD não define escala).
- `InvestidaCavaleiro` (cooldown 5 s): mira com `Boss.nearest_target()`, a 1400 px/s por até 2200 px. A faixa de aviso é cortada na primeira parede. Dano de contato: 40, empurrão 900.
  - Parede ou pilar: `Boss.stagger(2.5)`.
  - A `Hitbox` e a faixa são criadas por código no primeiro uso.

**Pronto quando:** dá para atravessar o anel pela brecha, a Investida atordoa ao bater num pilar e o lobo serve de isca.

## Etapa 5: especiais da fase 2 (`min_phase = 2`)
**Relógio** (`clock_attack.gd`)
- O boss para. Um ponteiro-laser (`Line2D` z 15, como a mira do Sniper) aparece fino por 0,8 s no ângulo inicial.
- Depois varre ~360° em ~4 s.
- Um raycast com máscara 1 corta o laser no pilar ou na parede: **é aí que se esconde**.
- Dano contínuo: tick de 0,2 s em quem cruza o segmento (shape query de segmento contra as hurtboxes 512/1024).

**Zona Congelada** (`frozen_zone_attack.gd` + `scripts/effects/frozen_zone.gd`)
- 2 ou 3 manchas circulares (Area2D) por ~6 s.
- **Jogador dentro:** fica lento. Usar o multiplicador de velocidade do player, se existir; senão, criar um `speed_mult` simples.
- **Balas do player que entram:** param e ficam guardadas. Ao fim da mancha, cada uma volta como bala inimiga na direção oposta.
- **Mordida do lobo na mancha** (overlap com a hitbox do lobo, layer 16): dissipa a mancha e gasta Vínculo (ver a API do Vínculo no lobo).

**Feito:**
- `Relogio` (fase 2+, cooldown 8 s): o ponteiro aparece fino por 0,9 s, 70° antes do jogador, e gira uma volta em 4 s (3,2 s na fase 3), em sentido sorteado.
  - O raycast corta o laser na parede ou pilar.
  - O dano (25) é checado **todo frame**, com intervalo de 0,25 s por alvo. Com tick fixo, o ponteiro pulava por cima de quem estava longe.
  - Quem está esquivando não é atingido.
- `ZonaCongelada` (fase 2+, cooldown 9 s): manchas de 150 px (2/2/3 por fase); a primeira cai perto do jogador.
  - 0,6 s de aviso antes de agir. Lentidão de 50% via `Character.apply_slow()`, separada do `speed_mult` dos power-ups.
  - As balas do jogador (máscara com 2048) ficam presas e voltam como balas do boss no fim da mancha.
  - A mordida do lobo, com a `Hitbox` ligada dentro da mancha, dissipa e gasta 15 de Vínculo. A checagem é por distância, porque a Hitbox não é detectável.

**Pronto quando:** os pilares bloqueiam o laser, as manchas deixam lento e devolvem as balas, e o lobo dissipa as manchas.

## Etapa 6: Cristais de Ancoragem (fase 3)
- `Sala_Boss/Cristais`: 3 `Marker2D` em pontos escondidos (atrás dos pilares, nos cantos), no grupo `boss_crystal_point`. Ficam na cena e podem ser movidos no editor.
- Ao entrar na fase 3, o boss cria 3 cristais nesses pontos.
  - Novo `scenes/characters/enemies/BossCrystal.tscn`: StaticBody + `Hurtbox` + `HealthComponent`, layer 2048, acertável pelo player e pelo lobo.
  - Enquanto houver cristal vivo, o boss tem redução de dano de ~80% e um anel visual (`ShieldBubble`/`SkillFX`).
  - Cada cristal destruído abre uma janela de ~4 s com dano cheio. Sem cristais, a redução acaba.
- **Feito:**
  - Pontos em `Sala_Boss/Cristais`: `Cristal_NE` (976,1648), `Cristal_SO` (576,2000) e `Cristal_SE` (976,2000), atrás dos pilares e longe da porta.
  - O `BossCrystal` (`scripts/characters/enemies/boss/boss_crystal.gd`) tem 120 de vida e não bloqueia passagem. Nasce no fim da transição para a fase 3.
  - **Defesa:** com cristal de pé, o boss leva 20% do dano e mostra a bolha azul. Cada cristal quebrado abre 4 s de dano cheio; sem cristais, o dano volta ao normal.
  - Os exports ficam no grupo "Cristais de Ancoragem" do Boss. Os cristais somem quando o boss sai da árvore.
- **Simplificação:** sem a "corrente" que prende o lobo do GDD. Fica anotada como pendência no `plano-boss.md`.

## Etapa 7: balanceamento e documentação
- **Eco do Rei: cortado** pelo usuário (é o primeiro da ordem de corte do TDD). Se voltar: `BossAttack.run()` já recebe o conjurador. O eco seria um `Boss` translúcido de pouca vida, com `restrain_immune = false`, repetindo o `_last_attack` uma vez.
- Valores atuais para ajustar jogando. Tudo fica no Inspector do `Boss` e dos nós em `Boss/Attacks`:
  - **Boss:** 2400 de vida. Fases em 66% e 33%. Descanso entre ataques de 1,6 / 1,2 / 0,9 s.
  - **Dano no jogador (300 de vida):**

| Ataque | Dano |
|---|---|
| Leque | 20 por bala |
| Escombros | 35 |
| Orbe | 30 |
| Decreto | 20 por bala |
| Investida | 40 |
| Relógio | 25 por passagem |
| Bala devolvida | até 25 |

  - **Dano no boss:** ×1,5 atordoado pela Investida, ×0,2 com cristal de pé, Pulso temporal limitado a 120.
- O `README.md` marca G8 e G9 como feitos.

## Ajustes depois do primeiro teste
- **Movimento:**
  - O Rei não anda mais atrás do alvo. Entre ataques fica parado, virado para o jogador.
  - Ele se reposiciona com um avanço rápido, que não causa dano, para um ponto de flanco em volta do jogador (50–120° de giro, ~650 px).
  - Ele avança quando a posição está ruim (perto ou longe demais, sem linha de visão, colado na parede) e às vezes sem motivo (`dash_chance`).
  - O corpo não colide mais com o lobo (máscara 35).
- **Alvos:**
  - Os ataques focam o jogador.
  - A Investida só mira o lobo se ele foi deixado de isca (Ficar parado ou Mover) e está mais perto, ou se usou o Atrair.
- **Ritmo:**
  - Projéteis mais lentos: leque 380, decreto 220, balas devolvidas 380.
  - O Relógio varre em 7 s (5,5 s na fase 3).
- **Visibilidade:**
  - As balas ganharam contorno escuro e brilho.
  - Círculos de escombros e faixa da Investida em amarelo, com borda escura.
- **Cristais:** nascem nos SpawnPoints Norte, Sudeste e Sudoeste da Room, perto do centro.

## Pendências
- **Música:** `Events.boss_started` e `boss_phase_changed` já existem; falta o sistema de áudio (uma faixa por fase) e os rugidos.
- **Arte:**
  - não há sprites de ataque nem das fases 2 e 3 (hoje: tom e escala por fase, pose de erguer);
  - orbes, cristais, manchas e o laser são procedurais.
- **Textos:** falas do Rei (`phase_lines`) e a tela final (`assets/cutscenes/ending.tres`) são provisórios, sem imagens.
- **Cristais:** sem a corrente que prende o lobo (GDD: "Trocar posição ajuda a libertá-lo").
- **GDD/TDD:** o GDD tem inimigos extras na arena e não diz como o Decreto escala; registrar as decisões daqui. O TDD cita `boss_started`/`boss_defeated`; os sinais criados são esses mais `boss_health_changed`, `boss_phase_changed` e `boss_line`.

---

## Verificação (todas as etapas)
- `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --import` sem erros de script.
- Script headless no scratchpad, rodado com limite de tempo:
  1. Instanciar `Main` com `Game.checkpoint_chunk = "res://scenes/world/Chunk2.tscn"` e `Game.checkpoint_position` = posição global do `checkpoint_boss`.
  2. Marcar o puzzle dos totens como resolvido, `Game.companion_met = true` e `main.start_world()`.
  3. Mover o player para dentro da sala.
  4. Conferir: porta trancada, `Boss` no container, `boss_started` emitido.
  5. Aplicar dano até cada limiar e conferir `boss_phase_changed` 2 e 3.
  6. A partir da etapa 3, forçar cada ataque (`boss.force_attack(name)`) e conferir que não há `ERROR` no log.
  7. Matar o boss: `room_cleared`, checkpoint salvo e `Main` mostrando a cutscene final.
  8. `Game.respawn()` volta sem boss.
- Etapa 1: o decode do tilemap impresso como ASCII mostra a sala fechada, com os pilares e a porta.
- Teste manual do usuário a cada etapa (opções de teste em `scenes/World.tscn`) antes do commit.

# Plano de implementação: conteúdo do Chunk2 (por etapas)

## Contexto
`scenes/world/Chunk2.tscn` hoje só tem tilemaps, `PlayerSpawnPoint` e `DivisorAgua`. Este plano coloca o que
está no desenho do mapa: 14 inimigos, 6 baús, o puzzle do baú (3 totens com tempo + lobo + troca), os 4
totens que abrem a sala do boss (sem tempo) e a sala do boss vazia.

Desenho de referência (roxo escuro: início, amarelo: baú, lilás: boss, vermelho: inimigo, verde: puzzle):

![Mapa planejado do Chunk2](plano-chunk2-mapa.png)

## Andamento
- [x] Etapa 0: água no castelo
- [x] Etapa 1: inimigos
- [x] Etapa 2: baús
- [x] Etapa 3: totens e porta do boss
- [x] Etapa 4: puzzle do baú
- [x] Etapa 5: sala do boss e fechamento

**Como executar:** uma etapa por vez, na ordem. Ao fim de cada uma: verificar, mostrar o resultado e
esperar o usuário testar antes de commitar. Marcar a etapa em "Andamento" quando o usuário aprovar.
Commits: mensagem em português, uma linha só, minúscula, sem ponto final e **sem coautor** (`fix:`/`docs:`
quando fizer sentido).

## Decisões do usuário
- Puzzle do baú: acertar os 3 totens dentro do tempo abaixa os espinhos por pouco tempo; em slow motion o lobo
  entra, e a skill Trocar posição leva o jogador até o baú.
- Porta do boss: só os **4 totens do castelo**, sem limite de tempo. Os 3 do puzzle do baú são opcionais.
- Boss: **só a sala vazia**.
- Recompensas dos baús: **decidir depois**.
- **Todo o conteúdo fica na cena** (`Chunk2.tscn`): inimigos, baús, totens, portas, espinhos e markers são nós
  salvos, visíveis e movíveis no editor. Nada é instanciado por código e **não há `chunk2.gd`**; a cena
  continua com `chunk.gd`. Script novo só para comportamento de componente (os espinhos), ligado por exports.
- Totens do boss já acesos **continuam acesos** depois de morrer, mesmo antes do 4º.

## Decisões assumidas (confirmar ao testar)
- Espinhos abaixados não bloqueiam ninguém: o jogador pode tentar correr, e só o tempo impede.
- O puzzle do baú só conclui (e salva checkpoint) quando o **baú é aberto**; aí os espinhos abaixam de vez.
- Os totens do puzzle do baú (com tempo) não são salvos: apagam se o tempo acabar ou se o jogador morrer.
- Não há Room no desenho, então os checkpoints do mapa são: entrada, puzzle do baú e totens do boss.
- Inimigos soltos (sem Room), com os tipos que já existem.

## Fatos do projeto que a implementação precisa saber
- Chunk2: escala 5; tile = 16 px locais; **local = tile × 16 + 8** (centro do tile). Todas as posições abaixo
  são locais e já conferidas como chão (`Ground` sem `Walls`).
- Nó colocado na cena já persiste sozinho: inimigo morto e baú aberto não voltam (`Game.persistent_id`,
  `Events.object_consumed`).
- `PuzzleController` (`scripts/puzzles/puzzle_controller.gd`): `Rule.ALL` / `TIME_WINDOW`, `doors`,
  `checkpoint_point`, restaura via `restore_solved()` dos elementos.
- `Totem` (`scenes/puzzles/Totem.tscn`, ainda sem uso): ativa com qualquer arma de fogo e com a mordida do lobo.
- Skill Trocar posição não tem limite de alcance e atravessa paredes; exige os dois destinos perto da malha.
- Menu do lobo: tempo a 0.25×, lobo anda no WASD sem malha, paredes (layer 1) o param.
- Balas e laser param em qualquer corpo da layer 1, menos os do grupo `low_obstacle` (espinhos do baú).
- Malha de navegação é gerada em `scripts/world/chunk.gd`; só refaz com sinais de Door, Room, PressurePlate e TimedSpikes.
- Inimigos e baús não precisam de código: instâncias salvas na cena têm `owner` e já persistem.
- Editar `.tscn` com a cena fechada no editor (ou pedir para recarregar antes de salvar).

---

## Etapa 0: preparação e água no castelo
- Criar uma branch nova a partir da `main` (já tem os checkpoints).
- **Bug que os checkpoints do castelo expõem:** `scripts/world/water_divider.gd` decide "castelo" só por
  `x > divisor.x`; renascer na antessala ou na sala do boss mostraria a água. Em `_is_castle_side`, somar a
  regra: **x > 500 e y > 1000**. Esses valores são **locais da chunk** e o script recebe posição global
  (escala 5), então converter antes com `(get_parent() as Node2D).to_local(point)` e comparar também o
  divisor em local (`position.x`). A área externa vai só até x ≈ 432.
- **Pronto quando:** nascer em (664,1520) esconde a água; nascer na entrada mostra; a ponte continua igual.

## Etapa 1: inimigos
- Em `Chunk2.tscn`, nó `Inimigos` (Node2D, y_sort) com 14 instâncias salvas na cena de `scenes/characters/enemies/`:

| Área | Posições | Tipo sugerido |
|---|---|---|
| Sala do puzzle | (104,168) | SoldierA_Sword |
| Ilha grande | (408,344) (264,440) (392,440) (168,536) | Slime, Sword, Sword, Spear |
| Ilha do meio | (152,728) (328,712) (296,840) (248,920) | Sword, Slime, Spear, Sword |
| Salão do castelo | (920,808) (936,904) (984,1032) | Hammer, Spear, Sword |
| Sala em L | (648,1288) | Hammer |
| Corredor sul | (1240,1160) | Spear |

- **Pronto quando:** 14 inimigos sem ficar presos em parede, seguem pela malha, e mortos não voltam no respawn.
  Nenhum alcança o `PlayerSpawnPoint` (168,1224) logo na entrada.

## Etapa 2: baús
- Nó `Baus` com 6 instâncias de `scenes/interactables/Chest.tscn`, `reward_type = POWER_UP`,
  `reward_id` único:

| reward_id | Local | Posição |
|---|---|---|
| `c2_puzzle` | dentro dos espinhos (etapa 4) | (216,99) |
| `c2_ilha` | reentrância oeste da ilha do meio | (72,920) |
| `c2_torre` | sala do topo direito | (1128,88) |
| `c2_alcova` | alcova no centro do salão | (1048,856) |
| `c2_sala_l` | sala em L | (904,1208) |
| `c2_lateral` | sala lateral | (1064,1240) |

- Sem código nesta etapa: a recompensa será ligada depois pelo `reward_id`. **Até lá os baús abrem sem dar nada.**
- **Pronto quando:** os 6 abrem com F, têm ids diferentes e não voltam no respawn.

## Etapa 3: 4 totens e porta do boss
- Nó `Puzzle_Boss` com:
  - 4 `Totem.tscn`: (1080,280) sala do topo direito, (1256,728) canto NE do salão, (808,856) recuo oeste do
    salão, (904,1176) sala em L.
  - `Door` no corredor do boss (664,1608), `player_can_open = false`, tamanho normal: o corredor foi
    estreitado para 1 tile nesse trecho (`Walls`, tiles x 40 e 42, y 98-100).
  - `PuzzleController`: `Rule.ALL`, os 4 totens, a porta, `open_doors_on_solve = false` (o 4º totem só
    **destranca**; o jogador abre com F, e é aí que o puzzle conclui e salva), `latch = true`.
  - `checkpoint_point`: Marker2D em (664,1520), antes da porta (GDD: checkpoint antes do boss).
- **Totem aceso é salvo na hora** (não move o checkpoint): `totem.gd` ganha `@export var keep_lit := false`,
  ligado só nestes 4. Ao ativar, emite `Events.object_consumed(Game.persistent_id(self))`; em `_enter_tree`,
  se já salvo, começa aceso (antes do `_ready` do controller, que lê `is_active()`). Nova partida zera.
- Retorno para o jogador: `PuzzleController` ganha `@export var progress_text := ""` (aqui: `Totens %d/%d`).
  Se preenchido, a cada ativação atualiza `Game.objective` (visível no pause) e mostra um aviso curto na HUD,
  reaproveitando o aviso de checkpoint de `scripts/ui/hud_manager.gd` (generalizar para receber o texto,
  via signal no `Events`).
- **Pronto quando:** 3 totens não destrancam; o 4º destranca sem limite de tempo; abrir com F salva; respawn volta com porta aberta
  e totens acesos; morrer antes do 4º mantém acesos os que já estavam, e acender os que faltam abre a porta. Conferir que cada totem é acertável a tiro e mordida.

## Etapa 4: puzzle do baú (3 totens com tempo + espinhos)
- `PuzzleController`: `@export var complete_on_solve := true` e `complete()` público. Com `false`,
  resolver não salva nem torna definitivo, e `reset_puzzle()` continua funcionando. O padrão não muda os
  puzzles existentes.
- `Puzzle_Bau/Espinhos` (script `scripts/puzzles/timed_spikes.gd`): os `SpikeBarrier` filhos formam o anel em
  volta do baú; para mudar o formato, mover, duplicar ou apagar filhos. Cada um com
  `disable_collision_for_test = false`.
  - Exports `controller` e `chest`, ligados na cena.
  - `open_for(open_time)`: `set_raised(false)`, sem colisão para ninguém; o que impede o jogador é o tempo curto.
    Ao acabar, sobem e `controller.reset_puzzle()`.
  - `open_forever()`: `set_raised(false)` e `layout_changed`, que faz `chunk.gd` refazer a malha.
  - Os tiros passam por cima destes espinhos (grupo `low_obstacle`, tratado em `atk_scene.gd` e `laser.gd`);
    os do Chunk1 continuam barrando.
  - `SpikeBarrier`: `pressure_plate` agora é opcional; `set_raised()` público.
- Layout ajustado pelo usuário: baú no canto (216,99), 5 espinhos fechando o canto, totens em (26,104),
  (-42,168), (232,232).
- Nó `Puzzle_Bau`: `PuzzleController` com `TIME_WINDOW`,
  `window_time = 3.0`, `complete_on_solve = false`, sem portas; `checkpoint_point` em (120,200).
- Valores iniciais: `open_time = 1.0` s de jogo (≈4 s reais no menu do lobo). Ajustáveis no Inspector.
- **Pronto quando:**
  - 3 totens em até 3 s abaixam os espinhos; fora do tempo apagam;
  - o jogador não chega a tempo correndo de onde atira; o lobo (no menu) chega;
  - com o lobo dentro, Trocar posição leva o jogador para junto do baú (mesmo com os espinhos já levantados);
  - abrir o baú libera a saída e salva; respawn volta com espinhos abaixados, sem baú;
  - se os espinhos subirem com o lobo em cima, ele não fica preso.
- Riscos a testar jogando: Vínculo suficiente para andar e trocar; chamar o lobo com C de dentro do anel;
  se 3 s deixa o puzzle fácil demais com o revólver; o que acontece se os espinhos subirem com o **jogador**
  em cima (a física pode empurrá-lo para dentro do canto).

## Etapa 5: sala do boss e fechamento
- Sala do boss (x 544-832, y 1616-1872) vazia, com `Marker2D` `BossSpawn` em (664,1784) para o plano do boss.
  Não colocar `Room` sem `RoomSpawn`: ela se daria por limpa na hora.
- Percorrer o mapa inteiro do início à sala do boss e revisar posições.
- Atualizar `docs/plano-chunk2.md` com o que mudou e o que ficou pendente: boss, recompensas dos baús,
  como liberar Restringir/Proteger/Runa extra, arte dos totens.

## O que mudou em relação ao plano original
- Porta do boss: o 4º totem **destranca** em vez de abrir, e a porta tem tamanho normal (corredor de 1 tile).
- Puzzle do baú: a grade planejada deu lugar a espinhos (`SpikeBarrier`) que, abaixados, não bloqueiam
  ninguém; o que impede o jogador é o tempo. Não há `TimedCage`.
- Tiros passam por cima dos espinhos do baú.
- Baú do puzzle no canto da sala, e totens reposicionados.
- Lobo teleportando para longe ao carregar a chunk: corrigido em `companion.gd` (etapa 1).

## Pendências
- **Boss:** a sala está vazia, só com o `BossSpawn`. Se usar `Room`, ela precisa de `RoomSpawn`.
- **Depois do boss:** o Chunk2 não tem `ChunkExit`.
- **Recompensas dos baús (feito):** `c2_ilha` SMG, `c2_torre` Sniper, `c2_alcova` Cartucheira, `c2_sala_l` Elo
  reforçado, `c2_lateral` Runa extra, `c2_puzzle` Coldre extra; o baú do Chunk1 dá a Escopeta. Configuradas no
  próprio baú (`weapon_scene`/`item`). O Pulso temporal fica solto antes da porta do boss.
- **Lobo:** definir onde liberar Restringir, Proteger e a Runa extra.
- **Arte:** totens.

---

## Verificação (todas as etapas)
- `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --import` sem erros de script.
- Script headless no scratchpad: instanciar `Main`, `Game.checkpoint_chunk = "res://scenes/world/Chunk2.tscn"`,
  `Game.companion_met = true`, `main.start_world()`; conferir os critérios da etapa e que não há `ERROR` no log.
  - Matar inimigos depois de `await physics_frame` (senão o slime não divide).
  - Rodar com limite de tempo: erro no script deixa o Godot aberto.
- Repetir um respawn (`Game.respawn()`) em cada etapa.
- Teste manual do usuário: `start_with_companion` e as opções de teste ficam em `scenes/World.tscn`.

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
- [ ] Etapa 4: puzzle do baú
- [ ] Etapa 5: sala do boss e fechamento

**Como executar:** uma etapa por vez, na ordem. Ao fim de cada uma: verificar, mostrar o resultado e
esperar o usuário testar antes de commitar. Marcar a etapa em "Andamento" quando o usuário aprovar.
Commits: mensagem em português, uma linha só, minúscula, sem ponto final e **sem coautor** (`fix:`/`docs:`
quando fizer sentido).

## Decisões do usuário
- Puzzle do baú: acertar os 3 totens dentro do tempo abre a grade por pouco tempo; em slow motion o lobo
  entra, e a skill Trocar posição leva o jogador até o baú.
- Porta do boss: só os **4 totens do castelo**, sem limite de tempo. Os 3 do puzzle do baú são opcionais.
- Boss: **só a sala vazia**.
- Recompensas dos baús: **decidir depois**.
- **Todo o conteúdo fica na cena** (`Chunk2.tscn`): inimigos, baús, totens, portas, grade e markers são nós
  salvos, visíveis e movíveis no editor. Nada é instanciado por código e **não há `chunk2.gd`**; a cena
  continua com `chunk.gd`. Script novo só para comportamento de componente (a grade), ligado por exports.
- Totens do boss já acesos **continuam acesos** depois de morrer, mesmo antes do 4º.

## Decisões assumidas (confirmar ao testar)
- A grade "aberta" deixa passar **só o lobo**; senão o jogador entraria andando e pularia a troca.
- O puzzle do baú só conclui (e salva checkpoint) quando o **baú é aberto**; aí a grade abre de vez.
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
- Balas e laser param em qualquer corpo da layer 1.
- Malha de navegação é gerada em `scripts/world/chunk.gd`; só refaz com sinais de Door, Room e PressurePlate.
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
| `c2_puzzle` | dentro da grade (etapa 4) | (184,136) |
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

## Etapa 4: puzzle do baú (3 totens com tempo + grade)
- `PuzzleController`: adicionar `@export var complete_on_solve := true` e `complete()` público. Com `false`,
  resolver não salva nem torna definitivo, e `reset_puzzle()` continua funcionando. O padrão não muda os
  puzzles existentes.
- Novo `scenes/puzzles/TimedCage.tscn` + `scripts/puzzles/timed_cage.gd`:
  - A cena traz os nós prontos: StaticBody2D na layer 1, 4 `CollisionShape2D` (64×64 locais) e o visual
    provisório como nós (`Polygon2D`/`Line2D`), sem desenhar por código. Instanciada em (192,144).
  - Exports `controller` e `chest`, ligados na cena.
  - `open_for(open_time)`: exceção de colisão **só com o lobo** (mesma ideia de
    `scripts/world/player_barrier.gd`); ao acabar, remove a exceção. **Não** entrar no grupo
    `player_barriers`, para a malha continuar tratando a grade como obstáculo.
  - `open_forever()`: desliga as colisões e emite `layout_changed`; `chunk.gd` passa a refazer a malha com
    esse sinal.
  - Ligações: `controller.solved` → `open_for`; ao fechar sem o baú aberto, `controller.reset_puzzle()`;
    `chest.collected` → `controller.complete()` + `open_forever()`; se o controller já estiver concluído no
    `_ready` (deferido), `open_forever()`.
- Nó `Puzzle_Bau`: 3 totens em (72,104), (216,104), (232,232); `PuzzleController` com `TIME_WINDOW`,
  `window_time = 3.0`, `complete_on_solve = false`, sem portas; `checkpoint_point` em (120,200).
- Valores iniciais: `open_time = 4.0` s de jogo (≈16 s reais no menu do lobo). Ajustáveis no Inspector.
- **Pronto quando:**
  - 3 totens em até 3 s abrem a grade; fora do tempo apagam;
  - o jogador não atravessa a grade aberta, o lobo (no menu) atravessa;
  - com o lobo dentro, Trocar posição leva o jogador para junto do baú (mesmo com a grade já fechada);
  - abrir o baú libera a saída e salva; respawn volta com grade aberta, sem baú;
  - se a grade fechar com o lobo na borda, ele não fica preso.
- Riscos a testar jogando: Vínculo suficiente para andar e trocar; chamar o lobo com C de dentro da grade;
  se 3 s deixa o puzzle fácil demais com o revólver.

## Etapa 5: sala do boss e fechamento
- Sala do boss (x 544-832, y 1616-1872) vazia, com `Marker2D` `BossSpawn` em (664,1784) para o plano do boss.
  Não colocar `Room` sem `RoomSpawn`: ela se daria por limpa na hora.
- Percorrer o mapa inteiro do início à sala do boss e revisar posições.
- Atualizar `docs/plano-chunk2.md` com o que mudou e o que ficou pendente: boss, recompensas dos baús,
  como liberar Restringir/Proteger/Runa extra, arte dos totens e da grade.

---

## Verificação (todas as etapas)
- `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --import` sem erros de script.
- Script headless no scratchpad: instanciar `Main`, `Game.checkpoint_chunk = "res://scenes/world/Chunk2.tscn"`,
  `Game.companion_met = true`, `main.start_world()`; conferir os critérios da etapa e que não há `ERROR` no log.
  - Matar inimigos depois de `await physics_frame` (senão o slime não divide).
  - Rodar com limite de tempo: erro no script deixa o Godot aberto.
- Repetir um respawn (`Game.respawn()`) em cada etapa.
- Teste manual do usuário: `start_with_companion` e as opções de teste ficam em `scenes/World.tscn`.

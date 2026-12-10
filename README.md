# Beastbond
**Disciplina:** TECIV: Jogos Digitais <br>
**Alunos:** Lucas Cavallin Caczmareki e Gustavo dos Santos Leon <br>
**Professor:** Rafael P. Torchelsen

## Sobre o jogo
*Beastbond* é um action-RPG top-down / twin-stick shooter. O jogador controla ao mesmo tempo um aventureiro e um lobo companheiro, cada um com a própria vida: se qualquer um dos dois morre, a partida acaba. O mapa tem combates, puzzles e salas com obstáculos, e a dificuldade cresce até a luta contra o chefe.

A visão completa (gênero, high concept, personagens, mecânicas, puzzles e narrativa) está no [`docs/GDD.html`](docs/GDD.html).

## Status
**Versão final entregue.** O jogo está completo, do começo ao fim: cutscene de abertura, Chunk 1 (calabouço), encontro com o lobo, Chunk 2 (torre), chefe com 3 fases, cutscene final e créditos. O playtest foi feito em 09/12/2026.

Ainda existem alguns bugs e ajustes de balanceamento apontados no playtest, que podem ser corrigidos numa atualização futura.

## Como jogar
### Baixando a build
A versão jogável usada no playtest está na **[release mais recente](https://github.com/Lucas-CCaczmareki/TECIV-Jogos/releases/latest)**. Baixe o zip do seu sistema (Windows ou Linux), extraia e rode o executável. Não precisa instalar nada.

No Linux, se o arquivo não abrir, dê permissão de execução: `chmod +x Beastbond.x86_64`.

### Rodando pelo código-fonte
Precisa do **Godot 4.7** (versão padrão, sem .NET).

```sh
godot --path .                    # roda o jogo (menu principal)
godot --path . -e                 # abre o editor
```

No editor, abra o projeto e aperte **F5**. No menu principal, a opção **Selecionar fase** começa direto na Fase 1 (Calabouço), na Fase 2 (Torre) ou na Fase 3 (Chefe).

Os presets de exportação (Windows, Linux e Web) ficam em `export_presets.cfg`, que é local e não vai para o repositório.

## Controles
| Ação | Tecla |
|---|---|
| Mover | W A S D |
| Mirar / atirar | Mouse / botão esquerdo |
| Correr | Shift |
| Esquivar (rolamento) | Espaço |
| Recarregar | R |
| Trocar de arma | Tab |
| Interagir (baús, alavancas, armas no chão) | F |
| Usar item (toque) / roda de itens (segurar) | E |
| Inventário | I |
| Pausa | Esc |
| **Menu do lobo** (tempo lento, gasta Vínculo) | Q |
| Mover o lobo / atacar, com o menu aberto | W A S D / botão esquerdo |
| Habilidades do lobo, com o menu aberto | 1, 2, 3 |
| Cancelar a mira de uma habilidade | Botão direito |
| Chamar o lobo de volta | C |

A lista também aparece no jogo, em **Pausa → Controles**.

## Conteúdo
- **Armas do jogador:** Revólver, SMG, Escopeta e Sniper, com munição e recarga.
- **Lobo:** segue o jogador e luta sozinho (IA de combate com esquiva e escolha de alvo). Pelo menu de comandos o jogador assume o controle dele em câmera lenta, gastando Vínculo.
- **Habilidades do lobo:** Trocar posição, Atrair inimigos, Restringir e Proteger aliados. São equipadas no inventário (2 slots, 3 com a Runa extra).
- **Inimigos:** Slime, Soldados A (espada, martelo, lança), Tank com escudo, Soldados B (revólver, SMG), Sniper, Investida, Sacerdote, Bomber e o Chefe.
- **Itens:** poções de cura (jogador, lobo e Vínculo), elixires temporários, power-ups permanentes e itens ativos (até 4 equipados).
- **Mundo:** 2 chunks com salas que trancam até a onda acabar, puzzles (esgoto com plataformas, alavanca com o lobo, placas, totens), baús, checkpoints e respawn.
- **Interface e fluxo:** menu principal, HUDs do jogador e do lobo, inventário com arrastar e soltar, pausa, volume, game over, dicas de tutorial e cutscenes com diálogo.
- **Áudio:** música por estado (exploração, combate, chefe), som ambiente e efeitos.

## Estrutura do projeto
```
teciv-game/
├── docs/                 GDD, TDD, pitch, teaser, brainstorm e planos (boss, chunk 2)
├── assets/               Arte, áudio, fontes e imagens das cutscenes (créditos em assets/creditos.md)
├── resources/            Dados em .tres: itens, habilidades e IA do lobo, diálogos, spawns, tilesets, SFX
├── scenes/               Cenas do Godot (.tscn)
│   ├── Main.tscn         Cena raiz: menu, cutscenes e World
│   ├── World.tscn        Gameplay (Player, Companion, ChunkManager, HUD)
│   ├── characters/       Player, Companion e inimigos
│   ├── combat/           Armas e ataques (balas, laser, slash)
│   ├── world/            Chunk1, Chunk2, ChunkManager, ChunkExit
│   ├── puzzles/          Room, placas, totens, plataformas, espinhos
│   ├── interactables/    Baú, porta, alavanca, portão, pickups
│   ├── props/, lights/   Decoração e luzes
│   └── ui/               HUDs, menus e telas
├── scripts/              GDScript, espelha scenes/
│   ├── core/             Autoloads (Events, Game), Main, World, câmera
│   ├── characters/       Character, componentes, lobo (skills, IA) e inimigos
│   ├── combat/, items/, puzzles/, interactables/, world/
│   ├── ui/, cutscenes/, dialogue/, audio/
│   ├── effects/, shaders/
│   └── _dev/             Cenas antigas de teste (fora do jogo)
├── icon.svg
└── project.godot
```

A arquitetura (barramento `Events`, contrato das chunks, Hitbox/Hurtbox, máquina de estados dos inimigos etc.) está descrita no [`docs/TDD.html`](docs/TDD.html).

## Documentação
- **[`docs/GDD.html`](docs/GDD.html)**: o jogo em si (visão geral, personagens, controles, armas, inimigos, power-ups, níveis, puzzles, HUDs, narrativa).
- **[`docs/TDD.html`](docs/TDD.html)**: a organização técnica e o cronograma de marcos (L1 a L12 e G1 a G11).
- **[`docs/Pitch.pdf`](docs/Pitch.pdf)** e **[teaser](https://youtu.be/3XBP409CtD8)**: material de apresentação.
- **[`docs/plano-boss.md`](docs/plano-boss.md)** e **[`docs/plano-chunk2.md`](docs/plano-chunk2.md)**: planejamento do chefe e da Chunk 2.
- **[`docs/brainstorm.md`](docs/brainstorm.md)**: ideias soltas da concepção do jogo.
- **[`assets/creditos.md`](assets/creditos.md)**: origem de todos os assets de terceiros (sprites, tilesets, música e efeitos sonoros).

### Visualizando os arquivos `.html`
O GitHub não renderiza `.html` como página, só mostra o código-fonte. Para ver a página, baixe o arquivo (ou clone o repositório) e abra no navegador. As imagens vêm embutidas no próprio `.html`; as fontes vêm do Google Fonts, então sem internet a página usa a fonte padrão.

## Divisão de responsabilidades
| Área | Responsável |
|---|---|
| Personagens, mecânicas, lobo (comandos, habilidades e IA), IAs de inimigos, HUD/UI, menus | Lucas |
| Level design, progressão, itens e economia, chefe, puzzles, narrativa e cutscenes | Gustavo |
| Documentação, entregáveis da disciplina (GDD, TDD, pitch), arte e áudio | Ambos, cada um na sua área |

## Cronograma
Todos os marcos do cronograma do [TDD](docs/TDD.html) foram entregues.

| Fase | Marcos | Resultado | Situação |
|---|---|---|:---:|
| 1. Fundação | L1, L2, L4, G1, G2 | Combate base, armas de fogo, player, salas e troca de chunk | ✅ |
| 2. Conteúdo | L3, L5 a L9, G3 a G6 | Inimigos, lobo em combate e menu do lobo, itens, Chunk 1 e puzzles | ✅ |
| 3. Integração | L10 a L12, G7 a G10 | HUDs, inventário, menus, Chunk 2, chefe e cutscenes | ✅ |
| 4. Polimento | G11 e ajustes | Áudio, luzes, decoração, balanceamento e playtest | ✅ |

## Stack técnica
- **Engine:** Godot 4.7
- **Linguagem:** GDScript

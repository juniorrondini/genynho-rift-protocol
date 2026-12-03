# Arquitetura técnica

## Engine e linguagem

Godot **4.7.2-stable**, renderer **Compatibility** (OpenGL 3.3 / GLES3) por padrão — roda na
Intel UHD 630 de referência e em máquinas modestas; Forward+ opcional nas configurações.
GDScript tipado. Sem plugins de terceiros.

## Estrutura

```
scenes/        cenas (.tscn): main, hub, run, ui, entidades
scripts/core/  autoloads e serviços: EventBus, GameState, SaveService, Settings, Rng
scripts/player/  controlador do jogador, componentes
scripts/enemies/ IA (máquina de estados), spawner
scripts/combat/  dano, projéteis, hitbox/hurtbox, status
scripts/progression/ XP, level up, upgrades, talentos, economia
scripts/procedural/  geração de mapas, validação
scripts/ui/      telas e HUD
data/          definições orientadas a dados (Resources .tres / JSON)
assets/        arte e áudio gerados pelo pipeline (não editar à mão)
tools/         pipeline de arte (Blender/Python), screenshots, áudio
tests/         testes headless (unitários + seeds)
```

## Autoloads

| Nome | Responsabilidade |
|---|---|
| `EventBus` | Sinais globais (inimigo morto, xp coletado, level up, fim de run...) |
| `GameState` | Estado da sessão: personagem, run atual, perfil carregado |
| `SaveService` | Persistência versionada, escrita atômica, migração |
| `Settings` | Qualidade gráfica, áudio, controles, screen shake |
| `Sfx` | Pool fixo de 24 vozes 2D no barramento SFX; `play(id, posição)` com variação de pitch, intervalo mínimo por som e no máximo 4 cópias simultâneas |

## Cena raiz e telas

`scenes/main/main.tscn` (cena principal) contém `Screens` (container), `Overlay/Fade` e o
`SceneRouter`, que troca telas com fade (`go_to(&"reference")` ou caminho `res://`).
Debug: `godot --path . -- --screen=occlusion`.

## Combate (componentes)

| Componente | Papel |
|---|---|
| `HealthComponent` | vida, `take_damage`/`heal`/`revive`, sinais `damaged`, `died` (uma vez), `changed`; `invulnerable` |
| `HitboxComponent` (Area2D) | causa dano; `team`, `damage`, `knockback`, `repeat_interval` |
| `HurtboxComponent` (Area2D) | recebe dano de hitboxes da equipe oposta e aplica no Health ligado; dano contínuo por intervalo |
| `Projectile` (pool em `ProjectilePool`) | hitbox de acerto único (`repeat_interval` ≥ 10 s): só acerta ao **entrar** numa hurtbox |

Por que acerto único só na entrada: um projétil devolvido ao pool não emite `area_exited`; se a
hurtbox o mantivesse na lista de sobreposição, o próximo disparo (nova `hit_key()`) acertaria o
alvo antigo no instante do lançamento (`test_reused_projectile_does_not_ghost_hit_previous_target`).

Feedback (`CombatFeedback`, só apresentação, guiado pelo EventBus): números de dano (Manrope 800,
`UiFonts`), hit flash (shader), hit stop, screen shake e sons. Os sons são sintetizados por
`tools/audio/sfx.py` (numpy, seed fixa, sem amostras de terceiros) e validados pelo
`validate_assets.py` (WAV mono 16 bits 44,1 kHz, sem saturação).

Camadas de física: 1 world, 2 player, 3 enemies, 4 pickups, 5 player_hitbox, 6 enemy_hitbox,
7 player_hurtbox, 8 enemy_hurtbox (a equipe configura camada/máscara automaticamente).

## Definições (Resources em `scripts/defs/`, dados em `data/`)

`CharacterDef`, `WeaponDef`, `EnemyDef`, `UpgradeDef`, `TalentDef` — cada uma com `validate()`
(testado em `tests/test_services.gd`).

## Isometria e profundidade (Skills `isometric-grid-math`, `depth-sorting-occlusion`, `godot4-isometric-tilemap`)

- `TileMapLayer` com `TileSet` isométrico 128×64, *Diamond Down*.
- Conversões **somente** via `local_to_map()` / `map_to_local()`; testes de ida-e-volta em `tests/`.
- Nó `World` (`Node2D`, `y_sort_enabled = true`) contém camada de objetos, jogador, inimigos;
  cada sprite tem a âncora (pés) na origem do nó ⇒ Y-sort correto.
- Chão em camada separada, sempre atrás (z_index menor).

## Entidades

Composição por nós-componente: `HealthComponent`, `HurtboxComponent`, `HitboxComponent`,
`MovementComponent`, `StatusComponent`, `DropComponent`. Definições em Resources
(`EnemyDef`, `WeaponDef`, `UpgradeDef`, `TalentDef`, `CharacterDef`).

## Performance

- Pooling de projéteis, XP e números de dano.
- IA escalonada (inimigos distantes atualizam a cada N frames); flow field compartilhado para hordas.
- Colisão inimigo-inimigo por separação em grid espacial (sem física rígida para hordas).
- Atlas por conjunto de sprites; `VisibleOnScreenNotifier2D`/culling de decoração.
- Benchmarks em `docs/BENCHMARKS.md` (cenas de estresse com 50/100/200/400 inimigos).

## Save

`user://save/profile.json`: `{ "version": N, "profile": {...} }`. Escrita em `.tmp` → rename;
último bom em `.bak`. Migrações encadeadas `migrate_vN_to_vN+1`. Recompensa de run
aplicada uma vez por `run_id` (lista de ids processados).

## Testes

Runner próprio headless (`tests/run_tests.gd`), sem dependências: descobre `tests/test_*.gd`,
executa métodos `test_*`, imprime resumo e sai com código ≠ 0 em falha. Executado no CI
(GitHub Actions, Godot headless em Linux).

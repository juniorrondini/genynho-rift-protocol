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
Debug: `godot --path . -- --screen=occlusion`. A tela inicial é o HUB (`hub`).

### HUB Núcleo Genesys (#36/#39/#35)

- `scenes/world/hub_world.tscn` + `HubWorld`: chão (`floor_platform`, z −20, fora do Y-sort),
  estações (`HubStation`) e decoração no nó `World` com Y-sort; origem de cada sprite nos pés.
  Posições em unidades "planas" (`flat_to_screen`: x, y de chão → tela 2:1). Limite de caminhada:
  octógono do topo recuado 0,6 da borda (`CollisionPolygon2D` em segmentos).
- Interação por proximidade: `HubStation.ground_distance` mede no chão (y × 2); a estação mais
  próxima dentro do raio recebe o aviso (`HubHud.show_prompt`) e a ação `interact` (E, F, Enter, Y).
- Portal → `SceneRouter.go_to("run")`; `RunEndScreen.return_to_hub()` → `go_to("hub")`. O HUB
  limpa qualquer run (`GameState.clear_run`). `SceneRouter.find(tree)` acha o roteador da Main.
- `TalentScreen` (CanvasLayer, pausa o HUB): canvas com pan/zoom (limites `ZOOM_MIN..MAX`,
  `PAN_LIMIT`), estados por `state_of(profile, id)`, navegação por direção com
  `neighbor(from, dir, positions)` (cone de ~60°, menor distância ponderada), compra via
  `TalentTree.buy` + `SaveService.save_profile`, redistribuição em dois cliques (3 s).
- `HubInfoPanel`: Registro (estatísticas e histórico do perfil) e Arsenal (`WeaponDef` desbloqueados).
- Arte: `tools/art/hub_models.py` (Blender, mesma câmera/luz/escala do Genynho) →
  `build_assets.py --only hub` → atlas `assets/art/props/hub/hub_props.png/json`
  (`PropLibrary.new(HUB_JSON, HUB_PNG)`); ícones e fundo em `tools/art/talent_icons.py`.
- `LightField._active` conta instâncias vivas: só a última a sair devolve a camada de luz à tela.
- Debug/evidência: `--hub-walk=<estação>`, `--hub-open=<estação>`, `--hub-buy=id,...`,
  `--auto-hub=S` (tela de fim), `--profile=<nome>` (perfil à parte), `--profile-reset`,
  `--grant-fragments=N` (só no perfil à parte).

### Elites com afixos e baús (#27)

- `AffixDef` (`data/affixes/*.tres`): multiplicadores de vida/velocidade/recarga (aplicados na cópia
  por `WaveTable.make_elite(base, affixes)`), resistência, recuo, roubo de vida, regeneração,
  explosão (raio/dano/atraso) e salto do Rift (intervalo/distância).
- `WaveTable.elite_affix_pool` + `affix_count(t)` (1 afixo; 2 a partir de `elite_double_affix_time`)
  + `roll_affixes(n, rng)` (distintos). O `SpawnDirector` sorteia com um RNG próprio
  (`hash([seed, "affixes"])`): mesma seed, mesmos elites.
- `EliteAffixes` (filho do `Enemy`): resistências no `HurtboxComponent`, `knock_scale`, cura pelo
  sinal `contact.hit`, regeneração, `DelayedBlast` ao morrer (círculo marcado; dano medido no chão,
  y × 2), `try_blink()` em direção ao alvo só se o destino for caminhável; partículas por afixo,
  rastro do Veloz, luz e aura na cor do 1º afixo. `title_of(def)` = nome traduzido + adjetivos.
- `EliteHud` (CanvasLayer 9, acima do LightField): placa por elite (`EventBus.elite_spawned`) com
  nome, ícones dos afixos e barra de vida, posicionada pela transformação do canvas.
- `RunLoot`: em `EventBus.enemy_killed` de elite, `Chest.make(SEALED, hash([seed,"chest",n]))` onde
  ele caiu. `Chest` abre a 70 px de chão do Genynho; recompensas na tabela `REWARDS` (XP em
  fragmentos, cura, `LevelUpScreen.grant_bonus(título, sorte)`, `RunState.chest_fragments`).
  Sprites `chest_<raridade>_<closed|open>` em `tools/art/event_models.py` → `build_assets.py --only events`.
- Debug/evidência: `--elite-showcase` (três elites com afixos fixos e baús de cada raridade).

### Eventos e recompensas (#30)

- `EventDef` (`data/events/*.tres`): tipo (SHRINE, RIFT, TERMINAL, SEALED), sprites ativo/gasto,
  alcance, posicionamento (`placed`, `weight`, `min_count..max_count`) e parâmetros (custo, sorte,
  duração, meta, raridade). `EventTable` (`forest_events.tres`): fração de salas com evento, chance
  de baú, folgas, distância mínima do spawn.
- `EventPlanner` (lógica pura, seed `hash([seed, "events"])`): um item por zona; eventos só em
  `room`/`poi` a ≥ `min_spawn_distance` células do spawn; todos entre o mínimo e o máximo, o resto
  por peso; cópias do mesmo evento vão para as zonas mais afastadas; salas que sobram podem ter baú
  comum/raro; cada sala secreta tem o baú épico. Célula: a livre mais próxima do centro da zona com
  folga sem objetos (eventos 2, baús 1; na sala secreta, 0 se preciso).
- `RunEvents` (CanvasLayer 10): instancia o plano no nó World, escolhe o evento ao alcance mais
  próximo (`RunEvent.in_reach`, distância no chão), mostra o aviso e trata `interact`; recados e o
  placar da fenda. Também na visão geral (`--overview`).
- `CrystalShrine`: tira `cost` × vida máxima (nunca abaixo de 15%) e põe uma escolha extra na fila
  do `LevelUpScreen` com sorte `luck`. `AncientTerminal`: 3 bênçãos distintas (seed) numa
  `BlessingScreen` que pausa; modificadores com origem `blessing:<id>`, `RunState.blessings`.
  `UnstableRift`: vórtice + anel; levas em volta (só em chão caminhável), meta de abates no tempo,
  falha ao sair do anel por 3 s ou no fim do tempo; vitória larga baú (épico na 1ª metade do tempo).
- Arte: `event_models.py` (santuário, fenda, terminal; ativo e gasto) no atlas `event_props`.
- Debug/evidência: `--events-showcase` (os três eventos em volta do spawn) e `--events-auto`.

### Menu principal e seleção (#37)

- `scenes/ui/main_menu.tscn` + `MainMenu` (tela `menu`, a inicial): diorama do Núcleo (atlas do HUB,
  LightField, Genynho em idle) sobre o vazio do Rift; telas MAIN, SELECT e SETTINGS na mesma cena.
- Continuar só com progresso (`runs`, fragmentos ou talentos); Novo jogo com progresso pede um
  segundo clique em 3 s antes de recriar o perfil; Sair fecha o jogo. Esc no HUB volta ao menu.
- `CharacterDef` ganhou `hero`, `role`, `description`, `accent` e desbloqueio por estatística do
  perfil (`unlock_stat`/`unlock_value`); `is_playable` exige desbloqueio e animações.
  `CharacterRoster` lista, escolhe e grava `characters.selected`. Sentinela e Analista são
  personagens futuros: aparecem bloqueados, com progresso, e não são jogáveis sem animações.
- `SettingsPanel`: volumes, tremor de tela, tela cheia, vsync, números de dano (`Settings`, na hora).
- Navegação: foco em botões e cartões (vizinhos explícitos na seleção); `InputSetup.UI_JOY/UI_AXES`
  ligam A/B, D-pad e analógico a `ui_accept/ui_cancel/ui_*`.
- Arte: `genynho_hero.png` (corpo inteiro, `render_portrait.py`), `icon_lock.png` (`talent_icons.py`).
- Debug/evidência: `--menu-open=select|settings`, `--menu-focus=N`.

### HUD e minimapa (#38)

- `Hud` (`scripts/ui/hud.gd`, base 1920×1080 com stretch `canvas_items`/`expand`): corpo mínimo
  `Hud.MIN_FONT` = 18 (12 px em 720p). Escudo em `TextureProgressBar` visível só com escudo máximo
  > 0; XP em número; ataque e dash com `TextureProgressBar` radial (`FILL_COUNTER_CLOCKWISE`) e
  segundos, lidos de `Player.attack_cooldown_ratio()`, `dash_cooldown_ratio()` e
  `dash_cooldown_left()` (`Hud.cooldowns[&"attack"|&"dash"]`).
- Coluna direita: `Minimap`, objetivo (`Hud.objective_text()`, pela `BossArena.phase` e pelo
  relógio da run) e recursos (`GameState.fragments_earned()`, `run.chests`) sobre um painel 9-slice.
  O número de XP some enquanto a barra do chefe ocupa a faixa de cima.
- `Minimap` (`scripts/ui/minimap.gd`): o chão caminhável vira uma `ImageTexture` uma vez, em
  losangos na projeção do mundo (cima no minimapa = cima na tela). Névoa em blocos de 3×3 células,
  revelada num raio de 9 células a cada 0,3 s; marcadores redesenhados por quadro: arena (anel),
  baús, eventos (cor do `EventDef`, cinza quando gastos), elites e o Genynho.
  `RunWorld._setup_combat` chama `Hud.setup_minimap(map, cell_position, player, events, arena)` em
  toda run que não é a visão geral.

### Habilidades e passivas (#25)

- `AbilityDef` (`data/abilities/overload.tres`, ligada em `CharacterDef.ability`) e `AbilityRunner`
  (filho do `Player`, `player.ability`): ação `ability` (Q, botão direito, X). Recarga fixada no uso
  (`cooldown_full`, já com a Recarga do jogador); o buff entra como modificador temporário
  `cooldown_reduction` de origem `ability:overcharge`. `AbilityRunner.area_damage` (dano em área no
  chão, y × 2, por `HurtboxComponent.receive`) e `ring_fx` (anel 2:1 aditivo) são usados também
  pelas passivas.
- `PassiveDef` (`data/passives/*.tres`): `effect`, `values`/`values2` por nível, texto com `{v}`/`{v2}`.
  Entram no `UpgradePool.passives`; o `UpgradeDrafter` sorteia `Kind.PASSIVE` até o último nível.
- `PassiveRunner` (`player.passives`): nível em `player.stats.levels` (vai para o resumo da run);
  efeitos por `EventBus.enemy_killed`, pelo novo `EventBus.enemy_hit(enemy, info)` (emitido no
  `Enemy._on_hurt`) e pelo sinal `dashed`. Dano das passivas com fontes próprias; o inimigo guarda
  quem o matou em `meta killer`, então estilhaço não estilhaça e queimadura não renova queimadura.
  `totals` acumula o dano/cura de cada passiva.
- Debug/evidência: `--passives=id:nível,...` e `--auto-ability` (usa a Sobrecarga com ≥ 3 inimigos
  no raio).

### Evoluções (#26)

- `EvolutionDef` (`data/evolutions/*.tres`): `weapon` no nível máximo + `passive` (nível ≥
  `passive_level`) ⇒ `result` (arma sem níveis; `validate` exige DPS ≥ o da arma no máximo).
  `UpgradePool.evolutions`; `UpgradeDrafter.ready_evolutions` e `Kind.EVOLUTION`, sempre a
  primeira carta quando há receita pronta (a arma que vai evoluir não aparece também para subir).
- `WeaponInventory.evolve(from_id, result)` troca a arma no mesmo slot e recria o executor;
  `EventBus.weapon_evolved` ⇒ faixa no HUD. Nomes de executor em PascalCase (`IonStormExecutor`).
- Mecânicas novas em `WeaponDef` (grupo "Evolução"): `storm_radius`/`storm_damage_scale`
  (ChainExecutor descarrega em área em cada alvo), `ignite_dps`/`ignite_time` (OrbitExecutor
  incendeia pelo `PassiveRunner.ignite`, sprite `solar_orb.png`), padrão `VORTEX` com
  `VortexExecutor` (`vortex_radius`, `vortex_pull` pelo `Enemy.pull`, `vortex_duration`,
  `vortex_tick`/`vortex_tick_damage`, implosão com `damage`). A Rede Neural usa ricochete, divisão e
  teleguiado do `ProjectilePool`.
- Debug/evidência: `--evolutions=ion_storm,solar_crown,...` cumpre a receita e evolui.

### Configurações (#40)

- `Settings` ganhou `video/quality` (0–2; padrão 1 = luz como antes), `video/resolution` (modo
  janela; `--resolution` na linha de comando tem precedência) e `controls/<ação>` (physical
  keycode da tecla principal). `Settings.quality()` devolve o perfil: escala do buffer do
  `LightField` (grupo `light_fields`, troca na hora por `set_resolution_scale`), fração das
  partículas de ambiente (grupo `quality_particles`, meta `base_amount`) e MSAA 2D do viewport.
- Remapeamento: `Settings.bind_key(ação, tecla)` troca com a ação que já usava a tecla;
  `InputSetup.rebind` troca só a tecla principal (setas e outras secundárias ficam) e tira a tecla
  das secundárias de outras ações; `reset_controls()` volta o padrão. `InputSetup.action_label`
  dá o rótulo (ESPAÇO, ESC…) para HUD e avisos.
- `SettingsPanel` em abas (Áudio, Vídeo, Jogo, Controles); LB/RB trocam de aba; captura de tecla
  em `_input` (Esc cancela). Aberto pelo menu e pela pausa (`PauseMenu.open_settings`).
- Debug/evidência: `--menu-open=settings --settings-tab=N [--settings-listen=ação]`.

### Iluminação e VFX (#43)

- `BiomeDef` (`data/biomes/<id>.tres`): `ambient` (cor multiplicada pelo `LightField`, o papel
  do CanvasModulate por bioma), `glow_threshold`, `glow_tint`, `music`, `ambience`.
  `Atmosphere.setup(..., biome)` aplica a luz; `Music.enter_biome` lê as faixas.
- Brilho em `light_field.gdshader`: o excesso de luz acima do limiar é borrado em anéis de 8
  amostras sobre o próprio buffer de luz (pequeno) e somado — halo colorido em volta das fontes.
  Não usa mipmaps da tela (o renderizador Compatibility não os garante). `LightField.apply_quality`
  ajusta força, anéis e o raio (constante na tela em qualquer resolução de luz).
- Qualidade (`Settings.QUALITY`): baixa = luz 25 %, sem brilho, sem faíscas, partículas ×0,4;
  média = luz 50 %, brilho 0,3 em 1 anel, 8 faíscas; alta = luz 75 %, brilho 0,45 em 2 anéis,
  16 faíscas, partículas ×1,4, MSAA 2x. Partículas continuam em CPU (`CPUParticles2D`: mesmas em
  qualquer GPU, quantidades pequenas); a qualidade escala a quantidade.
- Dissolução: `hit_flash.gdshader` ganhou `dissolve`/`dissolve_noise`/`edge_color`; o ruído usa
  a posição local do vértice (não depende do atlas). `Enemy` dissolve em 0,45 s depois da animação
  de morte; ruído FastNoiseLite sem emenda gerado uma vez (`Enemy.dissolve_noise()`).
- Faíscas: `CombatFeedback.burst` com pool fixo de 12 emissores, na camada de luz (brilham).
- Captura com `--quality=N` (não grava nas configurações). Com driver de áudio Dummy (headless,
  `--write-movie`) o Godot acusa "2 resources still in use" na saída (playbacks de música não
  processados); com áudio real não acontece.

### Áudio (#42)

- Barramentos (`data/audio/default_bus_layout.tres`): Master ← Music, SFX ← UI, Ambience.
  Volumes em `Settings` (`audio/master|music|sfx|ambience`, mapa `Settings.BUSES`); o UI segue o
  volume de Efeitos pelo envio.
- `Sfx`: 24 vozes 2D (posição no mundo) + 6 sem posição (`play_flat`/`ui`); limite de repetição
  e de cópias por som. Todo `BaseButton` que entra na árvore toca `ui_confirm`; troca de foco toca
  `ui_move` (quieto por 0,15 s depois de um confirmar); `ui_cancel` com foco toca `ui_back`.
- Sons de eventos em `CombatFeedback` (EventBus): `player_died`, `run_ended(true)` (vitória),
  `boss_spawned`/`boss_phase_changed` (rugido), `rift_opened`, `weapon_evolved`. Golpes do
  Guardião tocam no próprio `GuardianBoss`.
- `Music` (autoload): dois `AudioStreamPlayer` em transição cruzada (faixa a −4 dB) + um de
  ambiente. `enter_hub()` (menu/HUB), `enter_biome(id)` (tabela `BIOMES`), `run_started` →
  bioma, `boss_spawned` → `boss`, `run_ended` → silêncio (a vinheta é SFX).
- Síntese: `tools/audio/sfx.py` (44,1 kHz; sons novos sempre no fim da lista: seed = índice) e
  `tools/audio/music.py` (22,05 kHz, mono; laço com cauda dobrada para o início e bloco `smpl`,
  que o importador do Godot lê como laço). O validador aceita 22,05 kHz só em `assets/audio/music/`.

### Controle físico (#41)

- `InputSetup` (autoload, `PROCESS_MODE_ALWAYS`) acompanha o último dispositivo em `_input`:
  botão do controle ou eixo além de 0,5 ⇒ `using_joypad`; tecla, clique ou mouse movido ⇒ teclado.
  `set_device` esconde/mostra o cursor e emite `device_changed` (HUD atualiza os rótulos).
- Analógico direito lido dos próprios eventos (`_right_stick`, vale para controle real e eventos
  injetados nos testes): `aim_stick()` (normalizado, zona morta 0,35) e `right_stick()`.
  `Player.aim_direction`: analógico > auto-mira > mouse > direção do corpo; analógico inclinado
  conta como pedido de tiro (twin-stick).
- `InputSetup.prompt_label(ação)`: botão do controle (`JOY_NAMES`, RT para o ataque) ou a tecla —
  usado no HUD, nos avisos de evento da run e do HUB.
- Telas: todas abrem com foco (menu, seleção, configurações, HUB/Registro/Arsenal, talentos,
  pausa, bênção, level up, fim de run); A confirma, B volta, D-pad/analógico movem. Nos talentos o
  D-pad navega e LB/RB dão zoom (o D-pad para cima/baixo é zoom só na run).
- `tests/test_gamepad.gd` faz o ciclo menu → HUB → portal → run → pausa → level up → fim → HUB só
  com eventos de controle (`Input.parse_input_event`).
- Debug/evidência: `--joypad` começa no modo controle.

## Combate (componentes)

| Componente | Papel |
|---|---|
| `HealthComponent` | vida, `take_damage`/`heal`/`revive`, sinais `damaged`, `died` (uma vez), `changed`; `invulnerable` |
| `HitboxComponent` (Area2D) | causa dano; `team`, `damage`, `knockback`, `repeat_interval` |
| `HurtboxComponent` (Area2D) | recebe dano de hitboxes da equipe oposta e aplica no Health ligado; dano contínuo por intervalo |

Hitboxes de acerto único (`repeat_interval` ≥ 10 s) só acertam ao **entrar** numa hurtbox.

### Projéteis (`ProjectilePool`, Issue #17)

Sem nó nem `Area2D` por projétil. Estado em arrays compactos (ativos em `0..active_count-1`,
remoção troca com o último); movimento em espaço de tela; colisão por grade espacial (128 px) contra
`HurtboxComponent.of_team(equipe-alvo)`, aplicada por `HurtboxComponent.receive()`; desenho por um
`MultiMeshInstance2D` por visual (`ProjectileVisuals.ALL`: `pulse`, `spore`) com quadro da animação
escolhido no shader e caixa envolvente recalculada a cada frame (a do servidor incluía os slots
inativos e descartava o desenho). Comportamentos por `WeaponDef`: `pierce`, `bounces`
(ricochete para o alvo mais próximo não atingido), `split_count` (fragmentos em leque que herdam
os alvos já atingidos), `homing_turn_deg` (giro cresce perto do alvo para não orbitar). Cada
projétil acerta cada alvo uma vez. Inimigos disparam com `EnemyDef.ranged_weapon` (equipe ENEMY).
Números: `docs/PERFORMANCE.md`.

Feedback (`CombatFeedback`, só apresentação, guiado pelo EventBus): números de dano (Manrope 800,
`UiFonts`), hit flash (shader), hit stop, screen shake e sons. Os sons são sintetizados por
`tools/audio/sfx.py` (numpy, seed fixa, sem amostras de terceiros) e validados pelo
`validate_assets.py` (WAV mono 16 bits 44,1 kHz, sem saturação).

Camadas de física: 1 world, 2 player, 3 enemies, 4 pickups, 5 player_hitbox, 6 enemy_hitbox,
7 player_hurtbox, 8 enemy_hurtbox (a equipe configura camada/máscara automaticamente).

### IA dos inimigos (Issue #18, Skill `isometric-pathfinding`)

- `Enemy` é uma máquina de estados: IDLE → CHASE → WINDUP (telegraph) → ATTACK → RECOVER, com
  STUNNED ao ser atingido e DEAD. Arquétipos por `EnemyDef.archetype`: perseguidor (bote curto),
  tanque (investida em linha, `super_armor`, `frontal_resist` via `HurtboxComponent.damage_scale`) e
  à distância (mantém `keep_min..keep_max`, circula, dispara `ranged_weapon`).
- `NavGrid` (`scripts/ai/`): células livres do TileMapLayer jogável; obstáculos por
  `bake_obstacles` (consulta de forma contra os corpos estáticos dos props, após um tick de física).
  Mundo ↔ célula por transformação afim derivada do TileMapLayer.
- `FlowField`: Dijkstra 10/14 em fila de baldes a partir da célula do jogador; diagonais nunca
  cortam quinas; ponto de mira por célula (string-pulling) em cache. Recalcula só quando o jogador
  troca de célula (no máx. a cada 0,1 s). Custo independe do número de inimigos.
- `NavGrid.astar()` (AStarGrid2D, mesma regra de quinas): caminhos individuais para elites
  (`EnemyDef.individual_path`).
- `Horde`: sem física de corpo para a horda (movimento cinemático restrito às células livres),
  separação num passe sobre arrays compactos (hash espacial, máx. 8 vizinhos, escalonada) e
  decisão escalonada (perto: a cada 2 ticks; longe: a cada 4).
- `Telegraph`: sprite no chão (z −10) com shader `#FF3B6B` cujo preenchimento cresce até o
  impacto; também desenhado no buffer do LightField (emite luz própria).

### XP e coleta (Issue #21)

- `XpGemField` (`scripts/pickups/`): fragmentos em arrays compactos (POPPING → IDLE → ATTRACTED),
  desenhados por um MultiMesh com shader de grade (coluna = quadro, linha = tamanho/dourado).
  Abate (`EventBus.enemy_killed`) solta um fragmento com o XP do inimigo.
- Atração: dentro de `Player.pickup_radius` (distância no chão, `y × 2`) o fragmento recua e
  persegue com aceleração limitada (`move_toward` da velocidade: sem órbita); coleta a 30 px.
- Fusão a cada 0,5 s quando há ≥ 40 no chão (células de 40 px somam o valor); acima de 600, o novo
  valor vai para o vizinho parado mais próximo. O total de XP nunca se perde (testado).
- `XpCurve` (`data/progression/xp_curve.tres`): `round(base + growth·(nível−1)^expoente)`.
  `GameState.add_xp` sobe vários níveis de uma vez e emite `level_up` por nível e `xp_changed`.

### Mapa procedural (Issue #14)

- `MapGenerator` (`scripts/procedural/`, lógica pura): seed + `MapGenParams`
  (`data/maps/forest_gen.tres`) -> `MapData`. Grade 88×88; salas numa área de 48×48 no centro,
  o resto é floresta que emoldura a câmera.
  1. BSP em folhas de 11 a 22 células.
  2. Grafo: adjacências das folhas, árvore geradora mínima (Kruskal) + laços (≥ 2 caminhos
     alternativos). Spawn = folha mais central; chefe = mais distante em saltos (preferindo folhas
     grandes); segredo = folha que vira beco com um corredor estreito; POIs nos templates que couberem.
  3. Templates curados em `data/maps/templates/*.json` (linhas de caracteres + legenda de terreno e
     objetos), validados ao carregar.
  4. Corredores por passeio aleatório com viés para o alvo (2 células; segredo: 1), completados em L
     se passarem do limite de passos.
  5. Autômato celular (2 iterações) arredonda as bordas; templates e corredores ficam fixos.
  6. Só o chão ligado ao spawn (vizinhança 4) continua; terreno e decoração por ruído (floresta
     densa nas bordas, objetos pequenos longe dos corredores e do spawn).
- `MapData`: JSON versionado (`layers.ground`, `layers.objects`, `meta.walkable`, `zones`, `edges`,
  `spawn`, `boss`), `from_json` valida e recusa dados inconsistentes; `fingerprint()` para testes.
- `RunWorld` (`scenes/world/run_world.tscn`, tela `run`): aplica o mapa (chão + faixa extra de 12
  células, colisão das paredes de borda em faixas por linha, objetos sem colisão no fundo da
  floresta), NavGrid da camada walkable + obstáculos, Horde, SpawnDirector, XP, CameraRig limitada
  ao chão, `PauseMenu` com a seed. `tools/sim/map_dump.gd` imprime um mapa em ASCII.
- Surgimento de inimigos (`SpawnDirector.pick_point`) usa o custo de caminho do campo de fluxo
  (≤ 18 células), não só a distância em linha reta.

- `MapValidator` (#15): flood fill (vizinhança 4) + regras de jogabilidade; `test_map_validation.gd`
  roda 500 seeds (~45 s) e lista as que falham. Lote avulso: `tools/sim/map_batch.gd -- --count=N`.

### Spawn e dificuldade (Issue #20)

- `WaveTable` (`data/spawning/forest_waves.tres`): curva de ameaça por minuto
  `budget_base + budget_growth · m^budget_exponent`, crédito inicial, teto do crédito guardado
  (`bank_minutes`, nunca abaixo do grupo mais caro elegível), `max_alive`, grupos e elites.
- `SpawnGroup`: membros (`EnemyDef`) × contagens, janela de tempo, peso, espalhamento. Custo =
  soma de `EnemyDef.threat` (slime 1, drone 3, besouro 5).
- `SpawnDirector` (`scripts/spawning/`): acumula a integral da curva; a cada 0,5 s sorteia por peso
  um grupo elegível e o mantém pendente até o crédito cobrir (grupos caros também aparecem); no
  máx. 3 grupos por decisão. Elites por tempo, fora do orçamento (`WaveTable.make_elite`).
  Materialização separada (`spawner`, `alive_counter`): os testes simulam 10 min em milissegundos.
- Ponto de surgimento: célula livre da `NavGrid` fora do retângulo visível (+90 px) e a até
  1500 px de chão do jogador; membros espalhados em células livres ao redor.
- `Player.hurt_iframes` (0,5 s): vários contatos no mesmo instante viram um golpe só.

Simulação de 10 min (`tools/sim/wave_sim.gd -- --minutes=10 --seed=7`, gráfico em
`docs/screenshots/waves_v0.3.png`; o gasto oscila em torno da curva porque o diretor junta crédito
para grupos caros):

| Minuto | Ameaça/min (curva) | Gasto | Slimes | Drones | Besouros | Elites |
|---|---|---|---|---|---|---|
| 1 | 18 | 20 | 20 | 0 | 0 | 0 |
| 2 | 29 | 33 | 15 | 6 | 0 | 0 |
| 3 | 44 | 44 | 27 | 4 | 1 | 0 |
| 4 | 60 | 52 | 29 | 6 | 1 | 0 |
| 5 | 78 | 85 | 63 | 4 | 2 | 1 |
| 6 | 96 | 72 | 49 | 6 | 1 | 1 |
| 7 | 117 | 140 | 60 | 15 | 7 | 1 |
| 8 | 138 | 129 | 54 | 15 | 6 | 1 |
| 9 | 159 | 141 | 51 | 20 | 6 | 0 |
| 10 | 182 | 203 | 88 | 20 | 11 | 1 |

### Armas (Issue #24)

- `WeaponDef` (`data/weapons/*.tres`) tem `pattern` (PROJECTILE, ORBIT, CHAIN) e `levels:
  Array[WeaponLevel]` (níveis 2..5: somas de dano/contagem/perfuração/alcance, multiplicadores de
  cooldown/área). `at_level(n)` devolve uma cópia com os níveis acumulados; a base nunca muda.
- `WeaponInventory` (filho do Player, `MAX_SLOTS` = 4): `add` (nova no nível 1 ou sobe o nível;
  0 = recusada), `can_take` (para as cartas do #22), `primary()` (projétil disparado pelo Player).
  Emite `EventBus.weapons_changed` para o HUD.
- Executores por padrão, filhos do Player: `OrbitExecutor` (orbes em elipse 2:1 com
  `HitboxComponent.repeat_interval`), `ChainExecutor` (`top_level`; alvo mais próximo por distância
  no chão, saltos até `count` dentro de `chain_range`, dano por `HurtboxComponent.receive`).
- `--weapons=pulse:3,orbit:2,chain:1` monta o inventário para vitrine e depuração.

### Level up e melhorias (Issue #22)

- `UpgradeDef` (`data/upgrades/*.tres`): `modifiers` (estatística → valor comum), `weight`,
  `max_level`, `min_rarity`/`max_rarity`, `min_player_level`, `requires_weapon`. Raridades:
  `RARITY_MULT` multiplica o valor, `RARITY_WEIGHT` (60/25/10/4/1) é o peso base.
- `UpgradePool` (`data/progression/upgrade_pool.tres`): melhorias, armas e pesos de arma nova,
  subir arma e bônus de evolução.
- `UpgradeDrafter`: `eligible` → `draft` (ponderado sem reposição, raridade por carta, `luck`) →
  `apply` → `describe` (textos antes → depois). Nada elegível ⇒ carta de cura.
- `PlayerStats` (no Player): soma dos modificadores com tetos (`CAPS`); `Player.apply_stats` aplica
  velocidade, vida (a mais também cura), coleta e regeneração, e passa dano/recarga/crítico ao
  `WeaponInventory.set_modifiers`.
- `LevelUpScreen` (`LevelUpScreen.attach` na run e na arena): pausa em `EventBus.level_up`, sorteio
  com seed da run + nível, 1/2/3 ou clique, rerolar, `EventBus.upgrade_chosen`. Flags:
  `--no-levelup`, `--show-levelup`, `--levelup-luck=N`.

### Ciclo da run (Issues #31/#39)

- `GameState.start_run(seed)` cria um `RunState` novo: nada passa de uma run para outra. O
  `run_id` é único (tempo + seed + aleatório). `run_clock` liga o relógio nas cenas de run;
  `_process` é pausável.
- Fim da run: `EventBus.player_died` chama `end_run(false)`; derrotar o chefe chama `end_run(true)`
  (o relógio não encerra a run; o Rift abre em `BOSS_TIME`, 11:00 desde o #45). `end_run` copia as
  armas e melhorias do jogador, calcula os fragmentos e os credita uma vez por `run_id`
  (`SaveService.credit_run`).
- Fragmentos: 1 a cada 10 abates, 5 por elite, 2 por minuto; vitória 100%, derrota 60% (`DEFEAT_KEEP`).
- `RunEndScreen` (`attach` na run e na arena): mostra `RunState.summary()`, pausa e oferece
  "Nova run" (`RunWorld.next_seed = -1`) e "Repetir seed"; `GameState.clear_run()` ao sair.

### Biomas (Issues #43/#49)

- `BiomeDef` (`data/biomes/*.tres`) define:
  - luz, brilho, música e ambiente (#43);
  - o mundo da run: `tileset` (mesmo layout de fontes: 0 base, 1 musgo, 2 corrupção, 3 pedra),
    `props_json`/`props_png` (atlas com as mesmas chaves do gerador), `prop_lights`,
    `wave_table`, `gen_params` e `boss`;
  - a progressão: `unlocks`, o bioma liberado ao vencer este;
  - a mecânica: `anomaly_damage`/`anomaly_xp_mult`.
- `RunWorld`: o bioma vem de `--biome=id`, senão de `RunWorld.next_biome` (escolha do portal),
  senão é a floresta. `_apply_biome` troca o TileSet das quatro camadas, as ondas e o mapa; o que a
  cena exportou explicitamente continua valendo. `GameState.start_run(seed, biome)` grava
  `RunState.biome`, e o autoload `Music` toca a faixa desse bioma.
- Progressão: em `end_run(true)` com o chefe derrotado, `BiomeDef.register_clear(profile, biome)`
  marca `biomes.cleared` e acrescenta `unlocks` a `biomes.unlocked`. `BiomeDef.unlocked(profile)`
  lista o que o portal oferece; com mais de um bioma, o HUB abre `HubInfoPanel.open_portal`.
- Variantes: `EnemyDef`/`BossDef.hue_shift_deg` e `saturation` vão para o shader `hit_flash`
  (rotação de matiz em YIQ antes do flash). `BossDef.summon` define o inimigo invocado.
  `tools/data/biome_variants.py` gera as variantes e as ondas das ruínas a partir da floresta;
  rode de novo depois de rebalancear a floresta.
- `AnomalyField`: com o jogador numa célula CORRUPT, aplica `RunState.zone_xp_mult` (multiplica o
  XP em `add_xp`), dá dano a cada 0,5 s (o escudo absorve) e deixa um tom magenta no Genynho.
- Flags: `--biome=ruins`; no HUB, `--hub-clear=forest` (só em perfil de teste) e
  `--portal-biome=ruins` com `--hub-walk=portal`.

### Balanceamento e telemetria (Issue #45)

- `tools/sim/run_sim.gd` (`-s`, `--fixed-fps 60`, headless) monta um perfil isolado
  (`--profile=sim_<perfil>_<seed>`), investe o orçamento de talentos do perfil (mais barato
  primeiro, `TalentTree.cost_of(rank + 1)`), abre a run real com `RunWorld.next_seed` e acopla
  `tools/sim/run_bot.gd`. O bot usa só entradas de jogador (`Input.action_press`, dash,
  disparo e Sobrecarga automáticos), escolhe cartas por heurística (evolução > arma nova até 3 >
  nível de arma > passiva > atributo), foge da horda por repulsão no chão, coleta XP, passeia por
  caminhos A* e, com o Rift aberto, vai à arena (célula andável mais próxima do centro). Na luta,
  o `boss_bot.gd` (#29). Imprime `RUN_SIM {json}` e sai; limite de segurança de 25 min de jogo.
- `tools/sim/balance.py --seeds 1-10 --jobs N`: um processo por run em paralelo, grava
  `data/balance/runs.csv` e `summary.json` (medianas, taxa de vitória, curva de nível) e escreve
  `docs/BALANCE_REPORT.md` (`--report-only --notes <md>` regenera com o texto dos ajustes).
  `tests/test_balance.gd` confere o último `summary.json` contra as metas.
- `Telemetry` (`scripts/core/telemetry.gd`): opcional (`game/telemetry`, desligada), grava
  `RunState.summary()` + `level_times` + versão numa linha de `user://telemetry/runs.jsonl` em
  `end_run`. Local: nada é enviado.

### Chefes (Issues #28/#29)

- Dados: `BossDef` (vida, contato, velocidade, sprites, fases, recompensa) → `BossPhase` (limiar de
  vida, padrões, multiplicadores de velocidade/dano sofrido/recuperação) → `BossPattern` (`kind`,
  peso, `windup` ≥ 0,3 s, `active`, `recover`, `cooldown`, dano, raio/comprimento/largura/ângulo,
  alcance mínimo/máximo, `chain_to` para combos). `data/bosses/guardian.tres`, gerado por
  `tools/data/make_guardian.py` (números de balanceamento num lugar só).
- `BossController` (CharacterBody2D, grupos `enemies` e `boss`): INTRO → IDLE → WINDUP → ACTIVE →
  RECOVER, TRANSITION (invulnerável) ao cruzar um limiar, DEAD. Escolha: combo enfileirado, senão
  filtro por recarga, alcance e sem repetir o último, sorteio por peso. Ganchos `_on_windup`,
  `_on_active`, `_on_active_tick`, `_on_end`, `_on_cancel`, `_on_phase` implementados por
  `GuardianBoss`. Sinais: `EventBus.boss_spawned`, `boss_health_changed`, `boss_phase_changed`,
  `boss_defeated`.
- `BossArena`: DORMANT → OPEN (`rift_opened`, portal) → FIGHT (barreira de 48 segmentos, horda
  removida, diretor parado) → DONE (`GameState.register_boss_defeat`, vitória após 2,2 s). Fase
  final: área segura encolhe a 0,6 R em 22 s, 7 de dano a cada 0,5 s fora dela.
- Recompensa: `RunState.boss_bonus` (sorteio entre `reward_fragments_min/max`) somado aos
  fragmentos; `reward_unlock` gravado em `profile["unlocks"]` uma vez por run.
- Flags: `--boss` (teleporta e trava a arena), `--boss-time=S`.
- Playtest: `godot --headless --fixed-fps 60 -s res://tools/sim/boss_sim.gd -- --build=media --seed=N`
  imprime `BOSS_SIM {json}` com resultado, tempo, vida e dano por origem. Na run real:
  `--screen=run --boss --boss-bot` acopla o mesmo bot (captura de evidência).
- Sprites: atlas do Guardião 8192² (664 quadros) importado como VRAM comprimido (S3TC, 64 MB em
  vez de 256 MB sem compressão; `guardian_atlas.png.import`, `compress/mode=2`), o resto segue
  sem perda. Luz de preenchimento própria no corpo para a armadura ler no ambiente noturno.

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

Medições e método: `docs/PERFORMANCE.md` (benchmark `--screen=bench`).

- Iluminação 2D por `LightField` (buffer único de luz em meia resolução + uma passada de
  multiplicação), não `PointLight2D`: no renderizador de compatibilidade cada `PointLight2D`
  redesenha o que ilumina. Fontes de luz são `GlowLight`.
- Projéteis orientados a dados com grade espacial e MultiMesh (1000 ativos: 1% low ≥ 84 FPS).
- Pooling de XP e números de dano.
- Horda (#18): flow field compartilhado, separação em lote sobre arrays, decisão escalonada, sem
  física de corpo (200 inimigos: ~105 FPS médio, 1% low 56–58).
- Atlas por conjunto de sprites; `VisibleOnScreenNotifier2D`/culling de decoração.

## Cinemática de abertura e menu animado (Issue #87)

### Fluxo
- **`GameMain.start_screen`:** com janela, o jogo abre em `intro` (`IntroCinematic`).
  - Sem janela (testes, CI) ou com `--no-intro`, abre direto no menu.
  - `--screen=` continua valendo.
- **`IntroCinematic`:**
  - toca `assets/cinematics/intro.ogv` (`VideoStreamPlayer` num `AspectRatioContainer` 16:9);
  - toca a trilha `assets/audio/music/intro.wav` no barramento Music, com o volume das
    configurações;
  - aos 20,4 s, anima o título por cima: escala, brilho, filete e subtítulo;
  - aos 25 s, escurece e chama `SceneRouter.go_to("menu")`;
  - qualquer tecla, clique ou botão de controle pula, depois de 0,35 s, para o toque que abriu o
    jogo não contar.
- **Menu:** `MainMenu` põe `assets/cinematics/menu_sky.ogv` em laço (`VideoStreamPlayer.loop`)
  sobre o fundo estático, que fica como reserva.

### Produção
Etapa `cinematics` do `tools/build_assets.py`.
- **`tools/art/intro_cinematic.py` (Blender):**
  - monta o HUB com os construtores de `hub_models.py`, o Genynho com `genynho_model.py` e
    `render_genynho.Rig`, a floresta com `props_models.py` e o Guardião com
    `guardian_model.py`;
  - o céu é um shader (ruído fractal + Voronoi);
  - o Rift é um disco com shader de espiral, borda irregular e miolo escuro, sempre de frente
    para a câmera;
  - a animação é calculada quadro a quadro (`apply`), sem keyframes;
  - gera 528 quadros em 1280×720 a 24 fps, com EEVEE em 8 amostras (~6 s por quadro na UHD 630).
- **`tools/art/intro_post.py`:**
  - bloom só do que é claro e saturado (Rift, cristais, veias, jato; o branco do Genynho não
    estoura);
  - vinheta e grão;
  - lampejo magenta, clarão branco na troca de cenário, fades;
  - codifica com `ffmpeg` (libtheora), sem áudio.
- **`--menu`:** funde os 2 s finais com os iniciais de 12 s de céu
  (`tools/art/menu_sky.py`), o que dá um laço de 10 s.
- **`tools/audio/intro_music.py`:** a mesma síntese de `music.py`, sem laço, com os eventos nos
  tempos dos cortes.

## Builds e release (Issue #47)

- **`export_presets.cfg`:** presets "Windows Desktop" e "Linux" (x86_64).
  - O `.pck` vai embutido no executável (`embed_pck`), então o build é um arquivo só.
  - Ficam de fora `tests/`, `tools/`, `docs/`, `.claude/` e `.github/`.
  - Os JSON de dados entram pelo `include_filter` (atlas de objetos, mapas).
  - `modify_resources=false`: editar o ícone e a versão do `.exe` exigiria o rcedit no runner
    Linux.
- **`.github/workflows/release.yml`:**
  - **Gatilhos:** tag `v*`, PR que mexe em presets, `project.godot` ou no próprio workflow, e
    disparo manual.
  - **Job `build`** (Ubuntu): instala o Godot 4.7.2 e os export templates oficiais, roda os
    testes e exporta.
  - **Smoke test no Linux:** o executável sozinho numa pasta vazia, `--headless --quit-after 300`.
    Falha se o log tiver `SCRIPT ERROR` ou recurso que não carrega.
  - **Empacotamento:** zips com README, CHANGELOG e licenças, mais o `SHA256SUMS.txt`.
  - **Job `smoke-windows`:** roda o `.exe` num runner Windows limpo, sem Godot e sem o projeto.
  - **Job `publish`** (só em tag): `gh release create` com as notas de
    `docs/releases/<tag>.md`.
- **Versão:** `application/config/version` no `project.godot` (vai para a telemetria). A tag da
  release deve ser a mesma.

## Save

`user://save/profile.json`: `{ "version": 2, "profile": {...} }` (Issue #33). Escrita em `.tmp` →
rename; o anterior vira `.bak`. Migrações encadeadas `_migrate_v0`, `_migrate_v1` (v1 → v2:
`unlocked_characters` vira `characters {unlocked, selected}` e o saldo abre o ledger).

- Seções do perfil: `characters`, `talents`, `fragments` (saldo), `weapons`, `biomes`,
  `achievements`, `unlocks`, `history` (últimas 20 runs), `stats` (runs, vitórias, abates, elites,
  chefes, melhor tempo, tempo jogado), `processed_runs`, `ledger`. Configurações ficam no
  `Settings` (`user://settings.cfg`), separadas do progresso.
- Leitura: principal → `.bak` → perfil novo. Um arquivo vale se o JSON abre, a versão não é mais
  nova que a do jogo e, depois de migrado, passa em `SaveService.validate` (`SCHEMA`: tipo de cada
  seção, saldo ≥ 0, personagem selecionado desbloqueado, estatísticas ≥ 0). Principal inválido com
  backup bom: o ruim vira `.corrupt` (diagnóstico), o principal é regravado do backup e
  `SaveService.recovered` é emitido.
- `record_run(run_id, summary)` atualiza estatísticas e histórico, uma vez, junto com o crédito.

### Atributos (Issue #23)

`StatBlock` (`scripts/progression/stat_block.gd`): valor base + `StatModifier` (FLAT, INCREASED,
MORE) com origem (`talent:<id>`, `upgrade:<id>`). Ordem fixa:
`(base + Σflat) × (1 + Σinc) × Π(1 + more)`, depois os limites de `DEFS` (recarga ≤ 60%, crítico
≤ 75%, resistências ≤ 75%, mínimos de velocidade e área). Atributos: vida, escudo, dano,
velocidade, crítico (chance e multiplicador), área, recarga, sorte, coleta, regeneração,
resistências física/energia/corrupção, recarga do dash, ganho de XP e de fragmentos.
`remove_source`/`remove_prefix` tiram uma origem; `breakdown` lista de onde vem o valor; `changed`
avisa o Player, que recalcula uma vez por quadro (`apply_stats`). `PlayerStats` envolve o bloco e
traduz as chaves das melhorias (`damage_mult` → dano INCREASED etc.). Escudo no
`HealthComponent` (absorve antes da vida; volta após 4 s sem dano, 25%/s); área escala órbita,
alcance do raio e projétil; sorte vai para o sorteio de raridade das cartas.

### Talentos (Issue #34)

`TalentDef` (ramo, anel, custo e crescimento por nível, níveis, pré-requisitos, `effects`
"atributo/tipo" → valor por nível, `mechanics`: `rerolls`, `revive`, `start_level`). 24 talentos
em 7 ramos (`data/talents/`, gerados por `tools/data/make_talents.py`, que também escreve as
chaves `TALENT_*` em `strings.csv`). `TalentTree`: `buy` (gasto na carteira com ref única por nível
e redistribuição), `respec` (devolve tudo o que foi pago), `apply_profile` (efeitos no StatBlock no
início da run), `mechanic`, `validate_tree` (pré-requisito inexistente, ciclo, ramo vazio).
Debug/vitrine: `--talents=def_shield:3,off_power:2` (perfil temporário, nada é gravado).

### Economia (Issue #32)

`Wallet` (estático, opera sobre o perfil): `earn`, `spend`, `refund`, `can_afford`, `balance`,
`audit`. Cada lançamento `{kind, amount, reason, ref, balance, t}` vai para `profile["ledger"]`.
Mesma `ref` não lança duas vezes (run creditada uma vez, compra paga uma vez, inclusive depois de
reiniciar o jogo); gasto sem saldo falha sem efeito; saldo nunca negativo. `audit` confere a
soma dos lançamentos contra o saldo e o encadeamento de `balance`. Acima de 400 lançamentos os
mais antigos viram um `carry` com a soma. A recompensa de run (`credit_run`) entra como `earn`
com `ref = run_id`.

## Testes

- `tests/lib/error_trap.gd` (`Logger`): erro de script durante um teste o reprova, mesmo sem check falho.

Runner próprio headless (`tests/run_tests.gd`), sem dependências: descobre `tests/test_*.gd`,
executa métodos `test_*`, imprime resumo e sai com código ≠ 0 em falha. Executado no CI
(GitHub Actions, Godot headless em Linux).

**Bloqueio de merge (#44):** a `main` tem proteção de branch com os checks `tests` e `assets`
obrigatórios, branch atualizada exigida (`strict`) e `enforce_admins` ligado; force-push e remoção
estão proibidos. Validado no PR #68 (teste falhando de propósito): merge recusado, estado `BLOCKED`.

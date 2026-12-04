# Changelog

Formato baseado em [Keep a Changelog](https://keepachangelog.com/pt-BR/1.1.0/); versionamento semântico.

## [Não lançado]

## [1.1.0] - 2026-12-04

Notas: `docs/releases/v1.1.0.md`.

### Adicionado
- Cinemática de abertura (#87), de ~22 s, renderizada no Blender com os modelos reais do jogo:
  - o Núcleo Genesys no vazio;
  - o Rift se rasgando em magenta;
  - close no Genynho, que mergulha no Rift;
  - a Floresta Corrompida, onde o Guardião desperta;
  - o título animado por cima.
- Trilha própria sincronizada com os cortes da abertura. Qualquer tecla, clique ou botão pula
  para o menu.
- Menu principal com a nebulosa animada em laço de 10 s, atrás do diorama.

## [1.0.0] - 2026-12-04

Primeira release jogável. Notas: `docs/releases/v1.0.0.md`. QA: `docs/QA_v1.0.0.md`.
Builds Windows e Linux na página de Releases do GitHub.

### Adicionado
- Release v1.0.0 (#50):
  - checklist de QA executado (`docs/QA_v1.0.0.md`);
  - notas da release;
  - screenshots de marketing (`docs/marketing/`).
- Pipeline de builds (#47):
  - presets de export para Windows e Linux, com o `.pck` embutido;
  - workflow `release`: testes, exports, smoke test dos dois executáveis em runners limpos, zips
    com `SHA256SUMS.txt` e release publicada a partir da tag `v*`;
  - versão do projeto 1.0.0;
  - README com a seção "Jogar".
- Auditoria de arte (#48): `tools/art/audit_art.py` aplica o checklist da ART_DIRECTION a 156 itens.
  - Itens auditados: atlas quadro a quadro, objetos, tiles, interface, efeitos e as variantes das
    ruínas recoloridas.
  - Escreve `docs/ART_AUDIT.md` e falha com código 1 se algo sair do padrão.
  - Resultado: de 44 itens fora do padrão para 0.
  - Correções no pipeline:
    - recorte sem cantos sujos;
    - preto puro tingido;
    - sombra de contato terminando em alfa 0;
    - moldura das barras na cor do painel;
    - coluna e escombros das ruínas re-renderizados;
    - margem dos ícones evoluídos.
  - ART_DIRECTION: paleta das Ruínas travada (§4.3) e escala da §5 revista com as alturas
    aprovadas.
- Proteção da `main` (#44): CI obrigatório (`tests` e `assets`) para mesclar, inclusive para admins; repositório tornado público com autorização do dono.
- Infraestrutura do repositório: README, CLAUDE.md, templates de Issue/PR, CI, labels, milestones e backlog.
- Skills de `0xheycat/isometric-game-skills` (MIT, commit `6d2ddb0`) instaladas em `.claude/skills/`.
- Game Design Document, Direção de Arte, Roadmap, Arquitetura técnica, registro de Skills.
- Pipeline de arte local (Blender headless + Python): Genynho de corpo inteiro conforme o mascote (cabeça, tronco em ovo com emblema, braços articulados, jato de flutuação; 9 animações × 8 direções), slime corrompido
  (5 × 8), 17 props da Floresta Corrompida, terreno com 4 tipos e transições Wang, UI 9-slice, efeitos.
- `tools/build_assets.py` (um comando, determinístico) e `tools/validate_assets.py` no CI.
- Godot: isometria 2:1 (TileMapLayer + Y-sort), movimento em 8 direções com dash, `CameraRig`
  (look-ahead, zoom limitado, sem mostrar fora do mapa), HUD estilizado.
- Cena de referência visual (`docs/REFERENCE_SCENE.md`) e cena de validação de oclusão.
- Testes: isometria, autotiling, assets, movimento, câmera (18 testes).
- Arquitetura (#8): autoloads `GameState`, `Settings` (ConfigFile, aplicado na hora) e `SaveService`
  (JSON versionado, escrita atômica com `.bak`, migração v0→v1, crédito de run idempotente);
  Resources de definição (personagem, arma, inimigo, upgrade, talento) com `validate()`;
  componentes `HealthComponent`/`HitboxComponent`/`HurtboxComponent`; cena Main + `SceneRouter`
  com fade; camadas de física nomeadas; barramentos de áudio Music/SFX (31 testes).
- Combate (#16): pipeline de dano (tipos, resistências, crítico, mínimo), projétil Pulso com pool,
  inimigo base guiado por `EnemyDef`, knockback, hit flash, hit stop, números de dano, screen
  shake configurável, mira por mouse ou auto-mira; arena de combate (`--screen=combat`).
- Sons de combate sintetizados proceduralmente (`tools/audio/sfx.py`: disparo, impacto, morte de
  inimigo, dano no jogador, dash) e autoload `Sfx`; etapas `vfx` e `sfx` no `build_assets.py`;
  áudio no manifesto e no validador (45 testes).

- Projéteis (#17): sistema orientado a dados (arrays compactos, grade espacial, MultiMesh) com
  atravessar, ricochete, fragmentação e teleguiado por `WeaponDef`; projéteis inimigos
  (`EnemyDef.ranged_weapon`, orbe infectado com arte de esporo magenta); benchmark
  `--screen=bench` e vitrine `--screen=projectiles`; `docs/PERFORMANCE.md` (53 testes).
- Inimigos do bioma 1 (#19): Besouro de Silício (tanque) e Drone Infectado (atirador) modelados e
  renderizados no pipeline do Genynho, com idle, move, windup, attack, hurt e death em 8 direções;
  windup também no Slime; definições `data/enemies/beetle.tres` e `drone.tres`; área atingível e
  sombra por inimigo (`hurt_radius`, `hurt_height`); prancha `docs/screenshots/enemies_contact_v0.3.png`.
- IA dos inimigos (#18): máquina de estados com arquétipos por dados (perseguidor, tanque com
  investida, super armor e carapaça frontal, atirador que mantém distância); telegraphs no chão
  (`#FF3B6B`, preenchimento até o impacto, com luz própria); navegação por campo de fluxo
  compartilhado em grade (contorna obstáculos, sem cortar quinas) e A* para elites; separação da
  horda em grade espacial, sem física de corpo; vitrine `--screen=ai`. 200 inimigos: ~105 FPS
  médio na máquina de referência (69 testes).
- XP e coleta (#21): cada abate solta um fragmento de XP (ciano `#46E6FF`, 3 tamanhos por valor e
  dourado raro) que salta do corpo; no raio de coleta do jogador ele recua e acelera até ele, sem
  órbita. Fragmentos orientados a dados num único MultiMesh, com fusão dos que estão parados e
  limite de 600 sem perder XP. Curva de nível em `data/progression/xp_curve.tres`; barra e nível no
  HUD; anel e som de level up; tom do som de coleta sobe em sequência. 500 fragmentos no chão:
  1% low ≥ 80 FPS (80 testes).
- Validação de mapas (#15): `MapValidator` (alcance de zonas e arena, ilhas, raio livre do spawn,
  espaço para a horda, objetos sobrepostos) e lote de 500 seeds no CI com relatório por seed;
  `tools/sim/map_batch.gd`.
- Mapa procedural por seed (#14): `MapGenerator` (BSP, grafo de zonas com árvore geradora + laços,
  templates curados em `data/maps/templates/`, corredores por passeio aleatório, autômato celular
  nas bordas, ruído no terreno e na decoração) gera um `MapData` em JSON versionado (camadas
  ground/objects/walkable, validado ao carregar). A run (`--screen=run`, tela inicial) aplica o mapa:
  chão com transições Wang, floresta como parede (colisão em faixas), objetos, NavGrid, diretor e XP.
  Spawn seguro no centro, POIs (ruínas, cristais, poça de corrupção), sala secreta num beco por
  corredor estreito, arena do chefe na zona mais distante. Seed exibida na pausa (Esc), com botão para
  copiar. `--seed=N`, `--overview`. Geração ~85 ms.
- Spawn e dificuldade (#20): `SpawnDirector` com orçamento de ameaça por minuto
  (`base + growth·m^exp`, integral fechada) gasto em grupos por composição definidos em
  `data/spawning/forest_waves.tres` (6 grupos com janela de tempo e peso; o diretor junta crédito
  para os grupos caros). Elites por tempo (a partir de 4:00, a cada 75 s): 1,4× maiores, 6× vida,
  A* próprio, super armor e aura do rift no chão (`elite_aura.png`). Surgimento fora da tela em
  células livres da `NavGrid`; limite de 140 vivos com teto do crédito guardado (sem avalanche).
  Invulnerabilidade de 0,5 s com piscar após o jogador levar dano. Arena (`--screen=combat`) usa o
  diretor; `--director-time=S` começa no segundo S (90 testes).
- Armas (#24): Pulso Genesys, Orbes Orbitais (orbes girando em elipse no chão, dano contínuo por
  inimigo) e Raios Encadeados (acerta o mais próximo e salta entre inimigos, Line2D serrilhada com
  textura). Cada arma tem 5 níveis (`WeaponLevel`, acumulativos via `WeaponDef.at_level`) e o
  jogador carrega até 4 (`WeaponInventory`, executor por padrão). Linha de armas com ícone e nível no
  HUD; sprites `orbit_orb`, `chain_bolt`, ícones e som `chain_zap` gerados no pipeline (existentes
  inalterados, md5). `--weapons=pulse:3,orbit:2,chain:1` para vitrine/depuração.
- Level up com cartas (#22): ao subir de nível o jogo pausa e oferece 3 cartas distintas, com
  ícone, raridade, descrição e valores antes → depois. 5 raridades (Comum, Incomum, Rara, Épica,
  Lendária) multiplicam o valor da melhoria. Regras de elegibilidade: nível máximo, nível mínimo do
  jogador, arma exigida, banidas, inventário cheio. Pesos por melhoria, prioridade de evolução para
  armas a um nível do máximo, sorte desloca a raridade. 7 melhorias (`data/upgrades/`) com ícones
  próprios, cartas de arma nova e de nível de arma, carta de reserva (cura) quando nada é elegível.
  Rerolar (1 por run), teclas 1/2/3, vários níveis em sequência. Modificadores aplicados ao jogador e
  a todas as armas (`PlayerStats`). Primeira tabela de tradução (`data/i18n/strings.csv`, pt_BR).
- Ciclo da run e telas de fim (#31/#39): o `RunState` guarda seed, tempo, abates, elites, nível,
  XP, armas, melhorias e fragmentos. A run termina com derrota quando o Genynho morre, ou com vitória
  ao sobreviver até 12:00 (regra provisória até o chefe do #29). A recompensa segue o GDD:
  fragmentos por abates, elites e minutos; 100% na vitória e 60% na derrota; creditada uma vez por
  `run_id`. Telas de vitória e derrota com contagem animada, armas e melhorias da run, fragmentos
  ganhos, regra aplicada e total no perfil, e os botões "Nova run" e "Repetir seed". O tempo e os
  abates do HUD vêm do `RunState`, o mesmo do resumo. Flags: `--end-run=victory|defeat[@S]`,
  `--upgrades=id:n`.
- Framework de chefes (#28): `BossDef`/`BossPhase`/`BossPattern` em dados (fases por limiar de vida,
  padrões com wind-up/ativo/recuperação, peso, alcance, recarga e combos `chain_to`) e
  `BossController` (estados, troca de fase com transição invulnerável, sem repetir padrão, eventos no
  `EventBus`). Arena do chefe: o Rift abre um portal aos 10:00 na zona mais distante, a seta no HUD
  aponta o caminho, ao entrar a arena trava (barreira física e muralha de corrupção), a horda some e o
  chefe surge. Barra do chefe com marcas de fase e faixa de aviso a cada fase.
- Guardião do Núcleo Corrompido (#29): chefe em 3 fases (Protocolo, Rachadura, Colapso) com 7
  padrões — pisão (círculo), feixe de laser varrendo um cone, feixe duplo, invocação de drones,
  chuva de cristais, investida (faixa) e combo pisão→investida. Toda ameaça tem aviso no chão antes
  do dano. Na fase final a corrupção fecha a arena até 60% do raio. Modelo e 8 animações × 8 direções
  renderizados no pipeline; efeitos novos (cone de aviso, feixe, onda de choque, cristal, portal,
  muralha) e UI (barra do chefe, seta de objetivo). Recompensa exclusiva: 40–80 fragmentos e o
  desbloqueio `stability_core` no perfil. A vitória da run passa a ser derrotar o chefe.
  Playtest automatizado (`tools/sim/boss_sim.gd`, bot que só usa direcional e dash).
- Iluminação 2D em buffer único (`LightField` + `GlowLight`) no lugar de `PointLight2D`:
  arena vazia de 50 para 192 FPS na máquina de referência, mesmo visual.
- Save v2 (#33): perfil com personagens, talentos, recursos, armas, biomas, conquistas,
  desbloqueios, histórico das últimas 20 runs e estatísticas (vitórias, elites, chefes, tempo
  jogado). Esquema validado ao carregar; arquivo inválido é guardado como `.corrupt` e o perfil volta
  do backup, regravando o principal; save de versão mais nova não é sobrescrito. Migração v1 → v2.
- Economia permanente (#32): carteira de Fragmentos de Núcleo com ledger auditável (ganho, gasto,
  devolução), sem duplicação por referência, saldo nunca negativo, auditoria da soma.
- Runner de testes: `before_each`/`after_each` opcionais por teste.
- Atributos (#23): `StatBlock` com modificadores flat, aumentado e "more" de origens rastreáveis,
  limites por atributo e recálculo por sinal. Novos atributos em jogo: escudo (absorve dano, volta
  após 4 s; aparece no HUD), área, multiplicador de crítico, sorte, resistências por tipo, recarga
  do dash, ganho de XP e de fragmentos.
- Árvore de talentos (#34): 24 talentos em 7 ramos (Ofensiva, Defensiva, Mobilidade, Energia,
  Tecnologia, Exploração, Purificação) com pré-requisitos, custos crescentes por nível e efeitos em
  atributos e mecânicas (rerolagem extra, revive único, arma inicial um nível acima). Compra pela
  carteira, redistribuição com devolução total, aplicação no início da run.
- HUB Núcleo Genesys (#36): plataforma flutuante pré-renderizada no Blender (portal do Rift com
  vórtice animado, terminal de talentos, registro, arsenal, Núcleo central, pilares e caixas) sobre
  um fundo de nebulosa com parallax. O Genynho anda livre e interage por proximidade (E / F / Enter
  / Y). O jogo começa no HUB; o portal abre a run.
- Retorno ao HUB (#39): "Voltar ao HUB" na tela de vitória/derrota, ao lado de "Nova run" e
  "Repetir seed". Ciclo HUB → run → HUB testado de ponta a ponta.
- Terminal de Talentos (#35): árvore radial com pan e zoom (mouse, teclado e controle), ícones por
  talento, estados bloqueado / sem fragmentos / disponível (pulsa) / adquirido / máximo, conexões
  animadas, tooltip com custo e motivo do bloqueio, compra e redistribuição com confirmação.
- Registro (estatísticas e últimas runs do perfil) e Arsenal (armas desbloqueadas) no HUB.
- 9 ícones novos de talento, moldura de nó, tecla de interação e fundo do vazio do Rift
  (`tools/art/talent_icons.py`); `--profile=<nome>` para capturas sem tocar no perfil do jogador.

- Elites com afixos (#27): Blindado, Veloz, Vampírico, Explosivo e Rift-tocado (um afixo; dois a
  partir de 8 min), sorteados pela seed. Cada afixo muda atributos e comportamento (resistência,
  rastro, roubo de vida, explosão marcada no chão ao morrer, saltos pelo Rift) e tem partículas e
  ícone próprios; placa sobre o elite com nome ("Besouro Blindado Vampírico"), ícones e vida.
- Baús (#27, base do #30): comum, raro, épico e selado, pré-renderizados no Blender (fechado e
  aberto). Todo elite deixa um baú selado (raro ou épico). Recompensas: XP, cura, escolha extra
  de carta com sorte maior e Fragmentos de Núcleo.
- Nomes traduzidos dos inimigos (Besouro, Slime, Drone).
- Eventos da run (#30): Santuário de Cristal (troca vida por uma escolha extra de carta), Fenda
  Instável (desafio por tempo com levas de inimigos, recompensa em baú), Terminal Antigo (uma entre
  três bênçãos até o fim da run) e Baú Selado (elites). Estruturas pré-renderizadas no Blender, com
  estado ativo e gasto.
- Menu principal (#37): Continuar, Novo jogo (com confirmação se houver progresso), Configurações
  e Sair sobre o diorama do Núcleo Genesys; o jogo abre no menu e Esc no HUB volta a ele.
- Seleção de personagem: Genynho em corpo inteiro com atributos; Sentinela e Analista como
  personagens futuros bloqueados, com a condição e o progresso do desbloqueio.
- Configurações: volumes, tremor de tela, tela cheia, VSync e números de dano, gravados na hora.
- Controle: A confirma, B volta, D-pad e analógico navegam em todos os menus.
- HUD de combate (#38): barra de escudo sob a vida, XP em número, tempo e abates alinhados à
  direita, ataque e dash com recarga radial e segundos restantes, recursos da run (fragmentos e
  baús) e objetivo atual pela fase da arena do chefe ("O Rift abre em mm:ss", "Entre na arena",
  "Derrote o Guardião").
- Minimapa: chão do mapa na mesma projeção 2:1, névoa que se revela em volta do Genynho e
  marcadores de eventos (cinza quando gastos), baús, elites e arena do chefe.
- Legibilidade: textos do HUD com corpo mínimo 18 (12 px em 1280×720); testado em 1280×720,
  1920×1080 e 2560×1440. O slot da habilidade ainda sem efeito saiu da barra (volta com o #25).
- Habilidade ativa (#25): Sobrecarga do Genynho (Q, botão direito ou X no controle), onda de choque
  de 260 px no chão (dano + empurrão) e 4 s de recarga das armas 25% menor; recarga de 12 s no HUD.
- Seis passivas no level up (a partir do nível 2, 3 níveis cada): Sobrecarga Energética (abate reduz
  a recarga da Sobrecarga), Fragmentação (inimigo abatido estilhaça), Núcleo Térmico (acertos
  queimam), Escudo Reativo (escudo máximo + escudo a cada dash), Sifão de Dados (abate cura) e Eco
  do Dash (pulso no ponto de partida do dash). Ícones novos no pipeline de UI e som da Sobrecarga
  sintetizado.
- Interagir fica só no E/F/Enter (a habilidade saiu do E).
- Evoluções (#26): arma no nível máximo + passiva ⇒ carta de evolução garantida no level up.
  Tempestade de Íons (Raios Encadeados + Sobrecarga Energética: 8 saltos com descarga em área),
  Coroa Solar (Orbes + Núcleo Térmico: cinco sóis que incendeiam), Rede Neural (Pulso +
  Fragmentação: teleguiado, ricochete e divisão) e Singularidade (Pulso + Eco do Dash: vórtice do
  Rift que puxa e implode). Ícones dourados e sprite do sol no pipeline; faixa "EVOLUÇÃO" no HUD.
- Configurações completas (#40) em abas: Áudio (volumes por barramento), Vídeo (qualidade
  baixa/média/alta, resolução da janela, tela cheia, VSync), Jogo (tremor de tela, números de dano,
  auto-mira) e Controles (remapear a tecla principal de cada ação; conflito troca as teclas;
  restaurar padrão). Tudo aplicado na hora e gravado; também na pausa. HUD e avisos de interação
  mostram a tecla atual.
- Controle físico (#41): mira pelo analógico direito (inclinar já atira, estilo twin-stick; RT
  continua valendo), troca automática entre controle e teclado/mouse pelo último uso (cursor some
  com o controle) e avisos/HUD com os botões do controle (RT, X, A, Y). Ciclo inteiro jogável só
  com o controle: menu, seleção, HUB (analógico + Y), run, pausa, level up e fim de run.
- Áudio (#42): barramentos Music, SFX, UI (envia ao SFX) e Ambience, com volume "Ambiente" nas
  configurações. Onze efeitos novos sintetizados (desbloqueio, queda do Genynho, vitória, portal,
  baú, rugido/pisão/laser do Guardião e sons de interface), que substituem o level up emprestado
  em baús, terminal, santuário, talentos e portal. Música sintetizada em laço sem emenda: Núcleo
  Genesys (menu/HUB), Floresta Corrompida (bioma 1) e Guardião (chefe), mais o ambiente da
  floresta; transição cruzada pelo autoload `Music`. Botões, foco e cancelar tocam sozinhos.
  Licenças registradas por arquivo em `docs/ASSET_LICENSES.md`.
- Iluminação e VFX (#43): luz por bioma (`BiomeDef` em `data/biomes/`: ambiente — o papel do
  CanvasModulate —, limiar e tom do brilho, música); brilho (halo em volta das fontes de luz) na
  média e na alta; inimigos derrotados dissolvem com borda do Rift e soltam faíscas que brilham
  (quantidade pela qualidade); alta com mais partículas de ambiente. Comparativo baixa/alta em
  `docs/screenshots/lighting_low_vs_high_v0.4.webp`; flag `--quality=N` para capturas.
- Balanceamento (#45): simulador de runs completas (`tools/sim/run_sim.gd` + bot `run_bot.gd`,
  jogo real em headless) e lote paralelo (`tools/sim/balance.py`) com perfis novato/veterano/
  mestre (0/300/1500 fragmentos em talentos); relatório em `docs/BALANCE_REPORT.md` e dados em
  `data/balance/`. Telemetria local opcional (Configurações → Jogo, desligada por padrão): uma
  linha JSON por run em `user://telemetry/runs.jsonl`, nada sai do computador. Ajustes: primeiro
  elite às 5:00 (antes 4:00), elites com vida ×5 e dano ×1,25 (antes ×6 e ×1,5), crescimento da
  horda 8 (antes 9) e Rift às 11:00 (antes 10:00). Resultado em 10 seeds: novato 50 %, veterano
  70 %, mestre 100 % de vitórias; run vencida em 11,6–11,7 min.
- Desempenho (#46): benchmarks de estresse com 50/100/200/400 inimigos, 300 projéteis e 150
  fragmentos nas qualidades Média e Alta (`tools/bench/run_benchmarks.py`, 3 execuções por
  cenário) em `docs/BENCHMARKS.md`, com hardware e decomposição do custo por tick. Média ≥ 60 FPS até
  200 inimigos (o jogo limita a horda a 140 vivos); 400 fica em ~22 FPS, documentado como fora do
  alcance do jogo. Duas otimizações testadas (LOD por distância e corte da separação) pioraram e
  foram descartadas, com os números registrados.
- Bioma 2, Ruínas Digitais (#49): vencer a Floresta Corrompida libera as ruínas, e o Portal do Rift
  passa a oferecer a escolha do destino.
  - **Tileset:** `tools/art/terrain.py --biome ruins` gera poeira de concreto, placas técnicas
    com trilhas de circuito, líquen frio e anomalia magenta com blocos de glitch. As transições
    Wang são as mesmas, e o layout do TileSet também.
  - **Objetos:** 17 renderizados no Blender (`tools/art/ruins_models.py`): monólitos de servidor,
    monólitos rachados pela anomalia, colunas-antena, estilhaços de dados, cabos, nódulos e
    escombros. Têm as mesmas chaves e footprints da floresta, então o gerador e as colisões não
    mudam.
  - **Inimigos e chefe:** Slime de Dados, Besouro de Silício, Drone Anômalo e Guardião do Núcleo
    Fraturado. Usam a mesma arte com outra paleta (rotação de matiz no shader) e são mais fortes
    (vida ×1,35; chefe ×1,3, que invoca drones das ruínas). Todos são gerados a partir da
    floresta por `tools/data/biome_variants.py`.
  - **Mapa:** parâmetros próprios, com mais laços e corredores mais retos.
  - **Música:** "ruins" e ambiente sintetizados.
  - **Mecânica:** pisar na anomalia rende +50 % de XP, mas corrói 3 de vida a cada 0,5 s.
  - **Tela de fim:** avisa quando um bioma novo é liberado.

- Distribuição pela seed: todo mapa tem ao menos um de cada evento, cópias afastadas entre si e do
  spawn, baús comuns e raros nas salas e um baú épico na sala secreta.

### Corrigido
- Menu principal: o rodapé mostrava "v0.4" fixo; agora mostra a versão do projeto.
- Árvore de talentos no controle: o D-pad para cima/baixo dava zoom em vez de mover a seleção
  (o zoom fica no LB/RB); o pan pelo analógico direito lia só o controle 0.
- Projétil teleguiado que atravessa largava o alvo já atingido só quando ele morria, e ficava
  orbitando o inimigo sem ir para o próximo (apareceu com a Rede Neural).
- Sombras de contato largas (Núcleo, estações) eram cortadas em linha reta na borda do recorte;
  agora somem antes da borda.
- O runner de testes contava como aprovado um teste interrompido por erro de script (o erro aborta
  a função antes de qualquer verificação falhar). Agora um `Logger` captura erros de script durante
  cada teste e o reprova.
- A iluminação estourava ao trocar de tela (voltar ao HUB, "Nova run"): o mundo novo entra antes de
  o antigo sair, e o LightField que saía devolvia a camada de luz à tela. Agora só o último a sair
  devolve.
- Sombras de contato dos objetos deixavam um retângulo quase invisível no chão liso (cauda do
  desfoque com alfa 1–5); a cauda é cortada.
- O tempo da run (`RunState.time`) nunca avançava: `GameState.tick` não era chamado. Agora o relógio
  da run anda nas cenas de run e para com o jogo pausado.
- `run_id` repetia ao jogar a mesma seed no mesmo segundo, e a recompensa da nova run era recusada.
  Agora o id tem um componente aleatório; há teste de regressão.
- Templates vizinhos que se sobrepunham podiam pôr dois objetos na mesma célula (6 em 500 seeds);
  agora há um objeto por célula.
- Inimigos surgiam longe pelo caminho em mapas com corredores (perto em linha reta, mas atrás da
  floresta) e demoravam a chegar: o ponto de surgimento agora respeita o custo de caminho do campo
  de fluxo.
- Cercado pela horda, golpes seguidos renovavam o hit stop sem fim e o jogo ficava em câmera
  lenta; agora há intervalo mínimo entre hit stops. Teste de regressão.
- Projéteis com poucos ativos não eram desenhados quando longe da origem do mundo (caixa
  envolvente do MultiMesh); teleguiado orbitava alvos dentro do raio de curva.
- Projétil reutilizado do pool acertava o alvo anterior no instante do disparo (metade dos tiros
  se perdia). Teste de regressão.
- HUD e números de dano usavam o peso mais fino da Manrope variável; agora 700/800.

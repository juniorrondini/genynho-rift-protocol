# Uso das Skills

Fonte: <https://github.com/0xheycat/isometric-game-skills> — licença MIT — commit `6d2ddb0`
(instalado em 2026-12-03 em `.claude/skills/`, 21 skills).

## Auditoria de segurança e dependências (Issue #2)

- Conteúdo: Markdown + scripts Python (Pillow) + JSON de workflow ComfyUI.
- Scripts revisados (`cleanup_alpha.py`, `pack_atlas.py`, `build_assets.py`, `validate_skills.py`,
  `build_workflow.py`): sem acesso a rede, sem `subprocess`/`os.system`/`eval`. O único
  carregamento dinâmico (`importlib` em `build_assets.py`) importa os próprios scripts da Skill.
- Dependências: Pillow (já usada no projeto). Nenhuma dependência paga.

## Compatibilidade com o hardware

| Requisito da Skill | Máquina de referência | Decisão |
|---|---|---|
| `comfyui-lowvram-setup`: GPU 12 GB (RTX 3060) para SDXL | Intel UHD 630 (iGPU, 1 GB compartilhado), i5-10500T, 16 GB RAM | **Inviável.** SDXL em CPU leva vários minutos por imagem e não garante consistência entre frames. Não aplicada. |
| Geração por difusão (terrain/object/character) | idem | Substituída por **pré-render 3D procedural no Blender** (gratuito, local) + texturas procedurais em Python. Mantém os *processos e critérios* das Skills (estilo travado, seed fixa, 8 direções, âncora fixa, cutout, atlas). |

Limitação documentada: se uma GPU dedicada for disponibilizada, a Skill `seamless-isometric-terrain`
pode ser usada para gerar variações de textura pintada que alimentam o mesmo pipeline.

## Registro por tarefa

| Issue | Tarefa | Skills aplicadas | Verificação executada |
|---|---|---|---|
| #2 | Instalação e validação | `using-isometric-skills` | `python -I -X utf8 scripts/validate_skills.py` → **21 skills, 0 erros** (exit 0). No Windows é preciso `-X utf8` (console cp1252 quebra no emoji final). Cópia instalada idêntica à origem (`diff -rq`). |
| #4 | Direção de arte | `isometric-art-direction` | `docs/ART_DIRECTION.md` completo; personagem, objetos e terreno renderizados com a mesma câmera/luz/paleta e comparados lado a lado (prancha em `docs/art/`) |
| Fase 1 | Roteamento | `using-isometric-skills` | Ordem registrada: art-direction → character-sprites + animated-sprite-generation → transparent-cutout-cleanup → spritesheet-atlas-packing → seamless-isometric-terrain + autotiling-transitions → object-sprites → godot4-isometric-tilemap + depth-sorting-occlusion → asset-pipeline-automation |
| #5/#6 | Genynho | `isometric-character-sprites`, `animated-sprite-generation` | 9 animações × 8 direções; câmera e âncora fixas por construção (mesma câmera ortográfica, origem do mundo = pés); loops por função periódica (frame N → frame 1) |
| #6/#12/#19 | Cutout e atlas | `transparent-cutout-cleanup` (`clean_image`), `spritesheet-atlas-packing` (`pack_atlas`) | Scripts da Skill importados diretamente por `tools/art/process_*.py`; atlas potência de 2 com padding 2 px + extrusão; âncoras por frame preservadas; `AtlasTexture.margin` restaura o frame lógico |
| #11 | Terreno | `seamless-isometric-terrain` (regras: forma única, seed fixa, superfície varia), `autotiling-transitions` | Losango 128×64 idêntico em todos os tiles; textura de mundo periódica ⇒ sem emendas por construção; transições Wang por cantos (16 casos) testadas em `tests/test_iso.gd` |
| #12 | Objetos | `isometric-object-sprites`, `isometric-building-sprites` (pilares com footprint) | Um objeto por imagem, âncora centro-base, footprint e sombra de contato; placement test na cena de referência |
| #9 | Isometria no Godot | `isometric-grid-math`, `godot4-isometric-tilemap`, `depth-sorting-occlusion`, `tile-picking-interaction` | TileSet ISOMETRIC/DIAMOND_DOWN 128×64; ida-e-volta em 10 000 células; picking dentro do losango; Y-sort com origem nos pés |
| #7 | Pipeline | `asset-pipeline-automation` | `tools/build_assets.py` (um comando) + `tools/validate_assets.py` (falha alto; roda no CI) |
| #11 | Pedra das ruínas (4º terreno) | `seamless-isometric-terrain`, `autotiling-transitions` | Voronoi periódico (toro) ⇒ sem emendas; RNG próprio para não alterar texturas existentes (hashes conferidos); 16 casos × 4 fontes testados |
| #10 | Câmera | `camera-pan-zoom-controls` | `CameraRig`: clamp rígido, zoom mínimo recalculado pela área; `tests/test_camera.gd` (4 cantos, zoom extremo, look-ahead) + screenshot no canto |
| #9/#12 | Oclusão | `depth-sorting-occlusion`, `isometric-object-sprites` | `occlusion_scene.tscn`: Genynho nos 4 lados da árvore e 3 objetos num tile, screenshot inspecionado |
| #7 | Idempotência | `asset-pipeline-automation` | `build_assets.py --skip-render` 2× ⇒ hashes de `assets/` e `data/` idênticos; validação 1123 referências, 0 erros |
| #17 | Desempenho | `canvas-performance-optimization` | Medido antes (benchmark na arena real, 3 execuções); causa achada por decomposição (luzes 2D, Area2D por projétil, horda); correções: buffer único de luz, projéteis em arrays + grade espacial + MultiMesh (sem alocação por disparo, culling pela caixa dos ativos); medido depois: 1000 projéteis com 1% low ≥ 84 FPS (`docs/PERFORMANCE.md`) |
| #18 | IA e navegação da horda | `isometric-pathfinding`, `isometric-grid-math`, `canvas-performance-optimization` | Vizinhança de 8 com regra de quinas (diagonal só se as duas ortogonais estão livres), custos 10/14, caminho em células livres; A* (AStarGrid2D) com a mesma regra e mesmo custo do campo de fluxo (teste); conversão mundo↔célula conferida contra o TileMapLayer em 3000 pontos; inimigos contornam parede em teste; benchmark de 200 inimigos antes/depois em `docs/PERFORMANCE.md` |
| #19 | Inimigos (slime, besouro, drone) | `isometric-character-sprites`, `animated-sprite-generation`, `transparent-cutout-cleanup`, `spritesheet-atlas-packing` | 8 direções reais (sem espelhamento) com a mesma câmera, luz e âncora do Genynho; 6 animações por inimigo (loops idle/move fecham no frame 1; windup/attack/hurt/death não repetem); cutout e atlas pelos scripts das Skills; `test_assets.gd` confere as 6 animações × 8 direções com tamanho lógico idêntico; prancha de contato e inspeção na cena de referência e na horda |
| #21 | XP e coleta | `canvas-performance-optimization`, `animated-sprite-generation` | Fragmentos sem nó por instância (arrays + MultiMesh, caixa dos ativos), medidos com 0 e 500 no chão em execuções intercaladas; brilho dos fragmentos em 4 quadros que fecham o ciclo e anel de level up de 8 quadros sem repetição. Nenhuma Skill de grade/tile se aplica. |
| #20 | Spawn e dificuldade | `isometric-pathfinding` (células livres da NavGrid como pontos de surgimento), `animated-sprite-generation` (aura de elite) | Pontos de surgimento sempre em célula livre e fora da tela (200 sorteios testados com faixa bloqueada); aura de 8 quadros com loop fechado (1/6 de volta, simetria de 6 runas); efeitos existentes conferidos por md5 (inalterados). |
| #14 | Mapa procedural | `tilemap-data-format`, `autotiling-transitions`, `isometric-pathfinding` | MapData em JSON puro e versionado com camadas separadas (ground, objects, walkable) e validação ao carregar (versão, dimensões, índices): testado com mapas corrompidos. Terreno por célula vira cantos Wang (vértice entra na camada com ≥ 2 das 4 células), mesmo GroundBuilder do #11. Conectividade com vizinhança 4 (a navegação não corta quinas): todo chão ligado ao spawn em 6 seeds; NavGrid montada da camada walkable, paredes conferidas célula a célula. |
| #15 | Validação de mapas | `isometric-pathfinding` | Flood fill com a mesma vizinhança da navegação (4, sem cortar quinas); 500 seeds com 0 falhas depois de corrigir a sobreposição de objetos que o próprio lote encontrou (6 seeds); validador testado contra mapas quebrados de propósito. |
| #24 | Armas | `animated-sprite-generation`, `depth-sorting-occlusion` | Orbe em 6 quadros com loop fechado (fase periódica); raio em tile horizontal que repete sem emenda (`LINE_TEXTURE_TILE`); orbes trocam de z pela metade da elipse (atrás/na frente do Genynho); distância de alvo do raio medida no chão (y × 2). Efeitos existentes conferidos por md5. |
| #22 | Level up com cartas | Nenhuma Skill específica (sistema de gameplay, como indica a Issue) | Ícones e moldura da carta gerados no pipeline de UI (`effects_ui.py`, ao fim, existentes conferidos por md5); manifesto validado. |
| #31/#39 | Ciclo da run e telas de fim | Nenhuma Skill específica (sistema de gameplay, como indicam as Issues) | — |
| #28/#29 | Guardião e arena | `isometric-character-sprites`, `animated-sprite-generation`, `transparent-cutout-cleanup`, `spritesheet-atlas-packing`, `isometric-grid-math` | 8 animações × 8 direções com a mesma câmera, luz e âncora dos outros personagens (escala 1,55, frame 576); loops idle/move fecham no frame 1; portal em 8 quadros com loop fechado; cutout e atlas pelos scripts das Skills; distâncias e áreas de ataque medidas no chão (y × 2), barreira em elipse 2:1. Efeitos existentes conferidos por md5. |
| #32/#33 | Economia e save | Nenhuma Skill específica (sistema de gameplay, como indicam as Issues) | — |
| #23/#34 | Atributos e talentos | Nenhuma Skill específica (sistema de gameplay, como indicam as Issues) | — |
| #36/#39/#35 | HUB, retorno e Terminal de Talentos | `isometric-building-sprites`, `depth-sorting-occlusion`, `isometric-object-sprites`, `spritesheet-atlas-packing`, `transparent-cutout-cleanup`, `camera-pan-zoom-controls` | Estações com footprint definido e âncora no centro-base, mesma câmera ortográfica 2:1, luz e escala do Genynho; chão do HUB fora do Y-sort e estações com origem nos pés (jogador passa atrás do Núcleo e do portal corretamente); atlas `hub_props` pelo empacotador das Skills; cutout com corte da cauda da sombra; árvore de talentos com zoom em torno do cursor, limites de zoom e de pan. |
| #27 | Elites e baús | `isometric-object-sprites`, `transparent-cutout-cleanup`, `spritesheet-atlas-packing`, `depth-sorting-occlusion` | Baús com footprint e âncora no centro-base, mesma câmera 2:1, luz e escala dos props; cutout com corte da cauda da sombra; atlas `event_props` pelo empacotador das Skills; origem nos pés no Y-sort (baú aberto aos pés do Genynho fica na frente dele, como deve); explosão e salto medidos no chão (y × 2), destino do salto só em célula caminhável. |
| #30 | Eventos e recompensas | `isometric-object-sprites`, `transparent-cutout-cleanup`, `spritesheet-atlas-packing`, `depth-sorting-occlusion`, `isometric-pathfinding` | A Issue indica sistema de gameplay; as Skills entram na arte e no posicionamento: estruturas com footprint e âncora no centro-base, mesma câmera/luz/escala, estados ativo e gasto no atlas `event_props`; colisão em elipse no footprint (santuário e terminal bloqueiam, a fenda é chão); posições só em células caminháveis com folga, ligadas ao spawn pela mesma vizinhança da navegação (30 seeds testadas). |
| #37 | Menu e seleção | Nenhuma Skill específica (sistema de gameplay, como indica a Issue); `isometric-character-sprites` no retrato de corpo inteiro | Retrato herói com a mesma luz/material do Genynho in-game (pipeline de retrato existente; retrato e turnaround anteriores saíram idênticos byte a byte); o diorama reaproveita o atlas do HUB com origem nos pés e Y-sort. |
| #38 | HUD e minimapa | `isometric-grid-math`, `tile-picking-interaction` | O minimapa usa a mesma projeção 2:1 do mundo (`cell_position` → escala única, sem rotacionar o mapa), então as direções batem com a tela; cada célula vira um losango 2:1 que cobre os vãos; a célula do jogador sai do ponto mais próximo no minimapa, sem depender do TileMapLayer. Interface sem arte nova: 9-slice e ícones do pipeline de UI existente. |
| #25 | Habilidades e passivas | Nenhuma Skill específica (sistema de gameplay, como indica a Issue); `isometric-grid-math` nas áreas | Raios de dano medidos no chão (y × 2) e anéis desenhados como elipse 2:1, como o resto do combate. Ícones no pipeline de UI existente; ícones e sons anteriores conferidos por md5 (inalterados). |
| #26 | Sinergias e evoluções | Nenhuma Skill específica (sistema de gameplay, como indica a Issue); `animated-sprite-generation` no sol da Coroa Solar | Sol em 6 quadros com loop fechado (fase periódica), mesma escala e âncora do orbe orbital; gerado depois dos demais efeitos para não mudar o RNG deles (efeitos e ícones existentes conferidos por md5, inalterados). Vórtice e descargas medidos no chão (y × 2). |
| #40 | Configurações e controles | Nenhuma Skill específica (sistema de gameplay, como indica a Issue) | — |
| #41 | Suporte a controle físico | Nenhuma Skill específica (sistema de gameplay, como indica a Issue) | — |
| #42 | Áudio e efeitos sonoros | Nenhuma Skill específica (sistema de gameplay, como indica a Issue) | — |
| #43 | Iluminação e efeitos visuais | Nenhuma Skill específica (sistema de gameplay, como indica a Issue) | — |
| #46 | Otimização de desempenho | `canvas-performance-optimization` (princípios) | Medir antes de otimizar: cenário fixo e reproduzível, 3 execuções, FPS médio e 1% low; custo decomposto por etapa com cronômetro (IA, movimento, animação, separação, campo de fluxo, motor de física). Cada otimização só entra se o número melhorar: LOD por distância e corte da separação pioraram e foram descartados. |
| #45 | Balanceamento | `isometric-pathfinding` (no bot de simulação) | O bot anda pelo mesmo A* da run (`NavGrid`), com alvo e origem trocados pela célula andável mais próxima quando caem em objeto ou borda; distâncias medidas no chão (y × 2). |

*(atualizado a cada Issue concluída)*

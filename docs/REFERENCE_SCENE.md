# Cena de referência visual (Issue #13)

`scenes/reference/reference_scene.tscn` (script `scripts/world/reference_scene.gd`) é a **barra
de qualidade** do jogo: todo asset novo deve parecer pertencer a esta cena.

![Cena de referência](screenshots/reference_scene_v0.1.png)

## Conteúdo

| Elemento | Implementação |
|---|---|
| Genynho | `scenes/player/player.tscn`: corpo inteiro do mascote (cabeça, tronco em ovo, braços articulados, jato), 9 animações × 8 direções, sombra de contato, brilho azul do jato (PointLight2D) |
| Inimigos | 3 slimes corrompidos (`assets/enemies/slime/`), idle/ataque/movimento, luz violeta |
| Terreno | 4 tipos: terra (base), pedra das ruínas, musgo, corrupção; transições Wang por cantos (16 casos) |
| Vegetação e objetos | 17 props pré-renderizados (árvores antigas e corrompidas, arbustos, cogumelos, cristais, rochas, pilares, toco) com âncora nos pés e colisão por footprint |
| Iluminação | `CanvasModulate #8FA6C9` (noite azulada) + PointLight2D em cristais, fungos, slimes e Genynho |
| Partículas | esporos aditivos (CPUParticles2D) seguindo o jogador |
| HUD | retrato, vida, XP, tempo, abates e 3 slots de habilidade (UI 9-slice própria, fonte Manrope) |
| Câmera | `CameraRig`: suavização, look-ahead, zoom limitado (roda/`+`/`-`/D-pad), nunca mostra fora do mapa |

## Estrutura

- Mapa jogável 34×34 em losango; **borda decorativa** de 19 tiles (floresta densa) cobre o
  retângulo envolvente, então a câmera limitada a esse retângulo nunca mostra vazio.
- Parede invisível (4 `SegmentShape2D`) no contorno do losango.
- Camadas de chão: `Ground` (z −20), `Stone` (−19), `Moss` (−18), `Corrupt` (−17); objetos e
  personagens no nó `World` com Y-sort (origem nos pés).
- Montagem determinística (seed `4242`): mesma cena a cada execução.

## Evidências

| Verificação | Arquivo |
|---|---|
| Cena completa 1920×1080 | `docs/screenshots/reference_scene_v0.1.png` |
| Câmera no canto oeste (sem vazio) | `docs/screenshots/camera_corner_left.png` |
| Oclusão nos 4 lados da árvore + 3 objetos num tile | `docs/screenshots/occlusion_tree_4_sides.png` (cena `scenes/reference/occlusion_scene.tscn`) |
| Genynho × mascote original | `docs/art/genynho_comparison.png` |
| Prancha de turnaround e expressões | `docs/art/genynho_concept_sheet.png` |
| Terreno 32×32 sem emendas (visão geral, 1×, 2×) | `docs/screenshots/terrain_32x32_{overview,1x,2x_crop}.png` |

Inspeção contra `ART_DIRECTION.md`: projeção 2:1, luz superior-esquerda consistente entre
personagem, objetos e terreno; contorno tingido `#14131F`; paleta do bioma (verde-azulado,
roxo da corrupção, ciano dos cristais); nenhuma primitiva geométrica visível como arte.

## Como capturar

```powershell
python tools/screenshot.py - docs/screenshots/reference_scene_v0.1.png --frames 90
python tools/screenshot.py - docs/screenshots/camera_corner_left.png --frames 90 --extra=--player-cell=0,33
python tools/screenshot.py res://scenes/reference/occlusion_scene.tscn docs/screenshots/occlusion_tree_4_sides.png --frames 30
```

## Pontos de melhoria registrados

- Detalhe nas costas do tronco do Genynho (painel) — polimento (#45).
- Ícones de habilidade definitivos virão com as habilidades (#25/#38).
- Variação de cor por instância nos props (tinta leve) para quebrar repetição em mapas grandes (#14).

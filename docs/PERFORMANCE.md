# Desempenho

> Benchmarks de estresse por número de inimigos e qualidade (Issue #46): `docs/BENCHMARKS.md`.

Máquina de referência: Intel UHD Graphics 630 (iGPU), i5-10500T, 16 GB RAM, Windows 11.
Godot 4.7.2, renderizador `gl_compatibility`, viewport 1920×1080 (janela 1600×900).

## Como medir

```powershell
& $env:GODOT --path . -- --screen=bench --bench-count=1000 --bench-enemies=20 --bench-seconds=10
#   --bench-no-lights  remove as luzes 2D (diagnóstico)
```

`scripts/bench/projectile_bench.gd` roda sobre a **arena de combate real** (terreno, 130+ props,
luzes, inimigos vivos que reaparecem) com o jogador invulnerável e parado. Mantém `count`
projéteis ativos (atravessam tudo: pior caso de detecção, com acertos contínuos), vsync desligado
e FPS ilimitado, aquece 3 s e mede o tempo de cada frame. Imprime `BENCH {json}`:
FPS médio, **1% low** (FPS do percentil 99 do tempo de frame), pior frame e tempo de física.
Cada cenário foi executado **3 vezes**; as tabelas mostram as três execuções.

## Issue #17 — 1000 projéteis

Critério: 1000 projéteis ativos sem queda abaixo de 60 FPS na máquina de referência.

### Antes (2026-12-03, `main` após #16)

| Cenário | FPS médio | 1% low | Física |
|---|---|---|---|
| Arena vazia | 50–51 | 41 | 0,1 ms |
| Arena vazia, sem luzes 2D | 246 | 147 | 0,2 ms |
| 1000 projéteis (Area2D cada) | 48 | 29 | 7,1 ms |
| 1000 projéteis + 10 inimigos | 144 *(sem luzes)* | 56 | 10,6 ms |

Diagnóstico (Skill `canvas-performance-optimization`: medir antes de otimizar):

1. **Luzes 2D** custavam ~75 % do frame. No renderizador de compatibilidade, cada
   `PointLight2D` redesenha tudo o que ilumina; a arena tem ~120 fontes (cristais, cogumelos,
   pilares, árvores corrompidas, slimes, jogador).
2. **Projéteis como `Area2D`**: 1000 áreas movidas por tick atualizam o broadphase do motor
   (8,7 ms de física).
3. **Horda empilhada**: inimigos `CharacterBody2D` colidindo entre si sobre o jogador geram picos
   de centenas de ms (30 inimigos parados no jogador: 17 FPS, pior frame 411 ms).

### Correções

- **`LightField`** (`scripts/world/light_field.gd`): as luzes viram `GlowLight` (sprite aditivo numa
  camada de visibilidade própria). Um `SubViewport` em meia resolução, que compartilha o
  `World2D`, desenha só essa camada; uma passada de tela cheia calcula
  `cor do mundo × (ambiente + Σ luzes)`, o mesmo modelo de luz do Godot (inclusive acima de 1),
  com custo fixo. Diferença visual média contra as `PointLight2D`: 3,2/255 por canal
  (`docs/screenshots/lightfield_before_after.png`).
- **`ProjectilePool` orientado a dados** (`scripts/combat/projectile_pool.gd`): estado em arrays
  compactos, sem nó por projétil; colisão por grade espacial de 128 px contra as hurtboxes da
  equipe-alvo (uma consulta de dicionário por projétil por tick); desenho por
  `MultiMeshInstance2D` (uma chamada por visual) com caixa envolvente calculada a cada frame.

### Depois (mesma máquina, 3 execuções por cenário)

| Inimigos | Projéteis | FPS médio | 1% low | Pior frame | Física |
|---|---|---|---|---|---|
| 0 | 0 | 192 / 192 / 191 | 119 / 124 / 121 | 22 / 20 / 21 ms | 0,2 ms |
| 0 | 1000 | 178 / 173 / 174 | 112 / 103 / 111 | 29 / 21 / 23 ms | 1,9–2,0 ms |
| 10 | 1000 | 163 / 172 / 165 | 89 / 91 / 92 | 30 / 25 / 25 ms | 3,9–4,2 ms |
| 20 | 1000 | 165 / 164 / 167 | 91 / 84 / 87 | 27 / 23 / 24 ms | 4,9–5,3 ms |

**Critério atendido:** com 1000 projéteis ativos, o 1% low fica entre 84 e 112 FPS. O pior frame
isolado (~20–30 ms) aparece também na arena vazia, sem projéteis: não é causado por eles.

## Issue #18 — horda com IA

### Antes (física de corpo por inimigo)

| Inimigos | Projéteis | FPS médio | 1% low | Pior frame |
|---|---|---|---|---|
| 30 (colisão inimigo-inimigo) | 0 | 17 | 2,5 | 411 ms |
| 200 (colisão só com o mundo) | 0 | 99 | 53 | — |
| 200 (sem `move_and_slide`, perseguição reta, sem IA) | 0 | 129 | 72 | — |

### Gargalos achados (por decomposição, com cronômetro por etapa)

| Etapa (200 inimigos, por tick) | Primeira versão | Corrigida |
|---|---|---|
| Separação por inimigo (lia `global_position` de cada vizinho; amontoado ⇒ O(n²)) | ~25 ms (6 FPS) | 1,5 ms: um passe na `Horde` sobre arrays compactos, no máx. 8 vizinhos, escalonado a cada 2 ticks |
| Decisão (`_think`): busca de vizinhas + linha livre por inimigo | 5–9 ms | 1,5 ms: ponto de mira por célula em cache no `FlowField` (invalidado a cada recálculo) |
| Conversão mundo → célula via `TileMapLayer` | ~1,3 ms | transformação afim derivada uma vez (teste confere com o TileMapLayer em 3000 pontos) |
| Reposicionar inimigos parados (encostados no alvo) | — | não escreve a posição se o movimento é desprezível |
| Remoção da Horda no meio do tick (morte) deslocava índices ⇒ erro por tick | 1% low 27 com 1000 projéteis | saída adiada para o tick seguinte (teste de regressão) |

Também medido e descartado: as `Area2D` (hurtbox + contato) dos 200 inimigos custam dentro do ruído.

### Depois (mesma máquina, 3 execuções por cenário, 12 s, luzes ligadas)

| Inimigos | Projéteis | FPS médio | 1% low | Física média | Pior frame |
|---|---|---|---|---|---|
| 100 | 0 | 146 / 154 / 145 | 72 / 70 / 69 | 6,8–7,3 ms | 18–29 ms |
| 200 | 0 | 105 / 106 / 106 | 56 / 56 / 58 | 10,5–11,1 ms | 22–25 ms |
| 20 | 1000 | 169 / 166 / 169 | 91 / 92 / 92 | 4,4–4,7 ms | 25–31 ms |

**200 inimigos com IA:** FPS médio ~105 (acima de 60); 1% low 56–58 (os 1% piores frames ficam um
pouco abaixo de 60). O caso de 1000 projéteis do #17 não piorou (1% low 84–92 antes, 91–92 agora).

## Issue #21 — fragmentos de XP no chão

`--screen=bench --bench-count=0 --bench-enemies=20 --bench-gems=N --bench-seconds=10`, execuções
intercaladas (a máquina tinha carga externa; compare pares, não valores isolados).

| Fragmentos | FPS médio | 1% low |
|---|---|---|
| 0 | 197 / 187 | 110 / 101 |
| 500 | 176 / 145 | 97 / 80 |

Um fragmento não é um nó: posição, estado e valor ficam em arrays compactos e o desenho é um
único MultiMesh (sem alocação por quadro). 1 em 5 fragmentos do benchmark nasce dentro do raio de
coleta, então atração e coleta também são exercitadas.

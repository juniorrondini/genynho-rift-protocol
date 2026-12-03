# Desempenho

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

## Pendente — horda (Issue #18)

| Inimigos | Projéteis | FPS médio | 1% low | Pior frame |
|---|---|---|---|---|
| 30 | 0 | 17 | 2,5 | 411 ms |
| 30 | 1000 | 159 | 76 | 20 ms |

Com projéteis matando os inimigos, a pilha não se forma; parados sobre o jogador, 30 slimes
derrubam o jogo. A #18 troca a colisão corpo-a-corpo entre inimigos por separação em grade
espacial (meta: 200 inimigos a 60 FPS).

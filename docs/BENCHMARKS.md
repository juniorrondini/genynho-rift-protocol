# Benchmarks (Issue #46)

Gerado por `tools/bench/run_benchmarks.py` em 2026-12-04. Meta: **60 FPS médios** na máquina de
referência com a qualidade adequada a ela.

## Hardware e configuração

- **Máquina:** Intel i5-10500T, Intel UHD Graphics 630 (iGPU), 16 GB RAM, Windows 11 Pro
- **Godot** 4.7.2, renderizador `gl_compatibility`, GPU `Intel(R) UHD Graphics 630`, janela 1600×900 (viewport 1920×1080)
- **Cenário:** arena de combate real (terreno, 130+ props, luzes), jogador invulnerável cercado
  pela horda (inimigos reaparecem ao morrer), **300 projéteis** ativos que atravessam tudo
  (acertos contínuos, pior caso) e **150 fragmentos de XP** no chão; vsync desligado e FPS
  ilimitado, 3 s de aquecimento, 10 s medidos, 3 execuções por cenário.
- **1% low** = FPS do percentil 99 do tempo de frame.

## Resultados

| Qualidade | Inimigos | FPS médio | 1% low | Pior frame | Física | ≥ 60 FPS |
|---|---|---|---|---|---|---|
| Média | 50 | 131 / 134 / 129 | 72 / 74 / 70 | 27 / 36 / 46 ms | 5.1–6.0 ms | sim |
| Média | 100 | 109 / 104 / 104 | 62 / 56 / 53 | 43 / 47 / 49 ms | 6.9–7.8 ms | sim |
| Média | 200 | 66 / 68 / 69 | 38 / 39 / 40 | 40 / 77 / 46 ms | 9.5–9.8 ms | sim |
| Média | 400 | 21 / 22 / 22 | 10 / 10 / 10 | 112 / 138 / 101 ms | 15.4–16.0 ms | **não** |
| Alta | 50 | 117 / 116 / 118 | 56 / 66 / 73 | 29 / 30 / 36 ms | 4.0–5.2 ms | sim |
| Alta | 100 | 108 / 112 / 102 | 67 / 64 / 55 | 37 / 39 / 33 ms | 6.2–7.3 ms | sim |
| Alta | 200 | 70 / 69 / 71 | 47 / 39 / 43 | 38 / 39 / 35 ms | 9.3–9.9 ms | sim |
| Alta | 400 | 22 / 25 / 23 | 10 / 13 / 10 | 114 / 107 / 123 ms | 13.9–15.4 ms | **não** |

## Como reproduzir

```powershell
.venv/Scripts/python tools/bench/run_benchmarks.py --runs 3 --seconds 10
# um cenário isolado:
& $env:GODOT --path . -- --screen=bench --bench-enemies=200 --bench-count=300 --bench-gems=150 --quality=1
```

## Leitura

- **No jogo, a horda tem teto de 140 inimigos vivos** (`max_alive` nas tabelas de ondas da floresta
  e das ruínas). Os cenários de 50, 100 e 200 cobrem o jogo real com folga: **média ≥ 60 FPS** nas
  qualidades Média e Alta, inclusive no pior caso de 200 inimigos com 300 projéteis que atravessam
  tudo. Alta custa pouco a mais que Média nesta máquina: o brilho e as partículas extras pesam menos
  que a horda.
- **1% low**: com 100+ inimigos colados no jogador, o 1% low cai para 40–65 FPS. Os picos vêm de
  rajadas de acertos (300 projéteis atravessando a multidão inteira, cada acerto com número de dano e
  efeito); numa run, a arma não acerta tudo ao mesmo tempo.
- **400 inimigos ficam fora do alcance (≈ 21 FPS)**, o dobro do teto do jogo. O cenário existe para
  achar o limite. Decomposição medida com cronômetro por etapa, por tick de física, com 400 inimigos:

  | Etapa | ms |
  |---|---|
  | IA e movimento dos inimigos (`Enemy._physics_process`) | 6,3 (decisão 2,2 · movimento 2,7 · animação 1,0) |
  | Separação da horda (`Horde._update_separation`) | 2,8–3,5 |
  | Campo de fluxo | 0,02 |
  | Motor de física (≈ 800 áreas de dano e contato se movendo) e o resto | ≈ 8 |

  Abaixo de 60 FPS cada quadro precisa de mais de um tick de física, e o custo se multiplica.

## Otimizações testadas e descartadas

Medidas na mesma máquina, com o mesmo cenário (200 / 400 inimigos):

| Tentativa | Resultado | Decisão |
|---|---|---|
| LOD: inimigos fora da tela (> 1150 px) atualizados a cada 2 ticks com delta × 2, só com 160+ vivos | 55 / 18 FPS (antes 65 / 21) | descartada (pior) |
| Separação parando no 8º vizinho dentro do balde (antes parava só ao fim do balde) | 46 / 17 FPS | descartada: a multidão fica mais densa e cada projétil acerta mais inimigos |

O que já estava no lugar e segura os números acima vem de #17 e #18 (`docs/PERFORMANCE.md`):
- projéteis orientados a dados, com `MultiMesh` e grade espacial;
- horda sem física de corpo, com campo de fluxo, separação em grade e IA escalonada perto/longe;
- luzes num buffer de meia resolução (`LightField`);
- XP em `MultiMesh`.

## Conclusão

Meta da Issue **atingida para o jogo como ele é**: média ≥ 60 FPS em Média e Alta até 200 inimigos
(1,4× o teto de 140). Acima disso, o próximo passo seria tirar as áreas de contato dos inimigos do
motor de física e fazer o contato pela mesma grade dos projéteis. Fica registrado para quando um
bioma pedir hordas maiores.


# Relatório de balanceamento (Issue #45)

Gerado por `python tools/sim/balance.py` a partir de `data/balance/runs.csv` (uma linha por
run simulada). Cada run é o jogo real em modo headless (`tools/sim/run_sim.gd`, 60 passos de
física por segundo de jogo) jogado por um bot simples (`tools/sim/run_bot.gd`): foge da horda,
pega XP quando está calmo, escolhe cartas por uma heurística de jogador comum, vai à arena
quando o Rift abre e luta com o comportamento do playtest do chefe (#29). O bot não usa
eventos do mapa (santuário, terminal, baús selados), então é um jogador mais fraco que a média.

## Metas

- Duração de uma run vencida: **11–14 min** (Rift às 11:00 + luta com o Guardião).
- Taxa de vitória: **novato** 30–55 %, **veterano** 55–80 %, **mestre** 80–100 %.
- Perfis: novato = sem talentos; veterano = 300 fragmentos em talentos (≈ 6–8 runs);
  mestre = 1500 fragmentos.

## Resultados

| Perfil | Runs | Vitória | Meta | Chegou ao chefe | Duração (vitória) | Morte (mediana) | Nível final | Nível no chefe | Luta com o chefe | Abates | Fragmentos/run |
|---|---|---|---|---|---|---|---|---|---|---|---|
| novato | 10 | 50 % ✅ | 30–55 % | 50 % | 11.7 min ✅ | 5.1 min | 14.5 | 19 | 34.2 s | 407.0 | 98.5 |
| veterano | 10 | 70 % ✅ | 55–80 % | 70 % | 11.6 min ✅ | 6.4 min | 19.0 | 19 | 25.8 s | 610.5 | 189.0 |
| mestre | 10 | 100 % ✅ | 80–100 % | 100 % | 11.6 min ✅ | — | 21.0 | 20.0 | 27.8 s | 643.5 | 228.5 |

## Curva de nível (mediana ao fim de cada minuto)

| Perfil | 0′ | 1′ | 2′ | 3′ | 4′ | 5′ | 6′ | 7′ | 8′ | 9′ | 10′ | 11′ | 12′ |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| novato | 1 | 3 | 4.5 | 6 | 7 | 9 | 11 | 12 | 14 | 16 | 17 | 19 | 18 |
| veterano | 1 | 3 | 4.5 | 6 | 7.5 | 9 | 11 | 13 | 15 | 16 | 18 | 19 | 19 |
| mestre | 1 | 3 | 5 | 6 | 8 | 9 | 11 | 13 | 15 | 17 | 19 | 20 | — |

## Economia

- Fragmentos por run do novato (mediana, já com a regra de derrota): **98.5**.
- Runs até o perfil veterano (300 investidos): **≈ 3.0**; até o mestre (1500): **≈ 8** (fragmentos do veterano por run).

## Ajustes desta rodada

**Linha de base** (mesmas seeds 1–10, antes dos ajustes):

| Perfil | Vitórias | Chegou ao chefe | Run vencida (mediana) | Morte (mediana) |
|---|---|---|---|---|
| novato | 0 % | 0 % | — | 6,7 min |
| veterano | 40 % | 40 % | 10,9 min | 25,0 min* |
| mestre | 30 % | 30 % | 10,8 min | 25,0 min* |

\* 25 min = limite de segurança do simulador: nessas seeds o bot não achava caminho até a arena
(o centro dela cai numa célula ocupada) e ficava sobrevivendo até o limite. Era defeito do bot, não
do jogo: as runs que chegaram ao chefe venceram todas.

**Diagnóstico**

1. **Novato morria aos ~4 min** (nível 5–8): exatamente quando o primeiro elite aparecia
   (`elite_start` 240 s, vida ×6, dano ×1,5). Nenhum novato passava dos 14 min.
2. **Runs vencidas curtas demais** (10,8 min, meta 11–14): o Rift abria às 10:00 e mestre e
   veterano derrubavam o Guardião em 25–60 s.
3. **Bot preso a caminho da arena** em 6 de 10 seeds (ver acima).

**Ajustes**

| Dado | Antes | Depois | Por quê |
|---|---|---|---|
| `forest_waves.elite_start` | 240 s | 300 s | o novato chega ao 1º elite com 2–3 níveis a mais |
| `forest_waves.elite_health_mult` | 6,0 | 5,0 | elite ainda é o "mini-chefe" da onda, sem travar a run |
| `forest_waves.elite_damage_mult` | 1,5 | 1,25 | o golpe do elite tirava ~1/3 da vida do novato |
| `forest_waves.budget_growth` | 9,0 | 8,0 | pressão do meio da run um pouco menor (curva de nível mais estável) |
| `GameState.BOSS_TIME` | 600 s | 660 s | runs vencidas dentro de 11–14 min |
| `tools/sim/run_bot.gd` | — | célula livre mais próxima do alvo + destravamento | o bot chega à arena em todas as seeds |

**Resultado:** os três perfis dentro das metas (tabela acima). Mestre vence sempre, veterano em
~70 %, novato em ~50 % — a árvore de talentos é sentida (novato morre no meio da run nas seeds
mais duras). Próximo ajuste fino, se a telemetria real mostrar runs curtas: vida do Guardião.

## Ruínas Digitais (Issue #49)

Mesma simulação (`tools/sim/run_sim.gd --biome=ruins`), seeds 1–6 por perfil, com as variantes
mais fortes (vida ×1,35, dano ×1,15) e a anomalia:

| Perfil | Vitórias | Chegou ao chefe | Tempo das vitórias |
|---|---|---|---|
| novato | 1/6 (17 %) | 1/6 | 11,9 min |
| veterano | 4/6 (67 %) | 4/6 | 11,6–12,3 min |
| mestre | 5/6 (83 %) | 5/6 | 11,4–12,4 min |

O bioma 2 fica mais difícil que a floresta (50 / 70 / 100 %) sem bloquear quem já venceu o
bioma 1: veterano e mestre, os perfis de quem libera as ruínas, vencem na maioria das runs.
Duas derrotas (veterano seed 2, mestre seed 3) acontecem tarde e em nível baixo: o bot ficou
preso no labirinto de colunas e não coletou XP. É limitação do bot, não do jogo.

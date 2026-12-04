# Game Design Document — Genynho: Rift Protocol

Versão do documento: 0.1 · Status: **vivo** (atualizar a cada milestone)

## 1. Visão

Action roguelite isométrico 2.5D, single-player e offline. O jogador controla o **Genynho**,
guardião tecnológico do universo digital da Genesys, em incursões curtas (15–25 min) por
dimensões procedurais corrompidas pelo **Rift**. Combate por posicionamento + construção de
build durante a run; especialização permanente entre runs.

**Fantasia central:** "sou pequeno, mas cada run me transforma numa tempestade de luz que
purifica a corrupção".

**Pilares**

1. **Combate legível e responsivo** — movimento sempre no controle do jogador, telegraphs
   claros, impacto (hit stop, flash, partículas, som).
2. **Builds que mudam a forma de jogar** — sinergias e evoluções alteram mecânicas, não só números.
3. **Toda run é diferente** — mapas procedurais com curadoria, eventos e escolhas.
4. **Progressão de possibilidades** — a meta desbloqueia opções, não trivializa o jogo.

## 2. História e universo

The Rift, uma anomalia, corrompe os mundos conectados ao Núcleo Genesys, transformando
criaturas, máquinas e paisagens em ameaças. O Genynho atravessa portais dimensionais,
derrota criaturas corrompidas, coleta energia e restaura os **núcleos de estabilidade**
de cada mundo. Ao cair, seu padrão de consciência retorna ao Núcleo Genesys, levando
**Fragmentos de Núcleo** e o conhecimento acumulado.

Tom: fantasia tecnológica luminosa sobre um fundo misterioso; humor leve vindo da
personalidade do Genynho; nunca propaganda corporativa.

## 3. Loop principal

```
HUB (Núcleo Genesys) → escolher personagem / build inicial → Portal
  → Mapa procedural: explorar, lutar, coletar XP → Level up (3 escolhas)
  → Eventos, baús, elites → Arena do chefe
  → Vitória ou morte → Resumo da run → Fragmentos de Núcleo
  → Árvore de talentos / desbloqueios → nova run
```

### 3.1 Estrutura da run (vertical slice)

| Fase | Tempo-alvo | Conteúdo |
|---|---|---|
| Entrada | 0:00 | Spawn seguro, 1 arma (Pulso Genesys) |
| Exploração | 0:00 – 11:00 | Salas/clareiras conectadas, ondas crescentes, 2–3 eventos, baús |
| Elites | a partir de 4:00 | 1 elite por zona, recompensa garantida |
| Desestabilização | 11:00+ | O Rift abre a arena do chefe (portal marcado no minimapa) |
| Chefe | ~12:00 | Guardião do Núcleo Corrompido, 3 fases |

## 4. Personagem — Genynho

| Atributo | Base |
|---|---|
| Vida | 100 |
| Escudo | 0 (talentos/itens) |
| Velocidade | 260 px/s |
| Dash | 1 carga, 180 px, 0,18 s de i-frames, recarga 1,2 s |
| Raio de coleta | 90 px |
| Arma inicial | **Pulso Genesys** |
| Habilidade única | **Sobrecarga** — próxima ativação de arma dispara com +100 % de projéteis (recarga 12 s) |

Animações: idle, walk, run, dash, attack, cast (especial), hurt, death, victory — 8 direções.

## 5. Combate

- **Movimento:** 8 direções (WASD/stick esquerdo), velocidade constante com aceleração curta (0,06 s).
- **Mira:** mouse (teclado+mouse) ou stick direito; **auto-mira opcional** (alvo mais próximo).
- **Ataque básico:** ação primária = arma principal. Armas secundárias disparam automaticamente em cooldown (estilo survivor), para equilibrar foco em movimento.
- **Dash:** espaço / botão A — i-frames, atravessa projéteis, não atravessa paredes.
- **Dano:** `dano = base × (1 + Σ%aumentos) × multiplicadores × (crítico ? critMult : 1) × (1 − resistênciaAlvo)`.
- **Status:** Queimadura (DoT), Choque (dano extra recebido +15 %), Congelamento (lentidão 40 %), Corrupção (DoT que se espalha ao morrer), Purificação (marca: +dano do Genynho).
- **Feedback:** hit flash 60 ms, hit stop 30–60 ms (escala com dano), números flutuantes, knockback por massa, partículas e SFX por tipo de dano, screen shake configurável (0–100 %).
- **Telegraphs inimigos:** decal no chão que preenche até o impacto (≥ 0,5 s para ataques fortes).

## 6. Armas e habilidades (conjunto inicial)

| Arma | Tipo | Comportamento | Escala com |
|---|---|---|---|
| **Pulso Genesys** (inicial) | Energia | Projétil azul na direção da mira | projéteis, penetração, velocidade |
| Orbes Orbitais | Energia | 2+ orbes giram ao redor | área, duração, quantidade |
| Raios Encadeados | Elétrico | Raio salta entre N inimigos, aplica Choque | ricochete, crítico |
| Lâmina de Plasma | Físico/Fogo | Arco corpo a corpo na frente, Queimadura | área, dano |
| Mina de Energia | Energia | Deixa minas atrás do jogador | cooldown, área |
| Drones Guardiões | Tecnologia | Drones atiram no inimigo mais próximo | quantidade, cadência |
| Campo Magnético | Elétrico | Aura de dano + atração de XP | área |
| Vórtice Dimensional | Rift | Puxa inimigos para um ponto | duração, área |

Cada arma: dano base, cooldown, alcance, velocidade, tipo, VFX, ícone, **5 níveis** e 1+ evolução.

### 6.1 Evoluções (sinergias)

| Evolução | Requisitos | Efeito |
|---|---|---|
| **Tempestade de Íons** | Pulso Genesys Nv5 + Sobrecarga Energética + Fragmentação | Projéteis explodem em 6 estilhaços elétricos que encadeiam |
| **Coroa Solar** | Orbes Orbitais Nv5 + Núcleo Térmico | Orbes deixam rastro de fogo e crescem com cada abate |
| **Rede Neural** | Raios Encadeados Nv5 + Drones Guardiões | Drones viram nós: raios saltam entre drones e inimigos |
| **Singularidade** | Vórtice Dimensional Nv5 + Campo Magnético | Vórtice colapsa e explode com dano proporcional aos inimigos puxados |

## 7. Progressão na run

- Inimigos derrubam **fragmentos de XP** (pequeno 1, médio 5, grande 25; fundem-se quando há muitos no chão para performance).
- Curva: `xp_para_nivel(n) = round(5 + 6·n^1.35)` (configurável em `data/`).
- Level up pausa e oferece **3 opções** ponderadas por raridade (Comum 55 %, Incomum 25 %, Raro 13 %, Épico 6 %, Lendário 1 %; Sorte desloca os pesos).
- Regras de elegibilidade: não oferece armas com slots cheios, nem passivas no máximo, nem melhoria sem efeito na build (ex.: penetração sem arma de projétil). Prioriza peças que completam evoluções.
- Reroll e banir: desbloqueados via metaprogressão.
- Slots: 4 armas, 4 passivas (expansível pela meta).

## 8. Inimigos

| Inimigo | Arquétipo | Comportamento | Bioma |
|---|---|---|---|
| **Slime Corrompido** | Perseguidor | Persegue; divide-se em 2 mini ao morrer | Floresta |
| **Besouro de Silício** | Tanque | Lento, carapaça (−50 % dano frontal), investida telegrafada | Floresta |
| **Drone Infectado** | À distância | Mantém distância, dispara orbe magenta | Floresta |
| Aranha Energética | Rápido | Saltos curtos, ataca em grupo | Floresta / Cavernas |
| Cristal Parasita | Invocador | Imóvel, invoca slimes, cura aliados próximos | Floresta |
| Golem de Fragmentos | Tanque/explosivo | Explode em estilhaços ao morrer | Ruínas |
| Sentinela Quebrada | Atirador | Laser telegrafado em linha | Ruínas |
| Predador Dimensional | Elite caçador | Teleporta, ataque em área | Núcleo |

Elites: variante com afixo (Blindado, Veloz, Vampírico, Explosivo, Rift-tocado), aura e barra de vida própria.

**Dificuldade progressiva:** orçamento de ameaça por minuto (`budget(t)`) gasto em composições de grupos (não só vida extra); novos comportamentos entram por tempo/zona; elites a partir de 4 min.

**IA:** máquina de estados (Idle → Chase → Windup → Attack → Recover → Stunned → Dead) com atualização escalonada (LOD de IA por distância); flow field compartilhado para multidões + A* (`AStarGrid2D`) para elites/chefe.

## 9. Chefe — Guardião do Núcleo Corrompido

Antiga máquina protetora tomada pela corrupção: armadura tecnológica, cristais energéticos
cravados, núcleo instável exposto.

| Fase | Vida | Padrões |
|---|---|---|
| 1 — Protocolo | 100–65 % | Pisão (anel telegrafado), Varredura de laser (cone), invoca 3 Drones |
| 2 — Rachadura | 65–30 % | Cristais caem do teto (círculos), Investida em linha, laser duplo |
| 3 — Colapso | 30–0 % | Núcleo exposto (fraqueza: +50 % dano), arena encolhe com corrupção, combos |

Recompensa: 1 **Núcleo de Estabilidade** (desbloqueio), 40–80 Fragmentos de Núcleo, conquista.

## 10. Metaprogressão

- **Moeda permanente:** Fragmentos de Núcleo (coletados na run; 100 % na vitória, 60 % na morte — conversão definida no fim da run, **uma única vez** por `run_id`).
- **Árvore de talentos** (7 ramos: Ofensiva, Defensiva, Mobilidade, Energia, Tecnologia,
  Exploração, Purificação), radial, centrada no Núcleo. Vertical slice: ~24 talentos funcionais.
  Planejamento para 100+. Nós: menores (+stats pequenos), notáveis (mudam mecânica),
  chave (keystones com trade-off).
- **Redistribuição:** gratuita no HUB fora de run (custo zero, incentiva experimentação).
- **Desbloqueios:** armas, personagens, biomas, slots, reroll/banir, desafios (Heat-like "Protocolos de Risco").

## 11. HUB — Núcleo Genesys

Plataforma isométrica flutuante com: Portal dimensional, Terminal de Talentos, Arsenal,
Seleção de personagem, Bestiário, Registro (conquistas, histórico, estatísticas), Área de
treinamento (bonecos), Seletor de dificuldade. Evolui visualmente (cristais restaurados,
máquinas ligadas) conforme núcleos são restaurados.

## 12. Geração procedural

Pipeline híbrido (por bioma):

1. **Grafo de zonas** (spawn → zonas de combate → eventos/segredo → arena do chefe) com caminho principal + ramos opcionais.
2. **Layout** por BSP para posicionar zonas + **templates modulares** curados (clareiras, ruínas, arena).
3. **Corredores** por random walk largo entre zonas conectadas.
4. **Autômato celular** para bordas orgânicas da floresta; **ruído** para variação de terreno/decoração.
5. **Autotiling** para transições (musgo ↔ terra ↔ corrupção).
6. **Validação** por flood fill: tudo obrigatório alcançável, spawn seguro (raio livre), arena do chefe acessível, densidade de inimigos balanceada.
7. **Seed** reproduzível (exibida na tela de pausa, compartilhável).

Testes automatizados geram centenas de seeds e falham se qualquer regra for violada.

## 13. Biomas

1. **Floresta Corrompida** (vertical slice) — clareiras orgânicas, árvores antigas, fungos luminosos, cristais, poças de corrupção.
2. Ruínas Digitais · 3. Deserto de Silício · 4. Cavernas de Energia · 5. Núcleo da Corrupção (planejados; ver `ART_DIRECTION.md §4.3`).

## 14. UI/UX

Telas: menu principal, seleção de personagem, HUB, HUD, level up, inventário, árvore de
talentos, pausa, configurações, bestiário, seleção de bioma, vitória, derrota, resumo da
run, estatísticas. HUD: vida, escudo, nível, XP, habilidades + cooldowns, tempo, abates,
recursos, minimapa, objetivo. Entrada: teclado+mouse e controle (Godot InputMap). Texto via
`TranslationServer` (pt_BR inicial, chaves prontas para en/es).

## 15. Áudio

Barramentos: Master → Music, SFX, UI, Ambience. Todo áudio gerado proceduralmente (síntese
própria em `tools/audio/`) ou com licença CC0 registrada em `docs/ASSET_LICENSES.md`.

## 16. Save

JSON versionado em `user://save/profile.json`, escrita atômica (tmp + rename), backup
rotativo, validação de schema, migrações por versão. Recompensa de run aplicada uma única
vez por `run_id` (idempotente).

## 17. Métricas de sucesso da vertical slice

- Ciclo completo HUB → run → chefe/morte → talentos → nova run sem intervenção manual.
- 60 FPS com 200 inimigos na máquina de referência (Intel UHD 630) em qualidade "Baixa"; meta de 300+ em "Média" a medir.
- 500 seeds geradas sem falha de validação.

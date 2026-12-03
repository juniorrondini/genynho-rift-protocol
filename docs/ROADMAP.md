# Roadmap

Cada milestone existe no GitHub com as Issues correspondentes. Números `#n` = Issues.

| Milestone | Objetivo | Critério de saída |
|---|---|---|
| **v0.1 — Fundação técnica e artística** | Repositório, Skills, docs, direção de arte, pipeline de assets, Genynho renderizado, tileset da Floresta, cena de referência, arquitetura base | Cena de referência aprovada por screenshot; pipeline reproduzível em 1 comando; testes rodando em CI |
| **v0.2 — Vertical slice jogável** | Movimento, câmera, combate básico, 3 inimigos, XP, level up, chefe simplificado, fim de run | Ciclo HUB → run → fim → HUB jogável |
| **v0.3 — Combate e progressão** | Atributos, armas, habilidades, sinergias, elites, chefe completo, feedback completo | 3 armas + 1 evolução + chefe de 3 fases |
| **v0.4 — Geração procedural** | Gerador híbrido com seeds, validação de 500 seeds, eventos e baús | Testes de seeds verdes em CI |
| **v0.5 — Metaprogressão** | Economia, save versionado, árvore de talentos, HUB completo | Save/migração testados; 24 talentos funcionais |
| **v0.6 — Conteúdo e variedade** | Mais armas, inimigos, eventos; bioma 2 | 2 biomas jogáveis |
| **v0.7 — Polimento** | Áudio, VFX, balanceamento, controles, otimização, revisão visual | 60 FPS medidos na máquina de referência |
| **v1.0 — Primeira versão completa** | 5 biomas, chefes, 100+ talentos, build Windows assinada em Release | Release no GitHub |

## Ordem de execução (dependências principais)

```
#1 Infra → #2 Skills → #3 GDD → #4 Arte → #7 Pipeline → #5/#6 Genynho
   → #8 Arquitetura → #9 Iso/profundidade → #10 Movimento/câmera
   → #11/#12 Tileset e objetos → #13 Cena de referência  (fim v0.1)
   → #16 Combate → #17 Projéteis → #18/#19 Inimigos → #20 Spawn
   → #21 XP → #22 Level up → #31 Runs → #29 Chefe → (v0.2)
```

# Checklist de QA — v1.0.0 (Issue #50)

Executado em 2026-12-04 na `main` com as mudanças da release, no Windows 11 da máquina de
referência (i5-10500T, Intel UHD 630). Cada item traz a evidência do que foi rodado. Nenhum item
foi marcado sem execução.

## Automação

- [x] **Suíte completa:** 245 aprovados, 0 falhas.
  - Comando: `Godot --headless -s res://tests/run_tests.gd`.
  - Cobertura:
    - isometria, movimento e câmera;
    - combate, projéteis, IA e horda;
    - XP, level up e armas;
    - evoluções e passivas;
    - elites, eventos, chefe e run;
    - save v2 com backup e migração, economia e talentos;
    - HUB, menus, configurações, controle e áudio;
    - biomas, balanceamento e benchmarks;
    - 500 seeds de mapa.
- [x] **Manifesto de assets:** `tools/validate_assets.py` verificou 2714 referências, com 0 erros.
- [x] **Auditoria de arte:** `tools/art/audit_art.py` com 156 itens, 0 fora do padrão
  (`docs/ART_AUDIT.md`).
- [x] **CI da `main`:** `tests` e `assets` verdes em todos os PRs mesclados (#81–#85).

## Run completa, do início ao chefe

Bot de playtest (`tools/sim/run_sim.gd`), seed 1, perfil recém-criado:

| Bioma | Perfil | Resultado | Duração | Nível | Abates | Elites | Chefe |
|---|---|---|---|---|---|---|---|
| Floresta Corrompida | mestre | vitória | 11,6 min | 20 | 634 | 5 | 3 fases, derrotado em 21 s |
| Ruínas Digitais | veterano | vitória | 11,5 min | 22 | 702 | 5 | 3 fases, derrotado em 28 s |

Cada run passou pelos seguintes pontos:
- level up: 24 escolhas na floresta e 24 nas ruínas, com duas evoluções formadas na floresta;
- elites;
- arena do chefe;
- crédito de Fragmentos: 261 e 244.

Balanceamento com 36 runs nos dois biomas: `docs/BALANCE_REPORT.md`.

## Builds (máquina limpa)

- [x] **Export Windows e Linux:** workflow `release`, run 47408570826. O `.exe` tem 238 MB e o
  Linux 202 MB, com o pck embutido.
- [x] **Linux:** o executável roda sozinho numa pasta vazia, sem Godot nem projeto, e sai sem
  erros de script ou recurso.
- [x] **Windows:** o `.exe` roda num runner Windows limpo, com exit code 0 e log sem erros.
- [x] **Versão:** o menu mostra `v1.0.0`, lida de `application/config/version`.

## Desempenho

- [x] Benchmarks (#46, `docs/BENCHMARKS.md`): média ≥ 60 FPS até 200 inimigos em Média/Alta, na
  iGPU de referência.

## Conteúdo e apresentação

- [x] **Screenshots de marketing** capturados do jogo real em 1920×1080 (`docs/marketing/`):
  - menu;
  - HUB Núcleo Genesys;
  - Floresta Corrompida em combate;
  - Ruínas Digitais com elite e anomalia;
  - luta com o Guardião.
- [x] **Textos:** pt_BR via `data/i18n/strings.csv`. A tela de fim, as placas de elite e o
  portal usam as chaves do bioma 2.
- [x] **Licenças:** `docs/ASSET_LICENSES.md` vai junto em cada zip.

## Problemas conhecidos (não bloqueiam a release)

- Com 400 inimigos simultâneos, a média cai para ~22 FPS. As ondas do jogo não chegam a esse
  número.
- O bot de playtest às vezes fica preso no labirinto de colunas das ruínas (2 de 18 runs). É
  limitação do bot, não do jogo.
- O `.exe` usa o ícone padrão do Godot (`modify_resources=false`; editar recursos exigiria o
  rcedit no CI).
- Ao sair, o Godot avisa sobre recursos ainda em uso (`resources still in use at exit`). É um
  aviso de encerramento, sem efeito no jogo.

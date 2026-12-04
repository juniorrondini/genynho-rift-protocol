# Estado do projeto

_Última atualização: 2026-12-04_

## Resumo

| Item | Estado |
|---|---|
| Fase | **v1.0 lançada**: backlog #1–#50 concluído |
| Versão | **v1.1.0** lançada em 2026-12-04 (abertura cinemática); v1.0.0 no mesmo dia |
| Repositório | `juniorrondini/genynho-rift-protocol` (público desde 2026-12-04, autorizado pelo dono) |
| CI | GitHub Actions `ci` — testes Godot headless + validação de assets; `main` protegida (checks `tests` e `assets` obrigatórios, também para admins) |

## Ambiente

| Ferramenta | Local (fora do repo) |
|---|---|
| Godot 4.7.2-stable | `D:\GAME BONITO\_toolchain\godot\Godot_v4.7.2-stable_win64_console.exe` |
| Blender 5.2.5 LTS | `D:\GAME BONITO\_toolchain\blender-5.2.5-windows-x64\blender.exe` |
| Python 3.14 + Pillow | sistema |

Máquina de referência: Intel i5-10500T, Intel UHD 630 (iGPU), 16 GB RAM, Windows 11.
Checksums oficiais verificados no download (SHA-512 Godot, SHA-256 Blender).

## Decisões técnicas

1. **Godot 4.7 + GDScript tipado**, renderer **Compatibility** (roda na iGPU).
2. **Arte por pré-render 3D procedural no Blender** (headless/Python) em vez de SDXL/ComfyUI —
   a iGPU não roda difusão de forma viável, e o mascote original já é um render 3D. Garante
   8 direções e animações consistentes. Detalhes: `docs/ART_DIRECTION.md §9`, `docs/SKILLS_USAGE.md`.
3. Referência visual oficial do Genynho: `D:\genesys-website\src\assets\experience\genesys-mascot-960.webp`
   (somente leitura; cópia de referência em `docs/reference/`).
4. Runner de testes próprio (`tests/run_tests.gd`), sem addons.
5. Backlog como dados (`tools/github/backlog.py`) sincronizado por `tools/github/sync_backlog.py`.

## Concluído

- #1 Infraestrutura · #2 Skills (auditadas, validadas) · #3 GDD · #44 Runner de testes + CI
- Fase 1 (PR #52, merge em `main`):
  - #4 Direção de arte travada e validada na cena de referência
  - #5/#6 Genynho de **corpo inteiro** (decisão do usuário em 2026-12-03, referência de corpo do
    mascote): 9 animações × 8 direções, retrato, turnaround, prancha de expressões
  - #7 Pipeline de arte determinístico (`tools/build_assets.py`, 2 execuções ⇒ hashes idênticos)
  - #9 Isometria + Y-sort (cena de oclusão) · #10 Movimento + CameraRig (zoom, look-ahead, limites)
  - #11 Terreno: terra, pedra, musgo, corrupção, transições Wang · #12 17 props
  - #13 Cena de referência (`docs/REFERENCE_SCENE.md`)
- #8 Arquitetura orientada a dados e eventos (PR #53)
- #16 Combate com feedback visual e sonoro (PR #54)
- #17 Projéteis orientados a dados + iluminação em buffer único (PR #55)
- #18 IA dos inimigos: FSM por arquétipo, telegraphs, flow field, horda (PR #56)
- #19 Besouro de Silício e Drone Infectado, windup no Slime (PR #57)
- #21 XP e coleta: fragmentos, curva de nível, level up (PR #58)
- #20 Spawn e dificuldade: orçamento de ameaça, grupos, elites (PR #59)
- #14 Mapa procedural por seed (PR #60) · #15 validação de mapas, 500 seeds (PR #61)
- #24 Armas: Pulso, Orbes Orbitais, Raios Encadeados, 5 níveis cada, inventário de 4 (PR #62)
- #22 Level up com cartas: 5 raridades, elegibilidade, pesos, rerolar (PR #63)
- #31 Ciclo da run · #39 telas de vitória/derrota (falta o retorno ao HUB, que depende do #36)
- #28 Framework de chefes · #29 Guardião do Núcleo Corrompido (3 fases, 7 padrões, recompensa
  exclusiva). Playtest automatizado, 6 seeds por build: inicial 0/6, média (build inicial +
  melhorias) 5/6 com 6–72 de vida restante, forte 6/6 em 30–38 s.
- #33 Save v2 (esquema validado, recuperação pelo backup, migração v1→v2, histórico e estatísticas)
  · #32 Economia: carteira com ledger auditável, sem duplicação
- #23 Atributos (StatBlock) · #34 Árvore de talentos (sistema)
- #36 HUB Núcleo Genesys · #39 retorno ao HUB · #35 Terminal de Talentos (árvore radial com pan/zoom)
- #27 Elites com 5 afixos, placa com nome/ícones/vida e baú selado garantido (baús de 4 raridades)
- #30 Eventos: santuário, fenda instável, terminal antigo, baú selado; distribuição balanceada pela seed
- #37 Menu principal, seleção de personagem (futuros bloqueados) e configurações; navegação por controle
- #38 HUD com escudo, recargas, recursos e objetivo; minimapa com névoa e marcadores; legível em 720p
- #25 Sobrecarga (ativa, Q) com recarga no HUD; 6 passivas no level up com efeito medido nos testes
- #26 Quatro evoluções (Tempestade de Íons, Coroa Solar, Rede Neural, Singularidade) por receita
- #40 Configurações em abas (qualidade, resolução, auto-mira, remapeamento), também na pausa
- #41 Controle físico: mira no analógico direito (twin-stick), avisos com botões, ciclo todo no controle
- #42 Áudio: 4 barramentos, 20 SFX e 3 músicas + ambiente sintetizados, música por tela/bioma
- #43 Iluminação por bioma, brilho e faíscas pela qualidade, dissolução dos inimigos
- #45 Balanceamento por simulação (30 runs: novato 50 %, veterano 70 %, mestre 100 %; 11,6 min),
  telemetria local opcional
- #47 Builds Windows/Linux automatizadas (`.github/workflows/release.yml`), com smoke test em runners limpos
- #48 Auditoria de arte (`docs/ART_AUDIT.md`, `tools/art/audit_art.py`): 156 itens, 0 fora do padrão
- #46 Benchmarks de estresse (`docs/BENCHMARKS.md`): ≥ 60 FPS médios até 200 inimigos em Média/Alta
- #49 Bioma 2 Ruínas Digitais jogável: tileset, 17 objetos, 3 inimigos e chefe variantes, música,
  anomalia (XP ×1,5 com dano), escolha do destino no portal após vencer a floresta

## Em andamento

- #87 Cinemática de abertura (Blender, modelos do jogo) e menu com céu animado — release v1.1.0
- #50 Release v1.0.0 publicada (builds Windows/Linux, notas, QA). Próximo ciclo: biomas 3–5, personagens.

## Próximos passos

1. Loop meta fechado: HUB → run → vitória/derrota → HUB, com talentos comprados no terminal.
2. Planejar a v1.2 (biomas 3–5, novos personagens).

## Pendências do ambiente

- `C:\tools\art\_work\portrait` (renders antigos do retrato): criada por engano por um caminho
  relativo no Blender (corrigido em `render_to`). A remoção automática foi bloqueada pela
  verificação de segurança; pode ser apagada manualmente.

## Bloqueios

Nenhum. Limitação conhecida: sem GPU dedicada (sem difusão local).

## Comandos

```powershell
. tools/env.ps1
& $env:GODOT --headless --path . --import                         # importar recursos
& $env:GODOT --headless --path . -s res://tests/run_tests.gd      # testes
& $env:GODOT --path .                                             # jogar
python -X utf8 tools/github/sync_backlog.py                       # sincronizar backlog
python -X utf8 tools/validate_assets.py                           # validar assets
```

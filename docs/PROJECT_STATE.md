# Estado do projeto

_Última atualização: 2026-12-03_

## Resumo

| Item | Estado |
|---|---|
| Fase | **FASE 1 — Identidade visual** (Fase 0 concluída) |
| Milestone ativo | v0.1 — Fundação técnica e artística |
| Repositório | `juniorrondini/genynho-rift-protocol` (privado) |
| CI | GitHub Actions `ci` — testes Godot headless + validação de assets |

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
- Fase 1 (PR da branch `feat/7-genynho-art-pipeline`):
  - #4 Direção de arte travada e validada na cena de referência
  - #5/#6 Genynho de **corpo inteiro** (decisão do usuário em 2026-12-03, referência de corpo do
    mascote): 9 animações × 8 direções, retrato, turnaround, prancha de expressões
  - #7 Pipeline de arte determinístico (`tools/build_assets.py`, 2 execuções ⇒ hashes idênticos)
  - #9 Isometria + Y-sort (cena de oclusão) · #10 Movimento + CameraRig (zoom, look-ahead, limites)
  - #11 Terreno: terra, pedra, musgo, corrupção, transições Wang · #12 17 props
  - #13 Cena de referência (`docs/REFERENCE_SCENE.md`)

## Em andamento (branches empilhadas, worktree `D:\GAME BONITO\wt-8`)

- `feat/8-architecture` (#8): autoloads GameState/Settings/SaveService, Resources de definição,
  componentes Health/Hitbox/Hurtbox, cena Main + SceneRouter. Commit `2664682`, 31 testes.
- `feat/16-combat` (sobre a #8): pipeline de dano, projétil Pulso com pool, inimigo base,
  feedback (números, hit stop, screen shake), arena de combate. Commit `60d456b`, 41 testes.
  Falta: playtest visual com o Genynho novo, benchmark de 1000 projéteis (#17).
- Ordem de merge: este PR (#7 e cia.) → #8 → #16 (rebase `--onto main` após cada squash).

## Próximos passos

1. Merge deste PR; rebase de `feat/8-architecture` e `feat/16-combat`.
2. #17 benchmark e projéteis inimigos · #18 IA por estados + separação de horda · #21 XP.
3. #14 Geração procedural do mapa (substitui a montagem fixa da cena de referência).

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

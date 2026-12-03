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

- #1 Infraestrutura · #2 Skills (auditadas, validadas) · #3 GDD
- #4 Direção de arte: documento travado (falta a prancha de 3 assets de teste, em #13)
- #44 Runner de testes + CI (base; cresce com cada sistema)

## Próximos passos

1. #7 Pipeline Blender → cutout → atlas (`tools/art/`).
2. #5 Concept/turnaround do Genynho → #6 animações 8 direções.
3. #11 Tileset Floresta Corrompida · #12 Props.
4. #8/#9/#10 Arquitetura, isometria, movimento.
5. #13 Cena de referência (fecha v0.1).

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

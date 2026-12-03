# Genynho: Rift Protocol

Action roguelite isométrico 2.5D em Godot 4. O Genynho, guardião tecnológico do universo
Genesys, atravessa dimensões procedurais corrompidas pelo Rift, constrói builds com
sinergias e evolui permanentemente entre as runs.

> **Repositório privado.** O mascote Genynho e a identidade visual Genesys são propriedade da
> Genesys e não podem ser redistribuídos.

## Status

Fase atual e próximos passos: [`docs/PROJECT_STATE.md`](docs/PROJECT_STATE.md).

## Requisitos

| Ferramenta | Versão | Uso |
|---|---|---|
| Godot | 4.7.2-stable (padrão, sem .NET) | engine |
| Blender | 5.2.5 LTS | pipeline de pré-render de sprites (headless) |
| Python | 3.11+ com Pillow e NumPy | processamento de assets e ferramentas |

Os binários ficam fora do repositório. Configure os caminhos em `tools/env.ps1`
(copie de `tools/env.example.ps1`).

## Comandos

```powershell
# rodar o jogo
& $env:GODOT --path .

# testes (unitários + validação de centenas de seeds)
& $env:GODOT --headless --path . -s res://tests/run_tests.gd

# reconstruir todos os assets (Blender → cutout → atlas)
python tools/build_assets.py
```

## Documentação

- [Game Design Document](docs/GDD.md)
- [Direção de Arte](docs/ART_DIRECTION.md)
- [Arquitetura técnica](docs/TECHNICAL.md)
- [Roadmap](docs/ROADMAP.md)
- [Uso das Skills](docs/SKILLS_USAGE.md)
- [Licenças de assets](docs/ASSET_LICENSES.md)
- [Estado do projeto](docs/PROJECT_STATE.md)

## Fluxo de trabalho

Branch por Issue (`feat/<n>-slug`, `fix/<n>-slug`), Conventional Commits, PR vinculado com
`Closes #n`. Issues só são fechadas após implementação **e** validação (testes + screenshot
quando visual).

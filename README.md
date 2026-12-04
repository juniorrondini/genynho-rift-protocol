# Genynho: Rift Protocol

Action roguelite isométrico 2.5D em Godot 4. O Genynho, guardião tecnológico do universo
Genesys, atravessa dimensões procedurais corrompidas pelo Rift, constrói builds com
sinergias e evolui permanentemente entre as runs.

> O repositório é público com autorização do dono. O mascote Genynho e a identidade visual
> Genesys são propriedade da Genesys: não podem ser redistribuídos nem usados fora deste projeto.

## Jogar

Baixe o zip do seu sistema na página de
[Releases](https://github.com/juniorrondini/genynho-rift-protocol/releases):
`GenynhoRiftProtocol-<versão>-windows-x86_64.zip` ou `-linux-x86_64.zip`.

1. Extraia o zip.
2. Rode `GenynhoRiftProtocol.exe`. No Linux, rode `GenynhoRiftProtocol.x86_64`.

Não há instalador. O executável já traz os dados do jogo, e o save fica na pasta de usuário do
Godot. Para conferir o download, use o `SHA256SUMS.txt` da release.

Controles: WASD ou setas movem, Espaço faz o dash, Q usa a habilidade, E interage e Esc pausa.
O ataque é automático.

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

# builds locais (precisa dos export templates 4.7.2)
& $env:GODOT --headless --path . --export-release "Windows Desktop" build/windows/GenynhoRiftProtocol.exe
```

Release: crie e envie uma tag `vX.Y.Z`. O workflow `release` então:
- roda os testes;
- exporta Windows e Linux;
- roda os dois executáveis em máquinas limpas;
- publica a release com os zips, usando as notas de `docs/releases/vX.Y.Z.md`.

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

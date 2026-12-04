# CLAUDE.md — instruções para sessões do Claude Code

Antes de qualquer trabalho, leia `docs/PROJECT_STATE.md` (estado, decisões, próximos passos).

## Projeto

Genynho: Rift Protocol — action roguelite isométrico 2.5D, Godot 4.7 + GDScript tipado.
GitHub: `juniorrondini/genynho-rift-protocol` (público desde 2026-12-04, com autorização do dono, inclusive do mascote). Issues e milestones são a fonte da verdade do backlog.

## Regras inegociáveis

- **Arte:** nunca entregar primitivas geométricas, emojis ou fundos visíveis como arte final.
  Formas simples só para colisão/debug. Todo asset segue `docs/ART_DIRECTION.md`.
- **Skills:** `.claude/skills/` (repo `0xheycat/isometric-game-skills`, MIT). Comece pela
  `using-isometric-skills`; aplique o processo e os checklists de Verificação; registre o uso
  em `docs/SKILLS_USAGE.md` e na Issue.
- Não declarar teste aprovado sem rodar; não fechar Issue sem validação; sem botões ou funções vazias.
- Não usar APIs pagas; não publicar o mascote fora deste repositório sem autorização; não alterar outros repositórios/projetos
  (ex.: `D:\genesys-website` é só leitura de referência).
- Sem segredos no repo.

## Comandos

```powershell
. tools/env.ps1                                   # define $env:GODOT e $env:BLENDER
& $env:GODOT --headless --path . -s res://tests/run_tests.gd   # testes
& $env:GODOT --path .                              # jogar
python tools/build_assets.py                       # pipeline de arte completo
python tools/screenshot.py <cena.tscn> <saida.png> # screenshot para inspeção visual
```

## Convenções de código

- GDScript **tipado** (`var x: int`, retornos tipados). `class_name` para tipos reutilizáveis.
- Lógica em `scripts/<domínio>/`, dados em `data/` (Resources `.tres` ou JSON), cenas em `scenes/`.
- Comunicação entre sistemas pelo autoload `EventBus` (sinais); evite `get_node` com caminhos longos.
- Apresentação (sprites/VFX) separada de lógica (componentes de vida, movimento, dano).
- Arquivos e identificadores em inglês; texto de UI via chaves de tradução (`tr()`), pt_BR em `data/i18n/`.

## Git

Branch por Issue, Conventional Commits (`feat(combat): ...`), PR com `Closes #n`.
Rodar testes antes de abrir PR. A `main` é protegida: só mescla com `tests` e `assets` verdes. Atualizar `CHANGELOG.md` e `docs/PROJECT_STATE.md`.

# Changelog

Formato baseado em [Keep a Changelog](https://keepachangelog.com/pt-BR/1.1.0/); versionamento semântico.

## [Não lançado]

### Adicionado
- Infraestrutura do repositório: README, CLAUDE.md, templates de Issue/PR, CI, labels, milestones e backlog.
- Skills de `0xheycat/isometric-game-skills` (MIT, commit `6d2ddb0`) instaladas em `.claude/skills/`.
- Game Design Document, Direção de Arte, Roadmap, Arquitetura técnica, registro de Skills.
- Pipeline de arte local (Blender headless + Python): Genynho de corpo inteiro conforme o mascote (cabeça, tronco em ovo com emblema, braços articulados, jato de flutuação; 9 animações × 8 direções), slime corrompido
  (5 × 8), 17 props da Floresta Corrompida, terreno com 4 tipos e transições Wang, UI 9-slice, efeitos.
- `tools/build_assets.py` (um comando, determinístico) e `tools/validate_assets.py` no CI.
- Godot: isometria 2:1 (TileMapLayer + Y-sort), movimento em 8 direções com dash, `CameraRig`
  (look-ahead, zoom limitado, sem mostrar fora do mapa), HUD estilizado.
- Cena de referência visual (`docs/REFERENCE_SCENE.md`) e cena de validação de oclusão.
- Testes: isometria, autotiling, assets, movimento, câmera (18 testes).
- Arquitetura (#8): autoloads `GameState`, `Settings` (ConfigFile, aplicado na hora) e `SaveService`
  (JSON versionado, escrita atômica com `.bak`, migração v0→v1, crédito de run idempotente);
  Resources de definição (personagem, arma, inimigo, upgrade, talento) com `validate()`;
  componentes `HealthComponent`/`HitboxComponent`/`HurtboxComponent`; cena Main + `SceneRouter`
  com fade; camadas de física nomeadas; barramentos de áudio Music/SFX (31 testes).
- Combate (#16): pipeline de dano (tipos, resistências, crítico, mínimo), projétil Pulso com pool,
  inimigo base guiado por `EnemyDef`, knockback, hit flash, hit stop, números de dano, screen
  shake configurável, mira por mouse ou auto-mira; arena de combate (`--screen=combat`).
- Sons de combate sintetizados proceduralmente (`tools/audio/sfx.py`: disparo, impacto, morte de
  inimigo, dano no jogador, dash) e autoload `Sfx`; etapas `vfx` e `sfx` no `build_assets.py`;
  áudio no manifesto e no validador (45 testes).

### Corrigido
- Projétil reutilizado do pool acertava o alvo anterior no instante do disparo (metade dos tiros
  se perdia). Teste de regressão.
- HUD e números de dano usavam o peso mais fino da Manrope variável; agora 700/800.

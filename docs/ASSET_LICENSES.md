# Licenças e origem de recursos

| Recurso | Origem | Licença | Observação |
|---|---|---|---|
| Genynho (mascote) | Genesys — referência `genesys-mascot-960.webp` | Proprietário Genesys | Interpretação 3D/2.5D própria do jogo. Não redistribuir. |
| Skills isométricas | github.com/0xheycat/isometric-game-skills @ `6d2ddb0` | MIT | `.claude/skills/` |
| Fonte Manrope | Google Fonts / Manrope project | SIL OFL 1.1 | `assets/ui/fonts/` |
| Sprites, tiles, VFX | Gerados por scripts em `tools/art/` | Próprio | Reproduzíveis |
| Áudio | Síntese própria em `tools/audio/` | Próprio | Detalhe por arquivo abaixo |

Nenhum asset de jogos de referência (Hades, Diablo, PoE, Torchlight etc.) é usado.

## Áudio (Issue #42)

Todo o áudio é sintetizado do zero (osciladores, ruído filtrado, envelopes, convolução com ruído
sintético) por scripts determinísticos deste repositório. Nenhuma amostra, loop ou trecho de
terceiros; nenhuma melodia de outros jogos. Licença: própria do projeto (mesma dos demais assets
gerados). Regenerar: `python tools/build_assets.py --only sfx --skip-render`.

| Arquivo | Gerador | Uso | Licença |
|---|---|---|---|
| `assets/audio/sfx/pulse_fire.wav` | `tools/audio/sfx.py` | disparo do Pulso | Próprio |
| `assets/audio/sfx/pulse_hit.wav` | `tools/audio/sfx.py` | impacto | Próprio |
| `assets/audio/sfx/enemy_death.wav` | `tools/audio/sfx.py` | morte de inimigo | Próprio |
| `assets/audio/sfx/player_hurt.wav` | `tools/audio/sfx.py` | dano no Genynho | Próprio |
| `assets/audio/sfx/dash.wav` | `tools/audio/sfx.py` | dash | Próprio |
| `assets/audio/sfx/xp_pickup.wav` | `tools/audio/sfx.py` | coleta de XP | Próprio |
| `assets/audio/sfx/level_up.wav` | `tools/audio/sfx.py` | subida de nível | Próprio |
| `assets/audio/sfx/chain_zap.wav` | `tools/audio/sfx.py` | Raios Encadeados | Próprio |
| `assets/audio/sfx/overload.wav` | `tools/audio/sfx.py` | Sobrecarga, Singularidade | Próprio |
| `assets/audio/sfx/unlock.wav` | `tools/audio/sfx.py` | talento, bênção, santuário, evolução | Próprio |
| `assets/audio/sfx/player_death.wav` | `tools/audio/sfx.py` | queda do Genynho | Próprio |
| `assets/audio/sfx/victory.wav` | `tools/audio/sfx.py` | vitória | Próprio |
| `assets/audio/sfx/portal.wav` | `tools/audio/sfx.py` | portal do HUB, Rift aberto | Próprio |
| `assets/audio/sfx/chest_open.wav` | `tools/audio/sfx.py` | baú | Próprio |
| `assets/audio/sfx/boss_roar.wav` | `tools/audio/sfx.py` | Guardião surge / muda de fase | Próprio |
| `assets/audio/sfx/boss_slam.wav` | `tools/audio/sfx.py` | pisão e chuva de cristais | Próprio |
| `assets/audio/sfx/boss_laser.wav` | `tools/audio/sfx.py` | laser do Guardião | Próprio |
| `assets/audio/sfx/ui_move.wav` | `tools/audio/sfx.py` | troca de foco | Próprio |
| `assets/audio/sfx/ui_confirm.wav` | `tools/audio/sfx.py` | confirmar | Próprio |
| `assets/audio/sfx/ui_back.wav` | `tools/audio/sfx.py` | voltar | Próprio |
| `assets/audio/music/hub.wav` | `tools/audio/music.py` | menu e HUB (Núcleo Genesys) | Próprio |
| `assets/audio/music/forest.wav` | `tools/audio/music.py` | bioma Floresta Corrompida | Próprio |
| `assets/audio/music/boss.wav` | `tools/audio/music.py` | luta com o Guardião | Próprio |
| `assets/audio/music/forest_amb.wav` | `tools/audio/music.py` | ambiente da Floresta Corrompida | Próprio |
| `assets/audio/music/ruins.wav` | `tools/audio/music.py` | Ruínas Digitais (bioma 2, #49) | Próprio |
| `assets/audio/music/ruins_amb.wav` | `tools/audio/music.py` | ambiente das Ruínas Digitais | Próprio |
| `assets/audio/music/intro.wav` | `tools/audio/intro_music.py` | trilha da cinemática de abertura (#87) | Próprio |
| `assets/cinematics/intro.ogv` | `tools/art/intro_cinematic.py` + `intro_post.py` (Blender, modelos do jogo) | cinemática de abertura (#87) | Próprio |
| `assets/cinematics/menu_sky.ogv` | `tools/art/menu_sky.py` + `intro_post.py --menu` | fundo animado do menu (#87) | Próprio |

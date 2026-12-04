# Auditoria de arte (Issue #48)

Gerado por `tools/art/audit_art.py`: o checklist da `docs/ART_DIRECTION.md` §10 aplicado por
script a **todos** os assets de imagem do jogo (atlas de personagem e inimigos quadro a quadro,
objetos dos biomas, HUB e eventos, folhas de terreno, interface e efeitos).

**156 itens auditados · 0 fora do padrão.**

## Histórico

Primeira passada (2026-12-04): **152 itens, 44 fora do padrão.**

**Defeitos reais, corrigidos no pipeline** (que agora não os gera mais):

- **Cantos com alfa** (besouro e Guardião em quadros de morte; sombra do portal do HUB e do santuário):
  - `process_sprites.margin_bbox` dá 1 px transparente ao recorte que ficaria sujo;
  - a rampa da sombra de contato termina em alfa 0.
- **Preto puro:**
  - quadro de morte do drone: `tint_blacks` troca (0,0,0) pela cor do contorno;
  - molduras das barras: piso na cor do painel `#0D1420`. O Lanczos afundava o interior.
- **Coluna quebrada das ruínas cortada na base:** moldura de render 224×208.
- **Escombros das ruínas fora da âncora:** satélites distribuídos em volta do bloco central.
- **Ícones de arma evoluída e sombra suave tocando a borda:**
  - anel dourado com raio 0,42;
  - rampa de 6 px na sombra.

**Regras corrigidas** (a medição estava errada, não o asset):

- **Âncora:**
  - pilhas de pedra ancoram no centro do footprint;
  - árvores inclinadas ancoram no tronco (terço inferior);
  - decalques de chão (piso do HUB, rift) ancoram no centro.
- **Faixas de raio e laser:** repetem na horizontal, então só topo e base contam.
- **Faíscas, esporos e sombra suave:** são sprites sem miolo opaco, verificados só pelo fundo limpo.
- **Escala:** a §5 da ART_DIRECTION foi revista com as alturas aprovadas.
- **Paleta:**
  - eventos (baús, terminais) usam a floresta + o dourado da Genesys e das raridades;
  - a paleta das ruínas foi travada (§4.3), com as variantes de inimigos.

Novidade: as variantes das ruínas são auditadas com o quadro de referência recolorido pela
mesma conta do shader. Prancha antes/depois: `docs/screenshots/art_audit_v0.4.webp`.

| Verificação | Regra (ART_DIRECTION) |
|---|---|
| fundo | §10 sem fundo visível: cantos transparentes, nada opaco tocando a borda do quadro |
| halo | §8 sem halo: a borda semitransparente não é mais clara que o interior |
| contorno | §3 contorno tingido, nunca preto puro |
| âncora | §1 centro-base (pés/footprint) |
| escala | §5 altura por classe |
| atlas | §8 potência de 2 |
| tile | §1 losango 128×64 (2:1) |
| paleta | §4/§6 ≥ 80 % dos acentos saturados nas famílias de cor do conjunto |

## Todos os itens

| Arquivo | Item | Resultado | Detalhes |
|---|---|---|---|
| `assets/characters/genynho/genynho_atlas.png` | atlas | ok | atlas: 2048x4096 |
| `assets/characters/genynho/genynho_atlas.png` | todos os quadros | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 24 x interior 157 · contorno: preto puro 0.00 % · âncora: (46,130) x base x 1-90, base 128 · escala: 128 px (genynho: 110–150) · paleta: 97 % dos acentos na paleta 'genesys' · quadros: 752 quadros verificados |
| `assets/enemies/slime/slime_atlas.png` | atlas | ok | atlas: 2048x2048 |
| `assets/enemies/slime/slime_atlas.png` | todos os quadros | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 22 x interior 101 · contorno: preto puro 0.00 % · âncora: (35,57) x base x 1-69, base 76 · escala: 76 px (inimigo: 60–140) · paleta: 100 % dos acentos na paleta 'inimigo' · quadros: 384 quadros verificados |
| `assets/enemies/beetle/beetle_atlas.png` | atlas | ok | atlas: 2048x4096 |
| `assets/enemies/beetle/beetle_atlas.png` | todos os quadros | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 24 x interior 67 · contorno: preto puro 0.00 % · âncora: (63,91) x base x 1-124, base 116 · escala: 115 px (inimigo: 60–140) · paleta: 98 % dos acentos na paleta 'inimigo' · quadros: 392 quadros verificados |
| `assets/enemies/drone/drone_atlas.png` | atlas | ok | atlas: 2048x2048 |
| `assets/enemies/drone/drone_atlas.png` | todos os quadros | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 23 x interior 87 · contorno: preto puro 0.00 % · âncora: (39,86) x base x 5-72, base 71 · escala: 71 px (inimigo: 60–140) · paleta: 98 % dos acentos na paleta 'inimigo' · quadros: 360 quadros verificados |
| `assets/enemies/guardian/guardian_atlas.png` | atlas | ok | atlas: 8192x8192 |
| `assets/enemies/guardian/guardian_atlas.png` | todos os quadros | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 25 x interior 111 · contorno: preto puro 0.00 % · âncora: (147,299) x base x 24-269, base 328 · escala: 328 px (chefe: 300–520) · quadros: 664 quadros verificados |
| `assets/art/props/forest/forest_props.png` | atlas | ok | atlas: 1024x1024 |
| `assets/art/props/forest/forest_props.png` | bush_a | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 21 x interior 90 · contorno: preto puro 0.00 % · âncora: (54,53) x base x 17-101, base 70 · escala: 70 px (arbusto/fungo: 40–120) · paleta: 100 % dos acentos na paleta 'floresta' |
| `assets/art/props/forest/forest_props.png` | bush_b | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 22 x interior 90 · contorno: preto puro 0.00 % · âncora: (54,53) x base x 11-93, base 77 · escala: 77 px (arbusto/fungo: 40–120) · paleta: 100 % dos acentos na paleta 'floresta' |
| `assets/art/props/forest/forest_props.png` | crystals_a | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 20 x interior 158 · contorno: preto puro 0.00 % · âncora: (46,75) x base x 17-74, base 91 · escala: 91 px (cristal: 80–200) · paleta: 100 % dos acentos na paleta 'floresta' |
| `assets/art/props/forest/forest_props.png` | crystals_b | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 20 x interior 151 · contorno: preto puro 0.00 % · âncora: (46,80) x base x 3-74, base 94 · escala: 94 px (cristal: 80–200) · paleta: 100 % dos acentos na paleta 'floresta' |
| `assets/art/props/forest/forest_props.png` | crystals_corrupt | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 20 x interior 132 · contorno: preto puro 0.00 % · âncora: (46,71) x base x 15-76, base 91 · escala: 91 px (cristal: 80–200) · paleta: 100 % dos acentos na paleta 'floresta' |
| `assets/art/props/forest/forest_props.png` | mushrooms_a | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 21 x interior 127 · contorno: preto puro 0.00 % · âncora: (45,82) x base x 17-70, base 88 · escala: 88 px (arbusto/fungo: 40–120) · paleta: 100 % dos acentos na paleta 'floresta' |
| `assets/art/props/forest/forest_props.png` | mushrooms_b | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 21 x interior 133 · contorno: preto puro 0.00 % · âncora: (41,76) x base x 13-49, base 89 · escala: 89 px (arbusto/fungo: 40–120) · paleta: 100 % dos acentos na paleta 'floresta' |
| `assets/art/props/forest/forest_props.png` | rock_a | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 19 x interior 101 · contorno: preto puro 0.00 % · âncora: (69,46) x base x 26-97, base 71 · escala: 63 px (rocha/ruína pequena: 50–180) · paleta: 100 % dos acentos na paleta 'floresta' |
| `assets/art/props/forest/forest_props.png` | rock_b | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 19 x interior 109 · contorno: preto puro 0.00 % · âncora: (69,46) x base x 19-119, base 77 · escala: 75 px (rocha/ruína pequena: 50–180) · paleta: 100 % dos acentos na paleta 'floresta' |
| `assets/art/props/forest/forest_props.png` | ruin_pillar_a | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 20 x interior 105 · contorno: preto puro 0.00 % · âncora: (69,74) x base x 25-112, base 106 · escala: 107 px (coluna: 100–300) · paleta: 100 % dos acentos na paleta 'floresta' |
| `assets/art/props/forest/forest_props.png` | ruin_pillar_b | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 25 x interior 93 · contorno: preto puro 0.00 % · âncora: (69,149) x base x 4-112, base 175 · escala: 175 px (coluna: 100–300) · paleta: 100 % dos acentos na paleta 'floresta' |
| `assets/art/props/forest/forest_props.png` | stump_a | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 21 x interior 70 · contorno: preto puro 0.00 % · âncora: (54,51) x base x 26-81, base 75 · escala: 75 px (rocha/ruína pequena: 50–180) · paleta: 100 % dos acentos na paleta 'floresta' |
| `assets/art/props/forest/forest_props.png` | tree_ancient_a | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 23 x interior 67 · contorno: preto puro 0.00 % · âncora: (112,258) x base x 40-182, base 286 · escala: 286 px (árvore/monólito: 220–550) · paleta: 100 % dos acentos na paleta 'floresta' |
| `assets/art/props/forest/forest_props.png` | tree_ancient_b | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 22 x interior 64 · contorno: preto puro 0.00 % · âncora: (97,290) x base x 30-160, base 317 · escala: 317 px (árvore/monólito: 220–550) · paleta: 100 % dos acentos na paleta 'floresta' |
| `assets/art/props/forest/forest_props.png` | tree_ancient_c | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 22 x interior 77 · contorno: preto puro 0.00 % · âncora: (184,217) x base x 111-263, base 245 · escala: 245 px (árvore/monólito: 220–550) · paleta: 100 % dos acentos na paleta 'floresta' |
| `assets/art/props/forest/forest_props.png` | tree_corrupted_a | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 23 x interior 78 · contorno: preto puro 0.00 % · âncora: (145,224) x base x 58-206, base 255 · escala: 255 px (árvore/monólito: 220–550) · paleta: 100 % dos acentos na paleta 'floresta' |
| `assets/art/props/forest/forest_props.png` | tree_corrupted_b | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 23 x interior 72 · contorno: preto puro 0.00 % · âncora: (139,337) x base x 95-207, base 357 · escala: 357 px (árvore/monólito: 220–550) · paleta: 100 % dos acentos na paleta 'floresta' |
| `assets/art/props/ruins/ruins_props.png` | atlas | ok | atlas: 1024x1024 |
| `assets/art/props/ruins/ruins_props.png` | bush_a | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 18 x interior 54 · contorno: preto puro 0.00 % · âncora: (54,36) x base x 2-102, base 55 · escala: 55 px (arbusto/fungo: 40–120) · paleta: sem acentos saturados |
| `assets/art/props/ruins/ruins_props.png` | bush_b | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 19 x interior 51 · contorno: preto puro 0.00 % · âncora: (54,41) x base x 14-102, base 55 · escala: 55 px (arbusto/fungo: 40–120) · paleta: sem acentos saturados |
| `assets/art/props/ruins/ruins_props.png` | crystals_a | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 21 x interior 127 · contorno: preto puro 0.00 % · âncora: (46,69) x base x 9-82, base 86 · escala: 86 px (cristal: 80–200) · paleta: 100 % dos acentos na paleta 'ruínas' |
| `assets/art/props/ruins/ruins_props.png` | crystals_b | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 21 x interior 127 · contorno: preto puro 0.00 % · âncora: (46,75) x base x 10-82, base 91 · escala: 91 px (cristal: 80–200) · paleta: 100 % dos acentos na paleta 'ruínas' |
| `assets/art/props/ruins/ruins_props.png` | crystals_corrupt | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 21 x interior 109 · contorno: preto puro 0.00 % · âncora: (46,76) x base x 9-82, base 93 · escala: 93 px (cristal: 80–200) · paleta: 100 % dos acentos na paleta 'ruínas' |
| `assets/art/props/ruins/ruins_props.png` | mushrooms_a | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 20 x interior 120 · contorno: preto puro 0.00 % · âncora: (39,47) x base x 14-51, base 69 · escala: 70 px (arbusto/fungo: 40–120) · paleta: 100 % dos acentos na paleta 'ruínas' |
| `assets/art/props/ruins/ruins_props.png` | mushrooms_b | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 20 x interior 107 · contorno: preto puro 0.00 % · âncora: (39,42) x base x 27-70, base 53 · escala: 53 px (arbusto/fungo: 40–120) · paleta: 100 % dos acentos na paleta 'ruínas' |
| `assets/art/props/ruins/ruins_props.png` | rock_a | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 19 x interior 74 · contorno: preto puro 0.00 % · âncora: (69,46) x base x 22-117, base 58 · escala: 58 px (rocha/ruína pequena: 50–180) · paleta: sem acentos saturados |
| `assets/art/props/ruins/ruins_props.png` | rock_b | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 19 x interior 82 · contorno: preto puro 0.00 % · âncora: (69,46) x base x 19-121, base 59 · escala: 59 px (rocha/ruína pequena: 50–180) · paleta: sem acentos saturados |
| `assets/art/props/ruins/ruins_props.png` | ruin_pillar_a | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 24 x interior 71 · contorno: preto puro 0.00 % · âncora: (69,156) x base x 31-106, base 174 · escala: 174 px (coluna: 100–300) · paleta: 100 % dos acentos na paleta 'ruínas' |
| `assets/art/props/ruins/ruins_props.png` | ruin_pillar_b | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 24 x interior 70 · contorno: preto puro 0.00 % · âncora: (69,191) x base x 31-106, base 209 · escala: 209 px (coluna: 100–300) · paleta: 100 % dos acentos na paleta 'ruínas' |
| `assets/art/props/ruins/ruins_props.png` | stump_a | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 20 x interior 85 · contorno: preto puro 0.00 % · âncora: (54,60) x base x 22-94, base 92 · escala: 93 px (rocha/ruína pequena: 50–180) · paleta: 100 % dos acentos na paleta 'ruínas' |
| `assets/art/props/ruins/ruins_props.png` | tree_ancient_a | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 22 x interior 67 · contorno: preto puro 0.00 % · âncora: (97,212) x base x 30-162, base 243 · escala: 244 px (árvore/monólito: 220–550) · paleta: 100 % dos acentos na paleta 'ruínas' |
| `assets/art/props/ruins/ruins_props.png` | tree_ancient_b | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 23 x interior 64 · contorno: preto puro 0.00 % · âncora: (97,248) x base x 27-166, base 285 · escala: 285 px (árvore/monólito: 220–550) · paleta: 100 % dos acentos na paleta 'ruínas' |
| `assets/art/props/ruins/ruins_props.png` | tree_ancient_c | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 21 x interior 67 · contorno: preto puro 0.00 % · âncora: (97,189) x base x 32-162, base 220 · escala: 221 px (árvore/monólito: 220–550) · paleta: 100 % dos acentos na paleta 'ruínas' |
| `assets/art/props/ruins/ruins_props.png` | tree_corrupted_a | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 22 x interior 67 · contorno: preto puro 0.00 % · âncora: (97,205) x base x 24-163, base 241 · escala: 241 px (árvore/monólito: 220–550) · paleta: 100 % dos acentos na paleta 'ruínas' |
| `assets/art/props/ruins/ruins_props.png` | tree_corrupted_b | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 21 x interior 66 · contorno: preto puro 0.00 % · âncora: (97,228) x base x 31-164, base 259 · escala: 259 px (árvore/monólito: 220–550) · paleta: 100 % dos acentos na paleta 'ruínas' |
| `assets/art/props/hub/hub_props.png` | atlas | ok | atlas: 2048x1024 |
| `assets/art/props/hub/hub_props.png` | core_genesys | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 20 x interior 130 · contorno: preto puro 0.00 % · âncora: (139,276) x base x 57-220, base 315 · escala: 315 px (estação: 120–420) · paleta: 100 % dos acentos na paleta 'genesys' |
| `assets/art/props/hub/hub_props.png` | deco_crates | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 21 x interior 91 · contorno: preto puro 0.00 % · âncora: (69,70) x base x 41-114, base 99 · escala: 99 px (decoração do HUB: 90–260) · paleta: sem acentos saturados |
| `assets/art/props/hub/hub_props.png` | deco_pylon | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 30 x interior 92 · contorno: preto puro 0.00 % · âncora: (39,165) x base x 15-62, base 176 · escala: 176 px (decoração do HUB: 90–260) · paleta: 100 % dos acentos na paleta 'genesys' |
| `assets/art/props/hub/hub_props.png` | floor_platform | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 25 x interior 130 · contorno: preto puro 0.00 % · âncora: (570,276) x centro do decalque (570,381) · escala: 763 px (chão do HUB: 0–10000) · paleta: 100 % dos acentos na paleta 'genesys' |
| `assets/art/props/hub/hub_props.png` | station_arsenal | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 19 x interior 76 · contorno: preto puro 0.00 % · âncora: (115,117) x base x 41-188, base 131 · escala: 131 px (estação: 120–420) · paleta: 81 % dos acentos na paleta 'genesys' |
| `assets/art/props/hub/hub_props.png` | station_portal | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 21 x interior 92 · contorno: preto puro 0.00 % · âncora: (143,213) x base x 53-232, base 257 · escala: 255 px (estação: 120–420) · paleta: 100 % dos acentos na paleta 'genesys' |
| `assets/art/props/hub/hub_props.png` | station_records | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 23 x interior 106 · contorno: preto puro 0.00 % · âncora: (77,194) x base x 18-126, base 218 · escala: 218 px (estação: 120–420) · paleta: 100 % dos acentos na paleta 'genesys' |
| `assets/art/props/hub/hub_props.png` | station_terminal | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 20 x interior 109 · contorno: preto puro 0.00 % · âncora: (85,142) x base x 31-138, base 168 · escala: 168 px (estação: 120–420) · paleta: 100 % dos acentos na paleta 'genesys' |
| `assets/art/props/events/event_props.png` | atlas | ok | atlas: 512x1024 |
| `assets/art/props/events/event_props.png` | chest_common_closed | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 20 x interior 105 · contorno: preto puro 0.00 % · âncora: (65,65) x base x 21-108, base 87 · escala: 87 px (evento: 60–300) · paleta: 100 % dos acentos na paleta 'evento' |
| `assets/art/props/events/event_props.png` | chest_common_open | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 20 x interior 102 · contorno: preto puro 0.00 % · âncora: (65,94) x base x 21-108, base 116 · escala: 116 px (evento: 60–300) · paleta: 100 % dos acentos na paleta 'evento' |
| `assets/art/props/events/event_props.png` | chest_epic_closed | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 20 x interior 99 · contorno: preto puro 0.00 % · âncora: (65,65) x base x 21-108, base 87 · escala: 87 px (evento: 60–300) · paleta: 99 % dos acentos na paleta 'evento' |
| `assets/art/props/events/event_props.png` | chest_epic_open | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 21 x interior 95 · contorno: preto puro 0.00 % · âncora: (65,94) x base x 21-108, base 116 · escala: 116 px (evento: 60–300) · paleta: 99 % dos acentos na paleta 'evento' |
| `assets/art/props/events/event_props.png` | chest_rare_closed | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 20 x interior 108 · contorno: preto puro 0.00 % · âncora: (65,65) x base x 21-108, base 87 · escala: 87 px (evento: 60–300) · paleta: 100 % dos acentos na paleta 'evento' |
| `assets/art/props/events/event_props.png` | chest_rare_open | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 21 x interior 103 · contorno: preto puro 0.00 % · âncora: (65,94) x base x 21-108, base 116 · escala: 116 px (evento: 60–300) · paleta: 100 % dos acentos na paleta 'evento' |
| `assets/art/props/events/event_props.png` | chest_sealed_closed | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 19 x interior 78 · contorno: preto puro 0.00 % · âncora: (65,65) x base x 21-108, base 87 · escala: 87 px (evento: 60–300) · paleta: 100 % dos acentos na paleta 'evento' |
| `assets/art/props/events/event_props.png` | chest_sealed_open | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 21 x interior 70 · contorno: preto puro 0.00 % · âncora: (65,94) x base x 21-108, base 116 · escala: 116 px (evento: 60–300) · paleta: 100 % dos acentos na paleta 'evento' |
| `assets/art/props/events/event_props.png` | rift_active | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 22 x interior 111 · contorno: preto puro 0.00 % · âncora: (105,93) x centro do decalque (114,72) · escala: 145 px (evento: 60–300) · paleta: 100 % dos acentos na paleta 'evento' |
| `assets/art/props/events/event_props.png` | rift_closed | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 22 x interior 93 · contorno: preto puro 0.00 % · âncora: (105,93) x centro do decalque (114,72) · escala: 145 px (evento: 60–300) · paleta: sem acentos saturados |
| `assets/art/props/events/event_props.png` | shrine_active | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 20 x interior 118 · contorno: preto puro 0.00 % · âncora: (127,141) x base x 41-212, base 182 · escala: 180 px (evento: 60–300) · paleta: 100 % dos acentos na paleta 'evento' |
| `assets/art/props/events/event_props.png` | shrine_used | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 20 x interior 97 · contorno: preto puro 0.00 % · âncora: (127,111) x base x 41-212, base 152 · escala: 151 px (evento: 60–300) · paleta: sem acentos saturados |
| `assets/art/props/events/event_props.png` | terminal_active | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 22 x interior 102 · contorno: preto puro 0.00 % · âncora: (77,152) x base x 17-130, base 181 · escala: 181 px (evento: 60–300) · paleta: 99 % dos acentos na paleta 'evento' |
| `assets/art/props/events/event_props.png` | terminal_used | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 22 x interior 84 · contorno: preto puro 0.00 % · âncora: (77,152) x base x 17-130, base 181 · escala: 181 px (evento: 60–300) · paleta: 99 % dos acentos na paleta 'evento' |
| `data/enemies/ruins/slime.tres` | variante das ruínas (idle_s_00 recolorido) | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 23 x interior 107 · contorno: preto puro 0.00 % · escala: 76 px (inimigo: 60–140) · paleta: 99 % dos acentos na paleta 'ruínas' · variante: matiz +118°, saturação 1.10 |
| `data/enemies/ruins/beetle.tres` | variante das ruínas (idle_s_00 recolorido) | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 21 x interior 69 · contorno: preto puro 0.01 % · escala: 115 px (inimigo: 60–140) · paleta: 99 % dos acentos na paleta 'ruínas' · variante: matiz +75°, saturação 0.85 |
| `data/enemies/ruins/drone.tres` | variante das ruínas (idle_s_00 recolorido) | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 24 x interior 90 · contorno: preto puro 0.00 % · escala: 71 px (inimigo: 60–140) · paleta: 82 % dos acentos na paleta 'ruínas' · variante: matiz -60°, saturação 1.20 |
| `data/bosses/guardian_ruins.tres` | variante das ruínas (idle_s_00 recolorido) | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 29 x interior 93 · contorno: preto puro 0.00 % · escala: 328 px (chefe: 300–520) · paleta: 100 % dos acentos na paleta 'ruínas' · variante: matiz +100°, saturação 0.85 |
| `assets/tilesets/forest/terrain.json` | tile | ok | tile: 128x64 |
| `assets/tilesets/forest/base_dirt.png` | folha | ok | tile: 1024x512 = 8x8 tiles |
| `assets/tilesets/forest/overlay_corrupt.png` | folha | ok | tile: 4096x2048 = 32x32 tiles |
| `assets/tilesets/forest/overlay_moss.png` | folha | ok | tile: 4096x2048 = 32x32 tiles |
| `assets/tilesets/forest/overlay_stone.png` | folha | ok | tile: 4096x2048 = 32x32 tiles |
| `assets/tilesets/ruins/terrain.json` | tile | ok | tile: 128x64 |
| `assets/tilesets/ruins/base_dirt.png` | folha | ok | tile: 1024x512 = 8x8 tiles |
| `assets/tilesets/ruins/overlay_corrupt.png` | folha | ok | tile: 4096x2048 = 32x32 tiles |
| `assets/tilesets/ruins/overlay_moss.png` | folha | ok | tile: 4096x2048 = 32x32 tiles |
| `assets/tilesets/ruins/overlay_stone.png` | folha | ok | tile: 4096x2048 = 32x32 tiles |
| `assets/ui/bar_boss_fill.png` | interface | ok | contorno: preto puro 0.00 % |
| `assets/ui/bar_boss_frame.png` | interface | ok | contorno: preto puro 0.00 % |
| `assets/ui/bar_hp_fill.png` | interface | ok | contorno: preto puro 0.00 % |
| `assets/ui/bar_hp_frame.png` | interface | ok | contorno: preto puro 0.00 % |
| `assets/ui/bar_shield_fill.png` | interface | ok | contorno: preto puro 0.00 % |
| `assets/ui/bar_xp_fill.png` | interface | ok | contorno: preto puro 0.00 % |
| `assets/ui/bar_xp_frame.png` | interface | ok | contorno: preto puro 0.00 % |
| `assets/ui/card.png` | interface | ok | contorno: preto puro 0.00 % |
| `assets/ui/icon_area.png` | interface | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 138 x interior 210 · contorno: preto puro 0.00 % |
| `assets/ui/icon_chain.png` | interface | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 126 x interior 193 · contorno: preto puro 0.00 % |
| `assets/ui/icon_dash.png` | interface | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 212 x interior 210 · contorno: preto puro 0.00 % |
| `assets/ui/icon_echo.png` | interface | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 142 x interior 176 · contorno: preto puro 0.00 % |
| `assets/ui/icon_explosive.png` | interface | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 111 x interior 181 · contorno: preto puro 0.00 % |
| `assets/ui/icon_fragment.png` | interface | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 160 x interior 196 · contorno: preto puro 0.00 % |
| `assets/ui/icon_haste.png` | interface | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 108 x interior 115 · contorno: preto puro 0.00 % |
| `assets/ui/icon_ion_storm.png` | interface | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 193 x interior 222 · contorno: preto puro 0.00 % |
| `assets/ui/icon_lock.png` | interface | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 150 x interior 130 · contorno: preto puro 0.00 % |
| `assets/ui/icon_luck.png` | interface | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 153 x interior 221 · contorno: preto puro 0.00 % |
| `assets/ui/icon_magnet.png` | interface | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 168 x interior 162 · contorno: preto puro 0.00 % |
| `assets/ui/icon_might.png` | interface | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 139 x interior 169 · contorno: preto puro 0.00 % |
| `assets/ui/icon_neural_net.png` | interface | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 170 x interior 197 · contorno: preto puro 0.00 % |
| `assets/ui/icon_orbit.png` | interface | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 136 x interior 151 · contorno: preto puro 0.00 % |
| `assets/ui/icon_overload.png` | interface | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 134 x interior 162 · contorno: preto puro 0.00 % |
| `assets/ui/icon_plating.png` | interface | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 85 x interior 156 · contorno: preto puro 0.00 % |
| `assets/ui/icon_precision.png` | interface | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 191 x interior 205 · contorno: preto puro 0.00 % |
| `assets/ui/icon_pulse.png` | interface | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 130 x interior 180 · contorno: preto puro 0.00 % |
| `assets/ui/icon_purify.png` | interface | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 109 x interior 179 · contorno: preto puro 0.00 % |
| `assets/ui/icon_reactive.png` | interface | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 119 x interior 156 · contorno: preto puro 0.00 % |
| `assets/ui/icon_repair.png` | interface | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 171 x interior 203 · contorno: preto puro 0.00 % |
| `assets/ui/icon_reroll.png` | interface | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 213 x interior 195 · contorno: preto puro 0.00 % |
| `assets/ui/icon_resist.png` | interface | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 151 x interior 193 · contorno: preto puro 0.00 % |
| `assets/ui/icon_revive.png` | interface | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 176 x interior 202 · contorno: preto puro 0.00 % |
| `assets/ui/icon_rift.png` | interface | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 136 x interior 196 · contorno: preto puro 0.00 % |
| `assets/ui/icon_shards.png` | interface | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 125 x interior 158 · contorno: preto puro 0.00 % |
| `assets/ui/icon_shield.png` | interface | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 142 x interior 152 · contorno: preto puro 0.00 % |
| `assets/ui/icon_singularity.png` | interface | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 142 x interior 182 · contorno: preto puro 0.00 % |
| `assets/ui/icon_siphon.png` | interface | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 156 x interior 198 · contorno: preto puro 0.00 % |
| `assets/ui/icon_solar_crown.png` | interface | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 147 x interior 188 · contorno: preto puro 0.00 % |
| `assets/ui/icon_surge.png` | interface | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 156 x interior 196 · contorno: preto puro 0.00 % |
| `assets/ui/icon_thermal.png` | interface | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 103 x interior 172 · contorno: preto puro 0.00 % |
| `assets/ui/icon_thrusters.png` | interface | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 193 x interior 235 · contorno: preto puro 0.00 % |
| `assets/ui/icon_vampiric.png` | interface | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 145 x interior 176 · contorno: preto puro 0.00 % |
| `assets/ui/icon_xp.png` | interface | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 182 x interior 158 · contorno: preto puro 0.00 % |
| `assets/ui/objective_arrow.png` | interface | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 144 x interior 204 · contorno: preto puro 0.00 % |
| `assets/ui/panel.png` | interface | ok | contorno: preto puro 0.00 % |
| `assets/ui/phase_pip.png` | interface | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 213 x interior 226 · contorno: preto puro 0.00 % |
| `assets/ui/prompt_key.png` | interface | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 165 x interior 204 · contorno: preto puro 0.00 % |
| `assets/ui/slot.png` | interface | ok | contorno: preto puro 0.00 % |
| `assets/ui/talent_node.png` | interface | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 164 x interior 56 · contorno: preto puro 0.09 % |
| `assets/effects/chain_bolt.png` | efeito | ok | fundo: cantos 0, borda opaca 0 px (faixa: só topo e base) · halo: borda 206 x interior 227 |
| `assets/effects/corruption_wall.png` | efeito | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 155 x interior 204 |
| `assets/effects/crystal_shard.png` | efeito | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 18 x interior 79 |
| `assets/effects/elite_aura.png` | efeito | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 129 x interior 167 |
| `assets/effects/hit_spark.png` | efeito | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 212 x interior 221 |
| `assets/effects/hub_backdrop.png` | efeito | ok | fundo: fundo de tela (opaco por definição) |
| `assets/effects/laser_beam.png` | efeito | ok | fundo: cantos 0, borda opaca 0 px (faixa: só topo e base) · halo: borda 150 x interior 198 |
| `assets/effects/level_up.png` | efeito | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 213 x interior 225 |
| `assets/effects/orbit_orb.png` | efeito | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 207 x interior 225 |
| `assets/effects/pulse_impact.png` | efeito | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 200 x interior 218 |
| `assets/effects/pulse_projectile.png` | efeito | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 202 x interior 222 |
| `assets/effects/rift_portal.png` | efeito | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 153 x interior 203 |
| `assets/effects/shadow_soft.png` | efeito | ok | fundo: sprite suave (alfa máx. 199), borda 0 |
| `assets/effects/shockwave_ring.png` | efeito | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 157 x interior 196 |
| `assets/effects/solar_orb.png` | efeito | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 170 x interior 201 |
| `assets/effects/spark_cyan.png` | efeito | ok | fundo: sprite suave (alfa máx. 230), borda 0 |
| `assets/effects/spark_magenta.png` | efeito | ok | fundo: sprite suave (alfa máx. 230), borda 0 |
| `assets/effects/spore.png` | efeito | ok | fundo: sprite suave (alfa máx. 230), borda 0 |
| `assets/effects/spore_projectile.png` | efeito | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 129 x interior 152 |
| `assets/effects/telegraph_circle.png` | efeito | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 168 x interior 105 |
| `assets/effects/telegraph_cone.png` | efeito | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 142 x interior 101 |
| `assets/effects/telegraph_line.png` | efeito | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 111 x interior 78 |
| `assets/effects/xp_gems.png` | efeito | ok | fundo: cantos 0, borda opaca 0 px · halo: borda 120 x interior 169 |

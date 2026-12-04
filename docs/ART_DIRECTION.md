# Direção de Arte — Genynho: Rift Protocol

> Documento travado pela Skill `isometric-art-direction`. **Todo asset** (gerado, renderizado
> ou pintado) deve referenciar esta folha. Mudanças aqui exigem PR com label `art`.

## 0. Pilar visual

**2.5D isométrico estilizado, com acabamento pintado, cartoon sofisticado, iluminação
atmosférica e fantasia tecnológica.** O mundo é escuro, frio e misterioso; o Genynho, os
cristais e os efeitos de combate são as fontes de cor e luz. Legibilidade em combate
vence detalhe.

Referências de *qualidade* (não de conteúdo — nada é copiado): iluminação e contraste de
efeitos estilo Hades II, densidade de combate de Death Must Die, organização radial de
talentos de Path of Exile 2, riqueza de cenário de Torchlight II.

## 1. Projeção

| Item | Valor |
|---|---|
| Tipo | Dimétrica 2:1 ("isométrico de jogo") |
| Tile base | **128 × 64 px** (W = 2H) |
| Godot | `TileSet.tile_shape = ISOMETRIC`, `tile_layout = DIAMOND_DOWN`, `tile_size = (128, 64)` |
| Câmera de render (Blender) | Ortográfica, rotação X = **60°**, Z = **45°** (elevação de 30° ⇒ 2:1 exato) |
| Escala de render | 1 unidade Blender = 1 tile; `ortho_scale` calibrado para 1 tile = 128 px de largura |
| Superamostragem | Render a 2×, redução Lanczos para 1× (bordas limpas sem serrilhado) |
| Âncora | **Centro-base (pés / footprint)** de todo sprite. `y_sort_origin` = âncora |

## 2. Luz

- **Key light:** do canto superior-esquerdo da tela (azimute Blender ≈ 135°, elevação 50°),
  luar frio `#C9D8FF`, intensidade média.
- **Fill:** ambiente azul-petróleo `#1E3A4A`, baixo.
- **Rim light:** contraluz ciano `#7FF3FF` em personagens e inimigos (separa a silhueta do chão escuro).
- **Fontes locais:** cristais (ciano/violeta), Genynho (azul do botão), corrupção (magenta).
  No Godot: fontes `GlowLight` (textura suave) somadas num buffer de luz (`LightField`) que
  multiplica a cena por `ambiente + luzes`; ambiente da noite do bioma `#8FA6C9`. Mesmo resultado
  visual das `PointLight2D` + `CanvasModulate` originais, a custo fixo (`docs/PERFORMANCE.md`).
  Projéteis brilham sobre o cenário (desenhados acima dos objetos: legibilidade em combate).
- **Sombras:** elipse de contato suave (opacidade 35–45 %), nunca sombra projetada dura.
  Oclusão ambiente leve na base dos objetos.

## 3. Shading / materiais

- **Toon pintado:** rampa de 3–4 bandas suaves (não cel-shading duro), com variação de
  pincelada via ruído na textura difusa — evita aparência *low-poly* lisa.
- **Contorno:** linha de tinta de 1–2 px em 1×, cor escura *tingida* (ex.: `#14131F` para
  personagens, `#0E1A1C` para cenário) — nunca preto puro.
- **Especular:** realce largo e suave em plástico/metal (Genynho, máquinas). Cristais com
  emissão + glow aditivo.
- **Textura:** detalhes pintados em escala média (musgo, rachaduras, raízes); nada de ruído
  fotográfico.

## 4. Paletas

### 4.1 Personagem — Genynho (fixa, identidade da marca)

| Papel | Cor |
|---|---|
| Corpo (branco) | `#F4F6FA` / sombra `#B9C3D6` / oclusão `#7C879E` |
| Moldura facial | `#FF7A1A` / sombra `#D4560A` / brilho `#FFB066` |
| Olhos, sorriso, botão | `#1E5BFF` / sombra `#1238B8` / brilho `#7FA4FF` |
| Tela do rosto | `#FFFFFF` com leve gradiente `#E9EEF6` |
| Energia (Pulso Genesys) | núcleo `#E8F4FF`, halo `#3D8BFF`, borda `#7FF3FF` |
| Tronco (ovo) | `#2458E8` / sombra `#15339C` / brilho `#79A0FF`; faixas brancas em V + emblema hexagonal "G" |
| Braços, pescoço (metal) | `#B4BCC9` / sombra `#69738A` / brilho `#F2F5FA`; luvas brancas, punhos laranja |
| Jato de flutuação | espiral emissiva `#4FA8FF` |

**Anatomia (decisão de 2026-12-03, referência de corpo inteiro do mascote fornecida pelo
usuário):** cabeça trapezoidal com o rosto original (moldura laranja, olhos, sorriso, botão),
pescoço metálico curto, tronco em ovo azul com faixas brancas, braços cinza articulados
(ombro, cotovelo) com luvas brancas e punhos laranja, sem pernas — flutua sobre um jato
espiral azul. A cabeça é propositalmente um pouco maior que no mascote para manter o rosto
legível em tamanho de jogo. Modelo: `tools/art/genynho_model.py`.

### 4.2 Bioma 1 — Floresta Corrompida

| Papel | Cor |
|---|---|
| Chão base (musgo noturno) | `#24413F` / `#2F5650` / realce `#4C7D6B` |
| Terra / trilhas | `#4A3A33` / `#6B5446` |
| Pedra antiga | `#4E5568` / `#6E7893` |
| Troncos | `#3A2E3F` / `#57445C` |
| Folhagem | `#2E5A57` / `#3F7A6E` / realce `#78B89A` |
| Corrupção (veias, poças) | `#B23CFF` / `#E15BFF` / núcleo `#FF8AF0` |
| Cristais energéticos | `#46E6FF` / `#A8F7FF` |
| Fungos luminosos | `#7CFFB2` / `#D6FF7A` |
| Névoa / CanvasModulate | `#8FA6C9` (multiplicativo) |

### 4.3 Bioma 2 — Ruínas Digitais (travada no #48, produzida no #49)

| Papel | Cor |
|---|---|
| Chão (poeira de concreto) | `#3A4152` / `#4B5470` / realce `#6A7590` |
| Placas técnicas | `#2F3646` / metal `#7A8399` |
| Líquen frio | `#2E4B4A` / `#3F6A63` |
| Circuitos (trilhas, anéis, nódulos) | `#3DFFB8` / `#A6FFE0` |
| Anomalia (chão, monólitos rachados, glitch) | `#FF4FA3` / `#FF8AC8` |
| Variantes de inimigos (rotação de matiz no shader `hit_flash`) | Slime de Dados verde-circuito; Besouro de Silício e Guardião do Núcleo Fraturado óxido de silício `#C8D65A`; Drone Anômalo ferrugem `#FF9A3D` com anomalia |

Famílias de matiz que a auditoria aceita nas ruínas: circuito 140–200°, pedra azulada 200–250°,
violeta 260–320°, anomalia 315–345°, ferrugem 15–45° e óxido de silício 60–100°.

### 4.4 Paletas futuras (planejadas, ainda não travadas)

| Bioma | Base | Acento |
|---|---|---|
| Deserto de Silício | areia `#C9A46B`, ferrugem `#8C5A3C` | silício `#9EE7FF`, sol `#FFD36B` |
| Cavernas de Energia | rocha `#2B2638`, minério `#5B4A73` | lava energética `#FF6A2B`, cristal `#6BF0FF` |
| Núcleo da Corrupção | obsidiana `#140F1F`, plataformas `#3A2F52` | distorção `#FF2BD6`, rift `#8A2BFF` |

**Cores fora da paleta são proibidas** — adicione aqui primeiro.

## 5. Escala e proporção

| Elemento | Altura em tiles | Pixels (1×) aprox. |
|---|---|---|
| Genynho (corpo inteiro) | ~0,8 tile de largura, ~1,6 tile de altura | ~75 × 130 |
| Inimigo comum | 0,6 – 1,2 | 70 – 140 |
| Elite | 1,3 – 1,6 | 150 – 200 |
| Chefe | 2,5 – 4 | 300 – 500 |
| Árvore antiga / monólito | 2 – 4,5 | 220 – 550 |
| Arbusto / fungo | 0,5 – 1 | 50 – 120 |
| Rocha / ruína pequena | 0,5 – 1,5 | 60 – 180 |
| Coluna (inteira ou quebrada) | 0,8 – 2,5 | 100 – 300 |
| Estação do HUB (bancada a portal) | 1 – 3,5 | 120 – 420 |

**Revisão da escala (#48, 2026-12-04).** A tabela original era uma estimativa anterior à
produção. Árvores, monólitos, colunas quebradas, o Guardião e a bancada do Arsenal foram
aprovados nas Issues #13, #29, #36 e #49 ao lado do Genynho, com alturas medidas de 221 a 328 px.
A tabela agora registra essas medidas. Re-renderizar acima delas aumentaria a área de oclusão no
1080p sem ganho de leitura. As faixas são as mesmas que `tools/art/audit_art.py` verifica.

### 5.1 Inimigos do bioma 1 (Issue #19)

Silhuetas distintas para leitura em horda — cada arquétipo de IA tem uma forma própria:

| Inimigo | Arquétipo | Silhueta | Leitura |
|---|---|---|---|
| Slime Corrompido | perseguidor | gota baixa e redonda, espinhos de cristal no topo | massa da horda |
| Besouro de Silício | tanque | larga e baixa (25% maior), chifre de rinoceronte, cristais nas costas, 6 patas | ameaça pesada; costura magenta acende na preparação da investida |
| Drone Infectado | atirador | alta e flutuante, braços em X com rotores, tentáculos pendentes | olho-lente magenta que cresce e brilha antes do disparo |

Todos: pré-render no mesmo pipeline do Genynho (câmera, luz, contorno), quitina/casco
violeta-escuro com cristais `#B23CFF`/`#E15BFF`/`#FF8AF0`, olhos `#FF3B9D`; 6 animações (idle, move,
windup, attack, hurt, death) × 8 direções. Prancha: `docs/screenshots/enemies_contact_v0.3.png`.

## 6. Linguagem visual de combate

| Elemento | Regra |
|---|---|
| Ataques do jogador | Azul / ciano / branco, aditivos, brilhantes |
| Ataques inimigos | Magenta / violeta / laranja-avermelhado, **nunca** azul |
| Telegraph | Área no chão: contorno vermelho-magenta `#FF3B6B` + preenchimento que cresce até o impacto |
| Crítico | Número maior, amarelo `#FFD84A`, leve shake |
| XP | Fragmentos ciano `#46E6FF` com brilho; raros dourados |
| Fragmentos de Núcleo (meta) | Laranja Genesys `#FF7A1A` |
| Hit flash | Branco 60 ms + hit stop 30–60 ms |

## 7. Interface

- **Tema:** "terminal arcano" — painéis escuros translúcidos `#0D1420` (88 %), bordas
  com cantos chanfrados, filete ciano `#46E6FF`, detalhes laranja Genesys `#FF7A1A`
  para ações principais.
- **Tipografia:** Manrope (OFL) para texto; títulos em Manrope ExtraBold com tracking largo.
- **Raridades:** Comum `#C9D2DE` · Incomum `#5BE38A` · Raro `#3D8BFF` · Épico `#B45CFF` · Lendário `#FFB02E`.
- Nada de aparência de painel administrativo: molduras desenhadas, ícones pintados,
  animações de entrada.

## 8. Resolução e técnica

- Resolução base: **1920 × 1080**, `stretch_mode = canvas_items`, `aspect = expand`.
- Filtro de textura: linear com mipmaps nos sprites de mundo (arte pintada, não pixel art).
- Atlas: potência de 2, padding 2 px + extrusão 1 px (`spritesheet-atlas-packing`).
- Alpha: straight alpha, PNG, sem halo (verificado em fundo claro e escuro).

## 9. Pipeline de produção (adaptação de hardware)

A máquina de desenvolvimento (Intel UHD 630, sem GPU dedicada) **não roda SDXL/ComfyUI**
dentro de um tempo viável (ver `docs/SKILLS_USAGE.md`). A produção usa:

1. **Blender 5.2 (headless, Python)** — modelagem procedural + rig + animação + render
   ortográfico 2:1 em 8 direções com shader toon pintado. É a mesma técnica de
   pré-renderização usada em ARPGs isométricos clássicos e garante consistência total de
   proporção, luz e âncora entre frames — requisito das Skills `isometric-character-sprites`
   e `animated-sprite-generation`.
2. **Python + Pillow/Numpy** — texturas de terreno tileáveis por ruído periódico,
   transições de autotile por máscara, cutout/defringe e atlas (scripts das Skills).
3. **Godot 4.7** — iluminação 2D, partículas, shaders de dissolução/hit flash.

Todo asset é reproduzível por script (`tools/art/`), com seed fixa por conjunto.

## 10. Checklist de aprovação de asset

- [ ] Projeção 2:1 e luz superior-esquerda
- [ ] Paleta dentro desta folha
- [ ] Escala conforme §5, âncora no centro-base
- [ ] Sem fundo visível; bordas limpas em fundo claro e escuro
- [ ] Contorno tingido, não preto puro
- [ ] Testado na cena de referência ao lado do Genynho
- [ ] `python tools/art/audit_art.py` sem itens fora do padrão (relatório em `docs/ART_AUDIT.md`)

A auditoria (#48) verifica por script, quadro a quadro, os seguintes itens:
- fundo;
- halo;
- contorno;
- âncora: centro-base, ou centro para decalques de chão;
- escala da §5;
- atlas em potência de 2;
- tiles 128×64;
- paleta, por famílias de matiz.

"Projeção 2:1", "luz superior-esquerda" e "testado na cena de referência" seguem garantidos pelo
pipeline: a câmera e a luz são as mesmas em `blender_common.py`. Eles são conferidos nas pranchas.

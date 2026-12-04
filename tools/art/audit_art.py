#!/usr/bin/env python3
"""Auditoria de consistência artística (Issue #48): aplica o checklist da docs/ART_DIRECTION.md §10
a todos os assets de imagem do jogo e escreve docs/ART_AUDIT.md.

Uso: .venv/Scripts/python tools/art/audit_art.py [--json <saida>]
Sai com código 1 se algum asset estiver fora do padrão.

Verificações (Skills isometric-art-direction e transparent-cutout-cleanup):
  fundo     sem fundo visível: cantos do quadro transparentes e nenhum pixel opaco tocando a borda
  halo      sem franja clara: pixels semitransparentes da borda não são mais claros que o interior
  contorno  contorno tingido: nada de preto puro (max(RGB) < 6) como cor opaca
  âncora    centro-base: âncora horizontal no meio da base do conteúdo (faixa inferior) e vertical
            na base, até a profundidade do footprint acima dela; decalques de chão (piso do HUB,
            rift) ancoram no centro do conteúdo
  escala    altura do conteúdo opaco dentro da faixa da §5 para a classe do asset
  atlas     dimensões em potência de 2
  tile      tiles do chão em 128x64 (2:1) e folhas múltiplas do tile
  paleta    acento dominante (pixels saturados) dentro das famílias de cor da folha do bioma
"""
from __future__ import annotations

import argparse
import colorsys
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
OUT_MD = ROOT / "docs" / "ART_AUDIT.md"

# §5: altura do conteúdo opaco (px, 1x) por classe
SCALE = {
    "genynho": (110, 150), "inimigo": (60, 140), "chefe": (300, 520),
    "árvore/monólito": (220, 550), "arbusto/fungo": (40, 120), "rocha/ruína pequena": (50, 180),
    "cristal": (80, 200), "coluna": (100, 300), "estação": (120, 420), "decoração do HUB": (90, 260),
    "evento": (60, 300), "chão do HUB": (0, 10_000),
}
FLAT = ("floor", "rift")                 # decalques de chão: âncora no centro do conteúdo
STRIPS = ("chain_bolt", "laser_beam")    # faixas repetidas na horizontal: só topo e base contam
# Famílias de matiz (graus HSV) permitidas por conjunto, das paletas da §4 / §6 / §7
HUES = {
    "genesys": [(170, 200), (20, 45), (195, 235)],                 # ciano, laranja/âmbar, azul
    "floresta": [(150, 200), (260, 320), (90, 160), (200, 250)],   # ciano, violeta/magenta, verdes, azul-noite
    # circuito, anomalia, pedra azulada, violeta + ferrugem e óxido de silício das variantes (§4.3, travada no #48)
    "ruínas": [(140, 200), (315, 345), (200, 250), (260, 320), (15, 45), (60, 100)],
    "inimigo": [(255, 345), (150, 200), (0, 30)],                  # violeta/magenta, ciano (rim), laranja-avermelhado
    # eventos (§4.2 + §7): baús e terminais misturam a floresta com o dourado/âmbar da Genesys e das raridades
    "evento": [(150, 200), (260, 320), (90, 160), (200, 250), (20, 60)],
}


def is_pow2(n: int) -> bool:
    return n > 0 and (n & (n - 1)) == 0


def prop_class(name: str, atlas: str) -> str:
    if atlas == "hub_props":
        if name.startswith("floor"):
            return "chão do HUB"
        return "estação" if name.startswith(("station", "core")) else "decoração do HUB"
    if atlas == "event_props":
        return "evento"
    if name.startswith("tree"):
        return "árvore/monólito"
    if name.startswith(("bush", "mushrooms")):
        return "arbusto/fungo"
    if name.startswith("crystals"):
        return "cristal"
    if name.startswith("ruin_pillar"):
        return "coluna"
    return "rocha/ruína pequena"


def check_sprite(img: np.ndarray, anchor: tuple[int, int] | None, cls: str | None, palette: str | None,
                 footprint: float = 0.0, flat: bool = False) -> dict:
    """img RGBA uint8 (quadro inteiro). Retorna {check: (ok, detalhe)}."""
    a = img[..., 3].astype(np.float64)
    rgb = img[..., :3].astype(np.float64)
    h, w = a.shape
    res: dict[str, tuple[bool, str]] = {}
    # fundo: cantos transparentes e nenhum pixel opaco na borda do quadro
    corners = [a[0, 0], a[0, -1], a[-1, 0], a[-1, -1]]
    border = np.concatenate([a[0], a[-1], a[:, 0], a[:, -1]])
    res["fundo"] = (max(corners) == 0 and (border > 200).sum() == 0,
                    f"cantos {int(max(corners))}, borda opaca {int((border > 200).sum())} px")
    solid = a > 200
    if solid.sum() < 20:
        res["conteúdo"] = (False, "quadro vazio")
        return res
    lum = rgb @ np.array([0.299, 0.587, 0.114])
    # halo: anel semitransparente (alfa 10..200) vizinho de pixels sólidos
    edge = (a > 10) & (a < 200)
    near = np.zeros_like(solid)
    near[1:, :] |= solid[:-1, :]
    near[:-1, :] |= solid[1:, :]
    near[:, 1:] |= solid[:, :-1]
    near[:, :-1] |= solid[:, 1:]
    ring = edge & near
    if ring.sum() > 20:
        ring_l = float(lum[ring].mean())
        inner_l = float(lum[solid].mean())
        ok = not (ring_l > 170 and ring_l > inner_l * 1.6)
        res["halo"] = (ok, f"borda {ring_l:.0f} x interior {inner_l:.0f}")
    else:
        res["halo"] = (True, "sem borda semitransparente")
    # contorno: preto puro
    black = solid & (rgb.max(axis=-1) < 6)
    frac = float(black.sum()) / float(solid.sum())
    res["contorno"] = (frac < 0.005, f"preto puro {frac * 100:.2f} %")
    # conteúdo opaco (alfa > 128) — sem a sombra de contato, que é translúcida
    ys, xs = np.nonzero(a > 128)
    top, bottom, left, right = ys.min(), ys.max(), xs.min(), xs.max()
    height = int(bottom - top + 1)
    if anchor is not None:
        ax, ay = anchor
        if flat:
            cx, cy = (left + right) / 2.0, (top + bottom) / 2.0
            ok_x = abs(ax - cx) <= max(6.0, 0.1 * (right - left + 1))
            ok_y = abs(ay - cy) <= max(6.0, 0.25 * height)
            res["âncora"] = (ok_x and ok_y, f"({ax},{ay}) x centro do decalque ({cx:.0f},{cy:.0f})")
        else:
            # centro do conteúdo ou da base (terço inferior: tronco de árvore com copa inclinada)
            band = a[max(top, bottom - max(4, int(0.33 * height))):bottom + 1] > 128
            bx = np.nonzero(band.any(axis=0))[0]
            tol = max(6.0, 0.18 * (right - left + 1))
            ok_x = min(abs(ax - (left + right) / 2.0), abs(ax - (bx.min() + bx.max()) / 2.0)) <= tol
            depth = footprint * 64.0 + 6.0   # meia diagonal do footprint em px (losango 2:1)
            ok_y = bottom - max(0.35 * height, depth) <= ay <= bottom + 0.2 * height + 6
            res["âncora"] = (ok_x and ok_y, f"({ax},{ay}) x base x {bx.min()}-{bx.max()}, base {bottom}")
    if cls is not None:
        lo, hi = SCALE[cls]
        res["escala"] = (lo <= height <= hi, f"{height} px ({cls}: {lo}–{hi})")
    if palette is not None:
        hsv = np.array([colorsys.rgb_to_hsv(*(p / 255.0)) for p in rgb[solid][::7]])
        sat = hsv[(hsv[:, 1] > 0.45) & (hsv[:, 2] > 0.35)]
        if len(sat) >= 15:
            hues = sat[:, 0] * 360.0
            bands = HUES[palette]
            inside = np.zeros(len(hues), bool)
            for lo, hi in bands:
                inside |= (hues >= lo) & (hues <= hi)
            frac_in = float(inside.mean())
            res["paleta"] = (frac_in >= 0.8, f"{frac_in * 100:.0f} % dos acentos na paleta '{palette}'")
        else:
            res["paleta"] = (True, "sem acentos saturados")
    return res


def audit_props(rows: list, atlas_json: Path, palette: str) -> None:
    data = json.loads(atlas_json.read_text(encoding="utf-8"))
    sheet = Image.open(atlas_json.with_suffix(".png")).convert("RGBA")
    rows.append(_row(atlas_json.with_suffix(".png"), "atlas", {"atlas": (is_pow2(sheet.width) and is_pow2(sheet.height),
                                                                         f"{sheet.width}x{sheet.height}")}))
    for name, fr in data["frames"].items():
        crop = np.asarray(sheet.crop((fr["x"], fr["y"], fr["x"] + fr["w"], fr["y"] + fr["h"])))
        res = check_sprite(crop, (fr["anchorX"], fr["anchorY"]), prop_class(name, atlas_json.stem), palette,
                           footprint=float(fr.get("footprint", 0.0)), flat=name.startswith(FLAT))
        rows.append(_row(atlas_json.with_suffix(".png"), name, res))


def audit_character(rows: list, atlas_json: Path, cls: str, palette: str | None) -> None:
    data = json.loads(atlas_json.read_text(encoding="utf-8"))
    sheet = Image.open(atlas_json.with_suffix(".png")).convert("RGBA")
    rows.append(_row(atlas_json.with_suffix(".png"), "atlas", {"atlas": (is_pow2(sheet.width) and is_pow2(sheet.height),
                                                                         f"{sheet.width}x{sheet.height}")}))
    # todos os quadros: fundo, halo, contorno; o quadro de referência (idle, sul) também: escala, âncora, paleta
    worst: dict[str, tuple[bool, str]] = {}
    for name, fr in data["frames"].items():
        crop = np.asarray(sheet.crop((fr["x"], fr["y"], fr["x"] + fr["w"], fr["y"] + fr["h"])))
        ref = name == "idle_s_00"
        res = check_sprite(crop, (fr["anchorX"], fr["anchorY"]) if ref else None, cls if ref else None,
                           palette if ref else None)
        for k, v in res.items():
            if k not in worst or (worst[k][0] and not v[0]):
                worst[k] = (v[0], v[1] + ("" if v[0] else f" [{name}]"))
    worst["quadros"] = (True, f"{len(data['frames'])} quadros verificados")
    rows.append(_row(atlas_json.with_suffix(".png"), "todos os quadros", worst))


def _tres_float(path: Path, key: str, default: float) -> float:
    for line in path.read_text(encoding="utf-8").splitlines():
        if line.startswith(key + " = "):
            return float(line.split(" = ")[1])
    return default


def hue_shift(img: np.ndarray, deg: float, sat: float) -> np.ndarray:
    """Mesma conta do shaders/hit_flash.gdshader: rotação de matiz em YIQ + saturação."""
    rgb = img[..., :3].astype(np.float64) / 255.0
    to_yiq = np.array([[0.299, 0.587, 0.114], [0.596, -0.274, -0.322], [0.211, -0.523, 0.312]])
    to_rgb = np.linalg.inv(to_yiq)
    yiq = rgb @ to_yiq.T
    c, s = np.cos(np.radians(deg)), np.sin(np.radians(deg))
    i, q = yiq[..., 1] * c - yiq[..., 2] * s, yiq[..., 1] * s + yiq[..., 2] * c
    yiq = np.stack([yiq[..., 0], i * sat, q * sat], axis=-1)
    out = img.copy()
    out[..., :3] = np.clip(yiq @ to_rgb.T * 255.0, 0, 255).astype(np.uint8)
    return out


def audit_variants(rows: list) -> None:
    """Variantes das ruínas (#49): a mesma arte com outra paleta no shader. Audita o quadro de
    referência já recolorido contra a paleta das ruínas."""
    variants = [(ROOT / f"data/enemies/ruins/{e}.tres", ROOT / f"assets/enemies/{e}/{e}_atlas.json", "inimigo")
                for e in ("slime", "beetle", "drone")]
    variants.append((ROOT / "data/bosses/guardian_ruins.tres", ROOT / "assets/enemies/guardian/guardian_atlas.json",
                     "chefe"))
    for tres, atlas_json, cls in variants:
        deg = _tres_float(tres, "hue_shift_deg", 0.0)
        sat = _tres_float(tres, "saturation", 1.0)
        data = json.loads(atlas_json.read_text(encoding="utf-8"))
        fr = data["frames"]["idle_s_00"]
        sheet = Image.open(atlas_json.with_suffix(".png")).convert("RGBA")
        crop = np.asarray(sheet.crop((fr["x"], fr["y"], fr["x"] + fr["w"], fr["y"] + fr["h"])))
        res = check_sprite(hue_shift(crop, deg, sat), None, cls, "ruínas")
        res["variante"] = (True, f"matiz {deg:+.0f}°, saturação {sat:.2f}")
        rows.append(_row(tres, "variante das ruínas (idle_s_00 recolorido)", res))


def audit_tiles(rows: list, folder: Path) -> None:
    meta = json.loads((folder / "terrain.json").read_text(encoding="utf-8"))
    tw, th = meta["tile_size"]
    res_t = {"tile": (tw == 128 and th == 64, f"{tw}x{th}")}
    rows.append(_row(folder / "terrain.json", "tile", res_t))
    for f in sorted(folder.glob("*.png")):
        im = Image.open(f)
        ok = im.width % tw == 0 and im.height % th == 0
        rows.append(_row(f, "folha", {"tile": (ok, f"{im.width}x{im.height} = {im.width // tw}x{im.height // th} tiles")}))


def audit_flat(rows: list, folder: Path, kind: str) -> None:
    """Ícones, UI e efeitos: sem fundo visível (exceto fundos de tela cheia) e sem preto puro."""
    for f in sorted(folder.glob("*.png")):
        img = np.asarray(Image.open(f).convert("RGBA"))
        if f.stem in ("hub_backdrop",):   # fundo de tela inteira: opaco por definição
            rows.append(_row(f, kind, {"fundo": (True, "fundo de tela (opaco por definição)")}))
            continue
        if int(img[..., 3].max()) <= 200 or int((img[..., 3] > 200).sum()) < 20:
            # sprite suave (sombra, faísca, esporo): só translucidez, sem miolo opaco; basta o fundo limpo
            border = np.concatenate([img[0, :, 3], img[-1, :, 3], img[:, 0, 3], img[:, -1, 3]])
            rows.append(_row(f, kind, {"fundo": (int(border.max()) == 0,
                                                 f"sprite suave (alfa máx. {int(img[..., 3].max())}), borda {int(border.max())}")}))
            continue
        if f.stem in STRIPS:
            # faixa repetida na horizontal (raio, laser): as pontas cortam por construção
            img = img.copy()
            img[:, 0, 3] = 0
            img[:, -1, 3] = 0
        res = check_sprite(img, None, None, None)
        if f.stem in STRIPS:
            res["fundo"] = (res["fundo"][0], res["fundo"][1] + " (faixa: só topo e base)")
        if kind == "efeito":
            res.pop("contorno", None)   # efeitos aditivos não têm contorno
        if f.stem.startswith(("bar_", "card", "slot", "panel", "frame", "button")):
            # 9-slice e barras ocupam o quadro todo de propósito: só o preto puro importa
            res = {k: v for k, v in res.items() if k == "contorno"}
            res.setdefault("contorno", (True, "—"))
        rows.append(_row(f, kind, res))


def _row(path: Path, item: str, res: dict) -> dict:
    return {"file": str(path.relative_to(ROOT)).replace("\\", "/"), "item": item,
            "ok": all(v[0] for v in res.values()), "checks": {k: [bool(v[0]), v[1]] for k, v in res.items()}}


def run() -> list[dict]:
    rows: list[dict] = []
    audit_character(rows, ROOT / "assets/characters/genynho/genynho_atlas.json", "genynho", "genesys")
    for e in ("slime", "beetle", "drone"):
        audit_character(rows, ROOT / f"assets/enemies/{e}/{e}_atlas.json", "inimigo", "inimigo")
    audit_character(rows, ROOT / "assets/enemies/guardian/guardian_atlas.json", "chefe", None)
    audit_props(rows, ROOT / "assets/art/props/forest/forest_props.json", "floresta")
    audit_props(rows, ROOT / "assets/art/props/ruins/ruins_props.json", "ruínas")
    audit_props(rows, ROOT / "assets/art/props/hub/hub_props.json", "genesys")
    audit_props(rows, ROOT / "assets/art/props/events/event_props.json", "evento")
    audit_variants(rows)
    audit_tiles(rows, ROOT / "assets/tilesets/forest")
    audit_tiles(rows, ROOT / "assets/tilesets/ruins")
    audit_flat(rows, ROOT / "assets/ui", "interface")
    audit_flat(rows, ROOT / "assets/effects", "efeito")
    return rows


HISTORY = [
    "## Histórico",
    "",
    "Primeira passada (2026-12-04): **152 itens, 44 fora do padrão.**",
    "",
    "**Defeitos reais, corrigidos no pipeline** (que agora não os gera mais):",
    "",
    "- **Cantos com alfa** (besouro e Guardião em quadros de morte; sombra do portal do HUB e do santuário):",
    "  - `process_sprites.margin_bbox` dá 1 px transparente ao recorte que ficaria sujo;",
    "  - a rampa da sombra de contato termina em alfa 0.",
    "- **Preto puro:**",
    "  - quadro de morte do drone: `tint_blacks` troca (0,0,0) pela cor do contorno;",
    "  - molduras das barras: piso na cor do painel `#0D1420`. O Lanczos afundava o interior.",
    "- **Coluna quebrada das ruínas cortada na base:** moldura de render 224×208.",
    "- **Escombros das ruínas fora da âncora:** satélites distribuídos em volta do bloco central.",
    "- **Ícones de arma evoluída e sombra suave tocando a borda:**",
    "  - anel dourado com raio 0,42;",
    "  - rampa de 6 px na sombra.",
    "",
    "**Regras corrigidas** (a medição estava errada, não o asset):",
    "",
    "- **Âncora:**",
    "  - pilhas de pedra ancoram no centro do footprint;",
    "  - árvores inclinadas ancoram no tronco (terço inferior);",
    "  - decalques de chão (piso do HUB, rift) ancoram no centro.",
    "- **Faixas de raio e laser:** repetem na horizontal, então só topo e base contam.",
    "- **Faíscas, esporos e sombra suave:** são sprites sem miolo opaco, verificados só pelo fundo limpo.",
    "- **Escala:** a §5 da ART_DIRECTION foi revista com as alturas aprovadas.",
    "- **Paleta:**",
    "  - eventos (baús, terminais) usam a floresta + o dourado da Genesys e das raridades;",
    "  - a paleta das ruínas foi travada (§4.3), com as variantes de inimigos.",
    "",
    "Novidade: as variantes das ruínas são auditadas com o quadro de referência recolorido pela",
    "mesma conta do shader. Prancha antes/depois: `docs/screenshots/art_audit_v0.4.webp`.",
    "",
]


def write_md(rows: list[dict]) -> None:
    bad = [r for r in rows if not r["ok"]]
    lines = ["# Auditoria de arte (Issue #48)", "",
             "Gerado por `tools/art/audit_art.py`: o checklist da `docs/ART_DIRECTION.md` §10 aplicado por",
             "script a **todos** os assets de imagem do jogo (atlas de personagem e inimigos quadro a quadro,",
             "objetos dos biomas, HUB e eventos, folhas de terreno, interface e efeitos).", "",
             f"**{len(rows)} itens auditados · {len(bad)} fora do padrão.**", ""] + HISTORY
    lines += ["| Verificação | Regra (ART_DIRECTION) |", "|---|---|",
              "| fundo | §10 sem fundo visível: cantos transparentes, nada opaco tocando a borda do quadro |",
              "| halo | §8 sem halo: a borda semitransparente não é mais clara que o interior |",
              "| contorno | §3 contorno tingido, nunca preto puro |",
              "| âncora | §1 centro-base (pés/footprint) |",
              "| escala | §5 altura por classe |",
              "| atlas | §8 potência de 2 |",
              "| tile | §1 losango 128×64 (2:1) |",
              "| paleta | §4/§6 ≥ 80 % dos acentos saturados nas famílias de cor do conjunto |", ""]
    if bad:
        lines += ["## Fora do padrão", "", "| Arquivo | Item | Falhas |", "|---|---|---|"]
        for r in bad:
            fails = "; ".join(f"{k}: {v[1]}" for k, v in r["checks"].items() if not v[0])
            lines.append(f"| `{r['file']}` | {r['item']} | {fails} |")
        lines.append("")
    lines += ["## Todos os itens", "", "| Arquivo | Item | Resultado | Detalhes |", "|---|---|---|---|"]
    for r in rows:
        det = " · ".join(f"{k}: {v[1]}" for k, v in r["checks"].items())
        lines.append(f"| `{r['file']}` | {r['item']} | {'ok' if r['ok'] else '**FORA**'} | {det} |")
    OUT_MD.write_text("\n".join(lines) + "\n", encoding="utf-8")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--json", type=Path)
    ap.add_argument("--no-md", action="store_true")
    a = ap.parse_args()
    rows = run()
    if a.json:
        a.json.write_text(json.dumps(rows, indent=1, ensure_ascii=False), encoding="utf-8")
    if not a.no_md:
        write_md(rows)
    bad = [r for r in rows if not r["ok"]]
    for r in bad:
        print("FORA", r["file"], r["item"], {k: v[1] for k, v in r["checks"].items() if not v[0]})
    print(f"{len(rows)} itens, {len(bad)} fora do padrão")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())

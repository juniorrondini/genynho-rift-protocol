#!/usr/bin/env python3
"""Efeitos de combate pintados proceduralmente (Issue #16/#17): projétil Pulso e impactos.

Saída em assets/effects/ (tiras horizontais de frames, alfa limpo, cores da ART_DIRECTION §6):
  pulse_projectile.png  4 frames 96x48 (aponta para +X; o motor gira)
  pulse_impact.png      8 frames 128x128 (anel achatado 2:1 no chão + faíscas)
  hit_spark.png         6 frames 64x64 (acerto genérico, branco-ciano)
  spore_projectile.png  4 frames 64x40 (esporo de corrupção inimigo: magenta/violeta, nunca azul)
  telegraph_circle.png  256x128 área no chão (2:1)   } canais: R = contorno, G = progresso
  telegraph_line.png    256x64 faixa de investida    } (0 na origem, 1 na borda/ponta), A = máscara
  xp_gems.png           grade 4x4 de 64x88: linhas = pequeno, médio, grande (ciano #46E6FF) e
                        dourado raro; colunas = brilho percorrendo as facetas. Pés (chão) em y=80.
  level_up.png          8 frames 256x128: anel de luz ciano se abrindo no chão (2:1) + centelhas
  orbit_orb.png         6 frames 64x64: orbe orbital (núcleo branco, casca ciano pulsando, loop)
  solar_orb.png         6 frames 64x64: sol da Coroa Solar (#26; coroa laranja com labaredas, loop)
  chain_bolt.png        128x32: corte do raio encadeado (Line2D em modo tile, sem emenda)
  elite_aura.png        8 frames 224x112: aura de elite no chão (anel duplo de runas do rift, gira em loop)
Determinístico (seed fixa).
"""
from __future__ import annotations

import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
FX = ROOT / "assets" / "effects"
SEED = 1612

CORE = np.array([232, 244, 255], dtype=np.float64)   # núcleo do Pulso Genesys
HALO = np.array([61, 139, 255], dtype=np.float64)    # halo
EDGE = np.array([127, 243, 255], dtype=np.float64)   # borda


def _noise(rng: np.random.Generator, h: int, w: int, scale: float) -> np.ndarray:
    """Ruído suave por soma de senos aleatórios (rápido e determinístico)."""
    y, x = np.mgrid[0:h, 0:w].astype(np.float64)
    acc = np.zeros((h, w))
    for _ in range(6):
        a = rng.uniform(0, 2 * math.pi)
        f = rng.uniform(0.6, 1.6) / scale
        acc += np.sin((x * math.cos(a) + y * math.sin(a)) * f + rng.uniform(0, 6.28))
    return 0.5 + acc / 12.0


def _to_img(rgb: np.ndarray, a: np.ndarray) -> Image.Image:
    out = np.zeros(a.shape + (4,))
    out[..., :3] = np.clip(rgb, 0, 255)
    out[..., 3] = np.clip(a, 0, 1) * 255
    return Image.fromarray(out.astype(np.uint8), "RGBA")


def _colorize(intensity: np.ndarray) -> np.ndarray:
    """Rampa de energia: halo azul -> borda ciano -> núcleo quase branco."""
    i = np.clip(intensity, 0, 1)[..., None]
    lo = HALO * (1 - np.clip(i * 2, 0, 1)) + EDGE * np.clip(i * 2, 0, 1)
    hi = EDGE * (1 - np.clip(i * 2 - 1, 0, 1)) + CORE * np.clip(i * 2 - 1, 0, 1)
    return np.where(i < 0.5, lo, hi)


def pulse_projectile(rng: np.random.Generator) -> Image.Image:
    w, h, n = 96, 48, 4
    sheet = Image.new("RGBA", (w * n, h))
    y, x = np.mgrid[0:h, 0:w].astype(np.float64)
    cx, cy = w * 0.68, h / 2
    for f in range(n):
        ph = f / n * 2 * math.pi
        dx, dy = x - cx, y - cy
        r = np.hypot(dx, dy * 1.15)
        orb = np.clip(1 - r / 13.0, 0, 1) ** 1.4
        # cauda de cometa para trás (-X), afinando e ondulando
        back = np.clip(-dx / (w * 0.62), 0, 1)
        wobble = 2.2 * np.sin(back * 9 + ph) * back
        tail_w = 9.0 * (1 - back) + 1.0
        tail = np.clip(1 - np.abs(dy - wobble) / tail_w, 0, 1) * (1 - back) ** 1.3 * (dx < 0)
        # filamentos espiralados em volta do orbe
        ang = np.arctan2(dy, dx)
        fil = np.clip(np.sin(ang * 3 + r * 0.55 - ph * 2) * 0.5 + 0.5, 0, 1) ** 6
        ring = np.clip(1 - np.abs(r - 12.5) / 3.0, 0, 1) * fil
        inten = np.maximum.reduce([orb, tail * 0.75, ring * 0.8])
        alpha = np.clip(inten * 1.6, 0, 1) ** 1.2
        sheet.paste(_to_img(_colorize(inten ** 0.8), alpha), (f * w, 0))
    return sheet


def pulse_impact(rng: np.random.Generator) -> Image.Image:
    s, n = 128, 8
    sheet = Image.new("RGBA", (s * n, s))
    y, x = np.mgrid[0:s, 0:s].astype(np.float64)
    cx, cy = s / 2, s * 0.6
    sparks = [(rng.uniform(0, 2 * math.pi), rng.uniform(0.6, 1.0), rng.uniform(0.6, 1.4)) for _ in range(14)]
    noise = _noise(rng, s, s, 6.0)
    for f in range(n):
        t = (f + 1) / n
        fade = (1 - t) ** 1.3
        # anel no chão (achatado 2:1) expandindo
        rg = np.hypot(x - cx, (y - cy) * 2.0)
        rad = 10 + 44 * t ** 0.7
        ring = np.clip(1 - np.abs(rg - rad) / (6 + 6 * t), 0, 1) * fade * (0.75 + 0.5 * noise)
        # clarão central (só nos primeiros frames)
        flash = np.clip(1 - np.hypot(x - cx, y - cy + 8) / (26 * (1 - t) + 4), 0, 1) ** 1.5 * max(0.0, 1 - t * 2.2)
        # faíscas: traços radiais que sobem e se afastam
        sp = np.zeros((s, s))
        for ang, speed, length in sparks:
            d = (14 + 46 * t * speed)
            px, py = cx + math.cos(ang) * d, cy + math.sin(ang) * d * 0.5 - 18 * t * speed
            ux, uy = math.cos(ang), math.sin(ang) * 0.5
            along = (x - px) * ux + (y - py) * uy
            perp = np.abs(-(x - px) * uy + (y - py) * ux)
            seg = (along < 0) & (along > -7 * length)
            sp = np.maximum(sp, np.clip(1 - perp / 1.4, 0, 1) * seg * (1 + along / (7 * length)) * fade)
        inten = np.maximum.reduce([ring, flash, sp])
        alpha = np.clip(inten * 1.5, 0, 1)
        sheet.paste(_to_img(_colorize(inten), alpha), (f * s, 0))
    return sheet


def hit_spark(rng: np.random.Generator) -> Image.Image:
    s, n = 64, 6
    sheet = Image.new("RGBA", (s * n, s))
    y, x = np.mgrid[0:s, 0:s].astype(np.float64)
    c = s / 2
    rays = [(rng.uniform(0, 2 * math.pi), rng.uniform(0.7, 1.0)) for _ in range(7)]
    for f in range(n):
        t = (f + 1) / n
        fade = (1 - t) ** 1.2
        ang = np.arctan2(y - c, x - c)
        r = np.hypot(x - c, y - c)
        star = np.zeros((s, s))
        for a0, ln in rays:
            da = np.abs(np.angle(np.exp(1j * (ang - a0))))
            reach = (6 + 22 * t ** 0.6) * ln
            star = np.maximum(star, np.clip(1 - da * r / 1.6, 0, 1) * np.clip(1 - r / reach, 0, 1))
        core = np.clip(1 - r / (9 * (1 - t) + 2), 0, 1)
        inten = np.maximum(star, core) * fade
        sheet.paste(_to_img(_colorize(inten ** 0.5), np.clip(inten * 2.2, 0, 1)), (f * s, 0))
    return sheet


SPORE_RIM = np.array([138, 43, 255], dtype=np.float64)    # rift #8A2BFF
SPORE_BODY = np.array([225, 91, 255], dtype=np.float64)   # corrupção #E15BFF
SPORE_CORE = np.array([255, 138, 240], dtype=np.float64)  # núcleo #FF8AF0


def spore_projectile(rng: np.random.Generator) -> Image.Image:
    """Glóbulo de corrupção pulsante com gotículas na cauda. Aponta para +X."""
    w, h, n = 64, 40, 4
    sheet = Image.new("RGBA", (w * n, h))
    y, x = np.mgrid[0:h, 0:w].astype(np.float64)
    cx, cy = w * 0.64, h / 2
    drops = [(rng.uniform(0.25, 0.9), rng.uniform(-0.5, 0.5), rng.uniform(1.6, 3.0)) for _ in range(5)]
    lumps = _noise(rng, h, w, 3.5)
    for f in range(n):
        ph = f / n * 2 * math.pi
        dx, dy = x - cx, y - cy
        squash = 1.0 + 0.08 * math.sin(ph)                  # pulsa (orgânico, não geométrico)
        r = np.hypot(dx * squash, dy / squash) + (lumps - 0.5) * 3.0
        body = np.clip(1 - r / 11.0, 0, 1)
        core = np.clip(1 - np.hypot(dx - 2.5, dy + 2.0) / 5.5, 0, 1) ** 1.5
        trail = np.zeros_like(x)
        for k, (d, off, rad) in enumerate(drops):
            px = cx - 13 - d * 34 - 3 * math.sin(ph + k)
            py = cy + off * 9 * (0.6 + d)
            trail = np.maximum(trail, np.clip(1 - np.hypot(x - px, y - py) / (rad * (1.1 - d * 0.5)), 0, 1) * (1 - d * 0.7))
        # rastro viscoso: afila para trás e ondula, ligando o corpo às gotículas
        back = np.clip(-dx / (w * 0.55), 0, 1)
        sway = 2.0 * np.sin(back * 7 + ph) * back
        smear_w = 7.5 * (1 - back) ** 1.2 + 0.6
        smear = np.clip(1 - np.abs(dy - sway) / smear_w, 0, 1) * (1 - back) ** 1.6 * (dx < 0)
        smear *= 0.75 + 0.5 * (lumps - 0.5)
        inten = np.maximum.reduce([body, trail * 0.9, smear * 0.7])
        t_ = np.clip(inten, 0, 1)[..., None]
        rgb = SPORE_RIM * (1 - np.clip(t_ * 2, 0, 1)) + SPORE_BODY * np.clip(t_ * 2, 0, 1)
        rgb = rgb * (1 - core[..., None]) + SPORE_CORE * core[..., None]
        alpha = np.clip(inten * 2.0, 0, 1) ** 0.9
        sheet.paste(_to_img(rgb, alpha), (f * w, 0))
    return sheet


def telegraph_circle(rng: np.random.Generator) -> Image.Image:
    """Área de impacto no chão, já achatada 2:1. O shader colore e preenche (ART_DIRECTION §7)."""
    w, h = 256, 128
    y, x = np.mgrid[0:h, 0:w].astype(np.float64)
    nx, ny = (x - w / 2 + 0.5) / (w / 2 - 6), (y - h / 2 + 0.5) / (h / 2 - 3)
    r = np.hypot(nx, ny)
    wob = (_noise(rng, h, w, 5.0) - 0.5) * 0.05           # borda levemente orgânica
    edge = 1.0 + wob
    outline = np.clip(1 - np.abs(r - edge * 0.93) / 0.07, 0, 1) ** 1.2
    mask = np.clip((edge - r) / 0.04, 0, 1)
    progress = np.clip(r / edge, 0, 1)
    out = np.zeros((h, w, 4))
    out[..., 0] = outline
    out[..., 1] = progress
    out[..., 3] = mask
    return Image.fromarray((out * 255).astype(np.uint8), "RGBA")


def telegraph_line(rng: np.random.Generator) -> Image.Image:
    """Faixa de investida: origem em x=0, ponta em x=w. Cantos arredondados, ponta em seta suave."""
    w, h = 256, 64
    y, x = np.mgrid[0:h, 0:w].astype(np.float64)
    u = x / (w - 1)
    v = np.abs((y - h / 2 + 0.5) / (h / 2 - 3))
    taper = np.where(u > 0.86, 1 - (u - 0.86) / 0.14 * 0.9, 1.0)   # afina na ponta (seta)
    half = 0.92 * taper
    wob = (_noise(rng, h, w, 6.0) - 0.5) * 0.06
    inside = np.clip((half + wob - v) / 0.08, 0, 1) * np.clip(u / 0.03, 0, 1) * np.clip((1 - u) / 0.02, 0, 1)
    outline = np.clip(1 - np.abs(v - (half + wob - 0.06)) / 0.09, 0, 1) * inside
    chev = np.clip(1 - np.abs(((u * 7 - v * 0.9) % 1.0) - 0.5) / 0.08, 0, 1) * 0.35 * inside   # setas internas
    out = np.zeros((h, w, 4))
    out[..., 0] = np.maximum(outline, chev)
    out[..., 1] = u
    out[..., 3] = inside
    return Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8), "RGBA")


GEM_CYAN = [np.array(c, dtype=np.float64) for c in ((14, 92, 140), (31, 168, 214), (70, 230, 255), (201, 251, 255))]
GEM_GOLD = [np.array(c, dtype=np.float64) for c in ((154, 90, 10), (232, 162, 31), (255, 216, 74), (255, 243, 176))]
OUTLINE = np.array([20, 19, 31], dtype=np.float64)   # contorno tingido (ART_DIRECTION §3)


def _gem(w: int, h: int, half_w: float, top: float, bottom: float, pal, shine: float, glow: float) -> Image.Image:
    """Fragmento de cristal facetado (bipirâmide vista de 3/4) com sombra de contato no chão.

    Facetas sombreadas pela luz do canto superior esquerdo; `shine` (0..1) é a posição da faixa de
    brilho que percorre o cristal. Pintado em 4x e reduzido (bordas suaves).
    """
    ss = 4
    W, H = w * ss, h * ss
    y, x = np.mgrid[0:H, 0:W].astype(np.float64) / ss
    cx, ground = w / 2, h - 8.0
    base_y = ground - 9.0                  # ponta de baixo flutua sobre o chão
    ridge_y = base_y - bottom              # cintura (aresta horizontal)
    top_y = ridge_y - top
    dx = x - cx
    # silhueta: losango alongado (cima mais longo que baixo), levemente torto (lascado)
    up = (y <= ridge_y)
    k_up = np.clip((y - top_y) / max(top, 1e-6), 0, 1)
    k_dn = np.clip((base_y - y) / max(bottom, 1e-6), 0, 1)
    half = np.where(up, half_w * k_up ** 0.9, half_w * k_dn ** 1.1)
    lean = 0.12 * (ridge_y - y)            # inclinação leve para não ficar simétrico demais
    d = np.abs(dx - lean * up) - half
    span = ((y >= top_y - 0.4) & (y <= base_y + 0.4)).astype(np.float64)   # só na altura do cristal
    inside = np.clip(-d * 1.2, 0, 1) * span
    edge = np.clip(1 - np.abs(d + 0.5) / 0.9, 0, 1) * span
    # facetas: 4 tons conforme lado e metade + aresta central clara
    left = dx - lean * up < 0
    tone = np.where(up, np.where(left, 3, 2), np.where(left, 1, 0)).astype(np.float64)
    col = np.zeros(x.shape + (3,))
    for i in range(4):
        col += (tone == i)[..., None] * pal[i]
    ridge = np.clip(1 - np.abs(dx - lean * up) / 0.6, 0, 1) * up * 0.5
    col = col * (1 - ridge[..., None]) + pal[3] * ridge[..., None]
    band_pos = top_y + (base_y - top_y) * (shine * 1.6 - 0.3)
    band = np.clip(1 - np.abs((y - band_pos) + dx * 0.8) / 2.2, 0, 1) * 0.75
    col = col * (1 - band[..., None]) + np.array([255.0, 255.0, 255.0]) * band[..., None]
    col = col * (1 - edge[..., None] * 0.85) + OUTLINE * edge[..., None] * 0.85
    a_gem = np.clip(inside + edge, 0, 1)
    # halo de luz própria + sombra de contato achatada
    r_glow = np.hypot(dx / (half_w * 2.2), (y - (top_y + ridge_y) / 2) / (top * 1.4))
    a_glow = np.clip(1 - r_glow, 0, 1) ** 2 * glow
    shadow = np.clip(1 - np.hypot(dx / (half_w * 1.3), (y - ground) / 3.2), 0, 1) * 0.45
    a = np.maximum.reduce([a_gem, a_glow, shadow])
    glow_col = pal[2] * (a_glow > shadow)[..., None] + OUTLINE * (a_glow <= shadow)[..., None]
    rgb = np.where((a_gem > 0)[..., None], col, glow_col)
    img = _to_img(rgb, a).resize((w, h), Image.LANCZOS)
    return img


def xp_gems(rng: np.random.Generator) -> Image.Image:
    cw, ch, frames = 64, 88, 4
    tiers = [(8.0, 19, 12, GEM_CYAN, 0.6), (10.0, 24, 14, GEM_CYAN, 0.7), (13.0, 31, 18, GEM_CYAN, 0.8),
             (13.0, 31, 18, GEM_GOLD, 0.85)]
    sheet = Image.new("RGBA", (cw * frames, ch * len(tiers)))
    for row, (hw, top, bottom, pal, glow) in enumerate(tiers):
        for f in range(frames):
            sheet.paste(_gem(cw, ch, hw, top, bottom, pal, f / frames, glow), (f * cw, row * ch))
    rng.random()  # consome o RNG de forma estável (próximos efeitos não dependem da arte da gema)
    return sheet


def level_up(rng: np.random.Generator) -> Image.Image:
    w, h, n = 256, 128, 8
    sheet = Image.new("RGBA", (w * n, h))
    y, x = np.mgrid[0:h, 0:w].astype(np.float64)
    nx, ny = (x - w / 2 + 0.5) / (w / 2 - 4), (y - h / 2 + 0.5) / (h / 2 - 2)
    r = np.hypot(nx, ny)
    sparks = [(rng.uniform(0, 2 * math.pi), rng.uniform(0.5, 1.0), rng.uniform(1.5, 3.0)) for _ in range(14)]
    for f in range(n):
        u = (f + 1) / n
        rad = 0.25 + 0.72 * (1 - (1 - u) ** 2)
        thick = 0.16 * (1 - u) + 0.03
        ring = np.clip(1 - np.abs(r - rad) / thick, 0, 1) ** 1.3
        inner = np.clip(1 - r / rad, 0, 1) ** 2 * 0.35 * (1 - u)
        sp = np.zeros_like(r)
        for a, d, s in sparks:
            sr = rad * d
            px = w / 2 + math.cos(a) * sr * (w / 2 - 4)
            py = h / 2 + math.sin(a) * sr * (h / 2 - 2) - u * 18 * d
            sp = np.maximum(sp, np.clip(1 - np.hypot(x - px, (y - py) * 1.6) / s, 0, 1))
        inten = np.maximum.reduce([ring * (1 - u * 0.6), inner, sp * (1 - u * 0.5)])
        sheet.paste(_to_img(_colorize(inten * 0.6 + 0.4 * ring), np.clip(inten * 1.4, 0, 1)), (f * w, 0))
    return sheet


RIFT_DEEP = np.array([0x8A, 0x2B, 0xFF], float)
RIFT_HOT = np.array([0xFF, 0x2B, 0xD6], float)
RIFT_CORE = np.array([0xFF, 0xB3, 0xF2], float)


def elite_aura(rng: np.random.Generator) -> Image.Image:
    """Aura de elite no chão: anel duplo de runas que gira (loop fecha: 8 quadros = 1/6 de volta)."""
    w, h, n = 224, 112, 8
    sheet = Image.new("RGBA", (w * n, h))
    y, x = np.mgrid[0:h, 0:w].astype(np.float64)
    nx, ny = (x - w / 2 + 0.5) / (w / 2 - 6), (y - h / 2 + 0.5) / (h / 2 - 3)
    r = np.hypot(nx, ny)
    ang = np.arctan2(ny, nx)
    segs = 6
    jitter = rng.uniform(-0.05, 0.05, segs)
    for f in range(n):
        ph = f / n * 2 * math.pi / segs
        outer = np.clip(1 - np.abs(r - 0.92) / 0.07, 0, 1) ** 1.2
        # traços (runas) no anel de dentro, girando no sentido contrário
        t = (ang - ph) * segs / (2 * math.pi)
        k = np.floor(t).astype(int) % segs
        frac = t - np.floor(t)
        dash = ((frac > 0.12 + jitter[k]) & (frac < 0.62 + jitter[k])).astype(float)
        inner = np.clip(1 - np.abs(r - 0.74) / 0.055, 0, 1) ** 1.2 * dash
        # pontas que orbitam no anel de fora
        t2 = (ang + ph * 1.0) * segs / (2 * math.pi)
        tick = np.clip(1 - np.abs(t2 - np.round(t2)) / 0.08, 0, 1) * np.clip(1 - np.abs(r - 0.92) / 0.14, 0, 1)
        breath = 0.85 + 0.15 * math.cos(f / n * 2 * math.pi)
        fill = np.clip(1 - r / 0.9, 0, 1) ** 1.6 * 0.28 * breath
        inten = np.maximum.reduce([outer * 0.85, inner, tick, fill])
        i = inten[..., None]
        rgb = np.where(i < 0.5, RIFT_DEEP + (RIFT_HOT - RIFT_DEEP) * (i / 0.5), RIFT_HOT + (RIFT_CORE - RIFT_HOT) * ((i - 0.5) / 0.5))
        a = np.clip(inten * 1.3, 0, 1) * (r < 1.0)
        sheet.paste(_to_img(rgb, a), (f * w, 0))
    return sheet



def orbit_orb(rng: np.random.Generator) -> Image.Image:
    """Orbe orbital: esfera de energia com núcleo branco e casca ciano que pulsa (6 quadros, loop)."""
    w = h = 64
    n = 6
    sheet = Image.new("RGBA", (w * n, h))
    y, x = np.mgrid[0:h, 0:w].astype(np.float64)
    r = np.hypot(x - w / 2 + 0.5, y - h / 2 + 0.5) / (w / 2)
    ang = np.arctan2(y - h / 2, x - w / 2)
    for f in range(n):
        ph = f / n * 2 * math.pi
        swirl = 0.5 + 0.5 * np.sin(ang * 3 + ph + r * 6)
        shell = np.clip(1 - np.abs(r - 0.42) / (0.12 + 0.03 * math.sin(ph)), 0, 1) * (0.7 + 0.3 * swirl)
        core = np.clip(1 - r / 0.3, 0, 1) ** 1.5
        halo = np.clip(1 - r / 0.95, 0, 1) ** 2.2 * 0.55
        inten = np.clip(np.maximum.reduce([shell, core * 1.1, halo]), 0, 1)
        sheet.paste(_to_img(_colorize(inten), np.clip(inten * 1.3, 0, 1)), (f * w, 0))
    return sheet


def chain_bolt(rng: np.random.Generator) -> Image.Image:
    """Textura do raio encadeado (Line2D, modo tile): corte transversal com núcleo branco, borda
    ciano e halo; ruído ao longo do comprimento para cintilar."""
    w, h = 128, 32
    y, x = np.mgrid[0:h, 0:w].astype(np.float64)
    t = np.abs(y - h / 2 + 0.5) / (h / 2)
    flick = 0.8 + 0.2 * np.sin(x / w * 2 * math.pi * 3)   # periódico: a textura repete sem emenda
    core = np.clip(1 - t / 0.18, 0, 1)
    edge = np.clip(1 - t / 0.5, 0, 1) ** 1.5 * 0.8
    halo = np.clip(1 - t, 0, 1) ** 2.5 * 0.5
    inten = np.clip(np.maximum.reduce([core, edge * flick, halo]), 0, 1)
    return _to_img(_colorize(inten), np.clip(inten * 1.4, 0, 1))


# ----------------------------------------------------------------- chefe (Issues #28/#29)
BOSS_HALO = np.array([90.0, 20.0, 140.0])
BOSS_EDGE = np.array([225.0, 91.0, 255.0])
BOSS_CORE = np.array([255.0, 232.0, 250.0])


def _rift_colorize(intensity: np.ndarray) -> np.ndarray:
    """Rampa da corrupção: halo violeta -> borda magenta -> núcleo quase branco."""
    i = np.clip(intensity, 0, 1)[..., None]
    lo = BOSS_HALO * (1 - np.clip(i * 2, 0, 1)) + BOSS_EDGE * np.clip(i * 2, 0, 1)
    hi = BOSS_EDGE * (1 - np.clip(i * 2 - 1, 0, 1)) + BOSS_CORE * np.clip(i * 2 - 1, 0, 1)
    return np.where(i < 0.5, lo, hi)


def telegraph_cone(rng: np.random.Generator) -> Image.Image:
    """Cone de aviso (laser): ápice em (0, h/2), abre 60° para +x. Mesma codificação do círculo:
    R = contorno, G = progresso (distância ao ápice), A = máscara. O jogo gira e achata no chão."""
    w, h = 256, 304   # meia-altura >= w·tan(30°): o cone inteiro cabe
    y, x = np.mgrid[0:h, 0:w].astype(np.float64)
    u = x / (w - 1)
    ang = np.arctan2(y - h / 2 + 0.5, np.maximum(x, 0.5))
    half = math.radians(30.0)
    wob = (_noise(rng, h, w, 6.0) - 0.5) * 0.04
    side = np.clip((half - np.abs(ang)) / 0.05, 0, 1)
    far = np.clip((1.0 + wob - u) / 0.03, 0, 1)
    inside = side * far * np.clip(u / 0.02, 0, 1)
    rim_side = np.clip(1 - np.abs(np.abs(ang) - (half - 0.03)) / 0.035, 0, 1)
    rim_far = np.clip(1 - np.abs(u - (0.97 + wob)) / 0.03, 0, 1)
    outline = np.maximum(rim_side, rim_far) * inside
    out = np.zeros((h, w, 4))
    out[..., 0] = outline
    out[..., 1] = u
    out[..., 3] = inside
    return Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8), "RGBA")


def laser_beam(rng: np.random.Generator) -> Image.Image:
    """Feixe do núcleo (Line2D em tile): corte transversal magenta com núcleo branco; pulsos
    periódicos no comprimento (repete sem emenda)."""
    w, h = 128, 48
    y, x = np.mgrid[0:h, 0:w].astype(np.float64)
    t = np.abs(y - h / 2 + 0.5) / (h / 2)
    flick = 0.75 + 0.25 * np.sin(x / w * 2 * math.pi * 2)
    core = np.clip(1 - t / 0.2, 0, 1)
    edge = np.clip(1 - t / 0.55, 0, 1) ** 1.4 * 0.85
    halo = np.clip(1 - t, 0, 1) ** 2.2 * 0.55
    inten = np.clip(np.maximum.reduce([core, edge * flick, halo]), 0, 1)
    return _to_img(_rift_colorize(inten), np.clip(inten * 1.4, 0, 1))


def shockwave_ring(rng: np.random.Generator) -> Image.Image:
    """Onda de choque do pisão no chão (2:1): anel claro com estilhaços; o jogo escala e esmaece."""
    w, h = 256, 128
    y, x = np.mgrid[0:h, 0:w].astype(np.float64)
    nx, ny = (x - w / 2 + 0.5) / (w / 2 - 4), (y - h / 2 + 0.5) / (h / 2 - 2)
    r = np.hypot(nx, ny)
    ang = np.arctan2(ny, nx)
    shards = 0.6 + 0.4 * np.abs(np.sin(ang * 9 + rng.uniform(0, 6.28)))
    ring = np.clip(1 - np.abs(r - 0.86) / 0.1, 0, 1) ** 1.3 * shards
    inner = np.clip(1 - np.abs(r - 0.7) / 0.2, 0, 1) ** 2 * 0.35
    inten = np.clip(np.maximum(ring, inner), 0, 1) * (r < 1.0)
    return _to_img(_rift_colorize(inten), np.clip(inten * 1.3, 0, 1))


def crystal_shard(rng: np.random.Generator) -> Image.Image:
    """Cristal de corrupção que cai do alto (fase 2): prisma facetado magenta, ponta para baixo,
    com brilho de energia; pintado em 4x."""
    ss = 4
    w, h = 64, 128
    W, H = w * ss, h * ss
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    cx = W / 2
    top, mid, tip = H * 0.06, H * 0.62, H * 0.97
    hw = W * 0.3
    left = [(cx, top), (cx - hw, H * 0.2), (cx - hw * 0.8, mid), (cx, tip)]
    right = [(cx, top), (cx + hw, H * 0.2), (cx + hw * 0.8, mid), (cx, tip)]
    d.polygon(left, fill=(178, 60, 255, 255))      # face iluminada (luz do canto superior esquerdo)
    d.polygon(right, fill=(92, 24, 150, 255))      # face em sombra
    d.polygon([(cx, top), (cx - hw * 0.45, H * 0.2), (cx, H * 0.5)], fill=(255, 150, 245, 255))
    d.line([(cx, top), (cx, tip)], fill=(255, 220, 250, 255), width=2 * ss)
    d.line(left + [left[0]], fill=(20, 19, 31, 255), width=2 * ss)
    d.line(right, fill=(20, 19, 31, 255), width=2 * ss)
    glow = im.filter(ImageFilter.GaussianBlur(6 * ss))
    base = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    base.alpha_composite(Image.eval(glow, lambda v: v // 2))
    base.alpha_composite(im)
    return base.convert("RGBa").resize((w, h), Image.Resampling.LANCZOS).convert("RGBA")


def rift_portal(rng: np.random.Generator) -> Image.Image:
    """Portal do Rift no chão da arena (2:1): espiral magenta girando (8 quadros, 1/3 de volta com
    simetria de 3 braços = loop fechado) e borda de runas."""
    w, h, n = 256, 128, 8
    sheet = Image.new("RGBA", (w * n, h))
    y, x = np.mgrid[0:h, 0:w].astype(np.float64)
    nx, ny = (x - w / 2 + 0.5) / (w / 2 - 4), (y - h / 2 + 0.5) / (h / 2 - 2)
    r = np.hypot(nx, ny)
    ang = np.arctan2(ny, nx)
    for f in range(n):
        ph = f / n * 2 * math.pi / 3
        spiral = 0.5 + 0.5 * np.sin(3 * (ang - ph) + r * 9.0)
        disk = np.clip(1 - r / 0.82, 0, 1) ** 0.6
        swirl = disk * (0.35 + 0.65 * spiral) * (0.6 + 0.4 * np.clip(1 - r / 0.3, 0, 1))
        rim = np.clip(1 - np.abs(r - 0.88) / 0.06, 0, 1)
        runes = rim * (0.6 + 0.4 * (np.sin((ang + ph) * 12) > 0.3))
        hole = np.clip(1 - r / 0.16, 0, 1) ** 2
        inten = np.clip(np.maximum.reduce([swirl, runes, hole * 1.2]), 0, 1)
        sheet.paste(_to_img(_rift_colorize(inten), np.clip(inten * 1.25, 0, 1) * (r < 1.0)), (f * w, 0))
    return sheet


def corruption_wall(rng: np.random.Generator) -> Image.Image:
    """Muralha de corrupção da arena (2:1): faixa de chamas magenta na borda, veios para fora.
    O jogo escala para o raio atual (fase 3 encolhe a arena)."""
    w, h = 512, 256
    y, x = np.mgrid[0:h, 0:w].astype(np.float64)
    nx, ny = (x - w / 2 + 0.5) / (w / 2 - 4), (y - h / 2 + 0.5) / (h / 2 - 2)
    r = np.hypot(nx, ny)
    ang = np.arctan2(ny, nx)
    flame = 0.5 + 0.5 * np.sin(ang * 24 + np.sin(ang * 7) * 2)
    band = np.clip(1 - np.abs(r - 0.93) / (0.035 + 0.025 * flame), 0, 1) ** 1.2
    veins = (np.clip(1 - np.abs(np.sin(ang * 36 + r * 14)) / 0.12, 0, 1) * np.clip((r - 0.86) / 0.06, 0, 1)
             * np.clip((1.0 - r) / 0.05, 0, 1) * 0.6)
    inten = np.clip(np.maximum(band, veins), 0, 1) * (r < 1.0)
    return _to_img(_rift_colorize(inten), np.clip(inten * 1.3, 0, 1))


SOLAR_HALO = np.array([190.0, 40.0, 10.0])
SOLAR_EDGE = np.array([255.0, 140.0, 40.0])
SOLAR_CORE = np.array([255.0, 246.0, 210.0])


def solar_orb(rng: np.random.Generator) -> Image.Image:
    """Sol da Coroa Solar (#26): núcleo branco-amarelo, coroa laranja com labaredas girando
    (6 quadros, loop), mesma escala do orbe orbital."""
    w = h = 64
    n = 6
    sheet = Image.new("RGBA", (w * n, h))
    y, x = np.mgrid[0:h, 0:w].astype(np.float64)
    r = np.hypot(x - w / 2 + 0.5, y - h / 2 + 0.5) / (w / 2)
    ang = np.arctan2(y - h / 2, x - w / 2)
    for f in range(n):
        ph = f / n * 2 * math.pi
        flares = 0.5 + 0.5 * np.sin(ang * 7 - ph * 2 + np.sin(ang * 3 + ph) * 0.8)
        corona = np.clip(1 - (r - 0.34) / (0.22 + 0.2 * flares), 0, 1)
        core = np.clip(1 - r / 0.36, 0, 1) ** 1.2
        halo = np.clip(1 - r / 0.98, 0, 1) ** 2.4 * 0.5
        inten = np.clip(np.maximum.reduce([corona * 0.75, core * 1.15, halo]), 0, 1)
        i = inten[..., None]
        lo = SOLAR_HALO * (1 - np.clip(i * 2, 0, 1)) + SOLAR_EDGE * np.clip(i * 2, 0, 1)
        hi = SOLAR_EDGE * (1 - np.clip(i * 2 - 1, 0, 1)) + SOLAR_CORE * np.clip(i * 2 - 1, 0, 1)
        sheet.paste(_to_img(np.where(i < 0.5, lo, hi), np.clip(inten * 1.35, 0, 1)), (f * w, 0))
    return sheet


def main() -> int:
    FX.mkdir(parents=True, exist_ok=True)
    rng = np.random.default_rng(SEED)
    pulse_projectile(rng).save(FX / "pulse_projectile.png", optimize=True)
    pulse_impact(rng).save(FX / "pulse_impact.png", optimize=True)
    hit_spark(rng).save(FX / "hit_spark.png", optimize=True)
    spore_projectile(rng).save(FX / "spore_projectile.png", optimize=True)
    telegraph_circle(rng).save(FX / "telegraph_circle.png", optimize=True)
    telegraph_line(rng).save(FX / "telegraph_line.png", optimize=True)
    xp_gems(rng).save(FX / "xp_gems.png", optimize=True)
    level_up(rng).save(FX / "level_up.png", optimize=True)
    elite_aura(rng).save(FX / "elite_aura.png", optimize=True)
    orbit_orb(rng).save(FX / "orbit_orb.png", optimize=True)
    chain_bolt(rng).save(FX / "chain_bolt.png", optimize=True)
    telegraph_cone(rng).save(FX / "telegraph_cone.png", optimize=True)
    laser_beam(rng).save(FX / "laser_beam.png", optimize=True)
    shockwave_ring(rng).save(FX / "shockwave_ring.png", optimize=True)
    crystal_shard(rng).save(FX / "crystal_shard.png", optimize=True)
    rift_portal(rng).save(FX / "rift_portal.png", optimize=True)
    corruption_wall(rng).save(FX / "corruption_wall.png", optimize=True)
    solar_orb(rng).save(FX / "solar_orb.png", optimize=True)   # #26 (depois dos demais: não muda o RNG deles)
    print("vfx ok")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

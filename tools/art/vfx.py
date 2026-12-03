#!/usr/bin/env python3
"""Efeitos de combate pintados proceduralmente (Issue #16/#17): projétil Pulso e impactos.

Saída em assets/effects/ (tiras horizontais de frames, alfa limpo, cores da ART_DIRECTION §6):
  pulse_projectile.png  4 frames 96x48 (aponta para +X; o motor gira)
  pulse_impact.png      8 frames 128x128 (anel achatado 2:1 no chão + faíscas)
  hit_spark.png         6 frames 64x64 (acerto genérico, branco-ciano)
  spore_projectile.png  4 frames 64x40 (esporo de corrupção inimigo: magenta/violeta, nunca azul)
  telegraph_circle.png  256x128 área no chão (2:1)   } canais: R = contorno, G = progresso
  telegraph_line.png    256x64 faixa de investida    } (0 na origem, 1 na borda/ponta), A = máscara
Determinístico (seed fixa).
"""
from __future__ import annotations

import math
from pathlib import Path

import numpy as np
from PIL import Image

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


def main() -> int:
    FX.mkdir(parents=True, exist_ok=True)
    rng = np.random.default_rng(SEED)
    pulse_projectile(rng).save(FX / "pulse_projectile.png", optimize=True)
    pulse_impact(rng).save(FX / "pulse_impact.png", optimize=True)
    hit_spark(rng).save(FX / "hit_spark.png", optimize=True)
    spore_projectile(rng).save(FX / "spore_projectile.png", optimize=True)
    telegraph_circle(rng).save(FX / "telegraph_circle.png", optimize=True)
    telegraph_line(rng).save(FX / "telegraph_line.png", optimize=True)
    print("vfx ok")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

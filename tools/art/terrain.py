#!/usr/bin/env python3
"""Tileset da Floresta Corrompida: texturas pintadas periódicas -> losangos 2:1 + transições.

Uso: .venv/Scripts/python tools/art/terrain.py [--biome forest|ruins] [--preview <png>]

Ruínas Digitais (Issue #49, `--biome ruins`): mesmas camadas e o mesmo TileSet, outros materiais —
poeira de concreto (base), placas técnicas com trilhas de circuito (na camada dominante, a do musgo),
líquen frio (nos salões, a camada da pedra) e anomalia magenta com blocos de glitch (no lugar da corrupção).

Skills aplicadas
- seamless-isometric-terrain: mesma forma de losango em todos os tiles (128x64), seed fixa por
  conjunto, superfície varia só por material. Sem emendas *por construção*: cada tile é a
  projeção 2:1 do trecho (c mod 8, r mod 8) de uma textura de mundo periódica.
- autotiling-transitions: transição por cantos (Wang 16 casos). O terreno é definido nos
  vértices da grade; máscara = bilinear(cantos) + ruído contínuo no mundo -> bordas
  orgânicas idênticas dos dois lados de qualquer aresta. Lookup `config -> bloco do atlas`
  é fixo (calculado no carregamento do jogo).

Saída (assets/tilesets/forest/):
  base_<terreno>.png      8x8 tiles (1024x512) — terreno opaco (com sangria de 1px)
  overlay_<terreno>.png   15 configs de cantos x 64 posições (4096x2048), alpha
  terrain.json            metadados (tamanhos, ordem dos cantos, blocos)
"""
from __future__ import annotations

import argparse
import json
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "tilesets" / "forest"
PPU = 128            # px de textura de mundo por unidade (tile)
P = 8                # período em tiles
SIZE = P * PPU       # 1024
TW, TH = 128, 64
SEED = 20261203


# ---------------------------------------------------------------- ruído periódico
def pnoise(rng: np.random.Generator, feature_px: float, aniso: float = 1.0, angle: float = 0.0) -> np.ndarray:
    """Ruído gaussiano filtrado em frequência (periódico em SIZE). Retorna [0,1]."""
    white = rng.standard_normal((SIZE, SIZE))
    f = np.fft.fftfreq(SIZE)
    fx, fy = np.meshgrid(f, f)
    ca, sa = math.cos(angle), math.sin(angle)
    rx = fx * ca + fy * sa
    ry = (-fx * sa + fy * ca) * aniso
    sigma = 1.0 / (feature_px * 2.0)
    filt = np.exp(-(rx ** 2 + ry ** 2) / (2 * sigma ** 2))
    n = np.real(np.fft.ifft2(np.fft.fft2(white) * filt))
    n = (n - n.mean()) / (n.std() + 1e-9)
    return np.clip(0.5 + n * 0.18, 0.0, 1.0)


def fbm(rng, base_px: float, octaves: int = 4, gain: float = 0.5) -> np.ndarray:
    acc = np.zeros((SIZE, SIZE))
    amp, tot, feat = 1.0, 0.0, base_px
    for _ in range(octaves):
        acc += amp * pnoise(rng, feat)
        tot += amp
        amp *= gain
        feat /= 2.0
    return acc / tot


def hexc(h: str) -> np.ndarray:
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], dtype=np.float64)


def ramp(v: np.ndarray, stops: list[tuple[float, str]]) -> np.ndarray:
    pos = np.array([s[0] for s in stops])
    cols = np.stack([hexc(s[1]) for s in stops])
    out = np.zeros(v.shape + (3,))
    for ch in range(3):
        out[..., ch] = np.interp(v, pos, cols[:, ch])
    return out


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


# ---------------------------------------------------------------- pintura em espaço de tela
def s2w(dx: float, dy: float) -> tuple[float, float]:
    """Deslocamento em px de tela -> px de textura de mundo (inverso da projeção 2:1)."""
    return dx + 2.0 * dy, 2.0 * dy - dx


class WrapPainter:
    """Desenha formas definidas em espaço de tela sobre a textura de mundo, com wrap periódico."""

    def __init__(self):
        self.img = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.img)

    def poly(self, wx: float, wy: float, pts_screen: list[tuple[float, float]], rgba) -> None:
        pts = [s2w(x, y) for x, y in pts_screen]
        for ox in (-SIZE, 0, SIZE):
            for oy in (-SIZE, 0, SIZE):
                self.d.polygon([(wx + x + ox, wy + y + oy) for x, y in pts], fill=rgba)

    def ellipse(self, wx, wy, rx_s, ry_s, rgba, cx_s=0.0, cy_s=0.0, n=14):
        pts = [(cx_s + rx_s * math.cos(2 * math.pi * k / n), cy_s + ry_s * math.sin(2 * math.pi * k / n)) for k in range(n)]
        self.poly(wx, wy, pts, rgba)


def composite(base: np.ndarray, layer: Image.Image) -> np.ndarray:
    lay = np.asarray(layer, dtype=np.float64)
    a = lay[..., 3:4] / 255.0
    return base * (1 - a) + lay[..., :3] * a


# ---------------------------------------------------------------- materiais
def tex_moss(rng) -> np.ndarray:
    low, mid, hi = fbm(rng, 260, 3), fbm(rng, 60, 3), pnoise(rng, 6)
    brush = pnoise(rng, 14, aniso=5.0, angle=0.5)
    v = 0.55 * low + 0.3 * mid + 0.15 * hi
    col = ramp(v, [(0.25, "#1B302E"), (0.42, "#24413F"), (0.52, "#2F5650"), (0.62, "#3A6A5D"), (0.78, "#4C7D6B")])
    col *= (0.93 + 0.14 * brush)[..., None]
    # manchas de musgo mais claro (luz filtrada pelas copas)
    light = smoothstep(0.6, 0.75, fbm(rng, 180, 2))
    col = col * (1 - 0.25 * light[..., None]) + hexc("#5E9479") * 0.25 * light[..., None]
    p = WrapPainter()
    cluster = fbm(rng, 120, 2)
    placed = 0
    while placed < 1100:  # tufos de grama/musgo em pé, agrupados por ruído
        wx, wy = rng.uniform(0, SIZE, 2)
        if rng.random() > smoothstep(0.42, 0.62, cluster[int(wy) % SIZE, int(wx) % SIZE]):
            continue
        placed += 1
        blades = rng.integers(3, 7)
        base_c = (28, 58, 52, 255)
        for b in range(blades):
            bx = rng.normal(0, 3.2)
            h = rng.uniform(5, 11)
            lean = rng.normal(0, 2.2)
            w = rng.uniform(1.0, 1.8)
            tip = tuple(int(c) for c in hexc(rng.choice(["#4F8A72", "#5E9C7E", "#78B89A"]))) + (255,)
            p.poly(wx, wy, [(bx - w, 0), (bx + w, 0), (bx + lean, -h)], base_c)
            p.poly(wx, wy, [(bx - w * 0.5, -h * 0.45), (bx + w * 0.5, -h * 0.45), (bx + lean, -h)], tip)
    for _ in range(90):  # esporos luminosos raros
        wx, wy = rng.uniform(0, SIZE, 2)
        p.ellipse(wx, wy, 1.6, 1.2, (124, 255, 178, 220))
    glow = p.img.filter(ImageFilter.GaussianBlur(0))
    return composite(col, glow)


def tex_dirt(rng) -> np.ndarray:
    low, mid, hi = fbm(rng, 220, 3), fbm(rng, 40, 3), pnoise(rng, 5)
    brush = pnoise(rng, 12, aniso=4.0, angle=-0.4)
    v = 0.5 * low + 0.35 * mid + 0.15 * hi
    col = ramp(v, [(0.25, "#33281F"), (0.42, "#4A3A33"), (0.55, "#5A463B"), (0.7, "#6B5446"), (0.85, "#7E6553")])
    col *= (0.92 + 0.16 * brush)[..., None]
    p = WrapPainter()
    cluster = fbm(rng, 90, 2)
    placed = 0
    while placed < 300:  # pedrinhas agrupadas: sombra, corpo, luz superior-esquerda
        wx, wy = rng.uniform(0, SIZE, 2)
        if rng.random() > smoothstep(0.5, 0.7, cluster[int(wy) % SIZE, int(wx) % SIZE]):
            continue
        placed += 1
        r = rng.uniform(1.6, 4.2)
        tone = rng.uniform(0.85, 1.15)
        body = tuple(int(min(255, c * tone)) for c in hexc("#6E7893")) + (255,)
        p.ellipse(wx, wy, r * 1.15, r * 0.6, (22, 18, 16, 150), cx_s=0.8, cy_s=0.9)
        p.ellipse(wx, wy, r, r * 0.62, body)
        p.ellipse(wx, wy, r * 0.5, r * 0.28, (168, 178, 200, 230), cx_s=-r * 0.3, cy_s=-r * 0.2)
    for _ in range(35):  # raízes finas (curvas no plano do chão)
        wx, wy = rng.uniform(0, SIZE, 2)
        ang = rng.uniform(0, 2 * math.pi)
        x, y = 0.0, 0.0
        width = rng.uniform(1.5, 3.0)
        for _k in range(rng.integers(8, 16)):
            ang += rng.normal(0, 0.35)
            nx, ny = x + math.cos(ang) * 9, y + math.sin(ang) * 9
            for ox in (-SIZE, 0, SIZE):
                for oy in (-SIZE, 0, SIZE):
                    p.d.line([(wx + x + ox, wy + y + oy), (wx + nx + ox, wy + ny + oy)], fill=(43, 32, 38, 255), width=int(width + 1))
                    p.d.line([(wx + x + ox - 1, wy + y + oy - 1), (wx + nx + ox - 1, wy + ny + oy - 1)], fill=(92, 72, 80, 255), width=max(1, int(width * 0.4)))
            x, y = nx, ny
            width *= 0.93
    return composite(col, p.img)


def tex_corrupt(rng) -> tuple[np.ndarray, np.ndarray]:
    low, mid = fbm(rng, 200, 3), fbm(rng, 45, 3)
    v = 0.6 * low + 0.4 * mid
    col = ramp(v, [(0.25, "#1A0F22"), (0.45, "#2B1838"), (0.6, "#3A1F4A"), (0.8, "#4C2A60")])
    ridged = 1.0 - np.abs(2.0 * fbm(rng, 150, 4, 0.55) - 1.0)
    veins = smoothstep(0.91, 0.965, ridged)
    core = smoothstep(0.955, 0.99, ridged)
    glow_src = Image.fromarray((veins * 255).astype(np.uint8))
    tiled = Image.new("L", (SIZE * 3, SIZE * 3))
    for i in range(3):
        for j in range(3):
            tiled.paste(glow_src, (i * SIZE, j * SIZE))
    glow = np.asarray(tiled.filter(ImageFilter.GaussianBlur(9)), dtype=np.float64)[SIZE:2 * SIZE, SIZE:2 * SIZE] / 255.0
    col = col + hexc("#B23CFF") * 0.55 * glow[..., None]
    col = col * (1 - veins[..., None]) + hexc("#B23CFF") * veins[..., None]
    col = col * (1 - core[..., None]) + hexc("#FF8AF0") * core[..., None]
    p = WrapPainter()
    for _ in range(60):  # bolhas
        wx, wy = rng.uniform(0, SIZE, 2)
        r = rng.uniform(1.5, 3.5)
        p.ellipse(wx, wy, r, r * 0.8, (225, 91, 255, 200))
        p.ellipse(wx, wy, r * 0.4, r * 0.3, (255, 220, 250, 230), cx_s=-r * 0.3, cy_s=-r * 0.3)
    return composite(np.clip(col, 0, 255), p.img), glow


def worley(rng, n_points: int) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Voronoi periódico (toro SIZE): F1, F2 e id da célula mais próxima."""
    pts = rng.uniform(0, SIZE, (n_points, 2))
    f1 = np.full((SIZE, SIZE), 1e9)
    f2 = np.full((SIZE, SIZE), 1e9)
    cid = np.zeros((SIZE, SIZE), dtype=np.int32)
    xs = np.arange(SIZE, dtype=np.float64) + 0.5
    for y0 in range(0, SIZE, 64):
        ys = np.arange(y0, y0 + 64, dtype=np.float64)[:, None, None] + 0.5
        dx = np.abs(xs[None, :, None] - pts[None, None, :, 0])
        dy = np.abs(ys - pts[None, None, :, 1])
        dx = np.minimum(dx, SIZE - dx)
        dy = np.minimum(dy, SIZE - dy)
        d = np.sqrt(dx * dx + dy * dy * 1.0)
        part = np.partition(d, 1, axis=2)
        f1[y0:y0 + 64] = part[..., 0]
        f2[y0:y0 + 64] = part[..., 1]
        cid[y0:y0 + 64] = np.argmin(d, axis=2)
    return f1, f2, cid


NSLAB = 80


def tex_stone(rng) -> np.ndarray:
    """Lajes de pedra antiga (piso das ruínas): Voronoi + bisel com luz superior-esquerda."""
    f1, f2, cid = worley(rng, NSLAB)
    edge = f2 - f1
    tones = rng.uniform(0.82, 1.12, NSLAB)
    hue = rng.uniform(-1, 1, NSLAB)
    low, mid = fbm(rng, 160, 3), fbm(rng, 30, 3)
    v = 0.5 * low + 0.5 * mid
    col = ramp(v, [(0.3, "#3E4658"), (0.5, "#525C70"), (0.65, "#636E83"), (0.8, "#76829A")])
    col = col * tones[cid][..., None] + np.stack([hue[cid] * 4, hue[cid] * 2, -hue[cid] * 3], -1)
    # bisel: gradiente do campo de borda aponta para fora da laje; luz vem de cima-esquerda
    gy, gx = np.gradient(edge)
    lit = -(gx * -0.7 + gy * -0.7)
    bevel = (1 - smoothstep(2.0, 9.0, edge))
    col = col * (1 + 0.35 * np.clip(lit, -1, 1)[..., None] * bevel[..., None])
    gap = 1 - smoothstep(1.0, 3.2, edge)
    col = col * (1 - gap[..., None]) + hexc("#14161C") * gap[..., None]
    # musgo crescendo nas juntas (liga a pedra ao bioma)
    joint_moss = (1 - smoothstep(2.0, 6.0, edge)) * smoothstep(0.5, 0.65, fbm(rng, 50, 2))
    col = col * (1 - 0.8 * joint_moss[..., None]) + hexc("#3A6A5D") * 0.8 * joint_moss[..., None]
    # rachaduras e desgaste
    crack = smoothstep(0.975, 0.992, 1.0 - np.abs(2.0 * fbm(rng, 90, 4, 0.6) - 1.0))
    col = col * (1 - 0.35 * crack[..., None])
    # runas apagadas raras (tech-fantasia): brilho ciano fraco em algumas lajes
    rune_cells = rng.random(NSLAB) < 0.14
    ring = smoothstep(14.0, 16.0, f1) * (1 - smoothstep(18.0, 20.0, f1))
    dot = 1 - smoothstep(4.0, 6.0, f1)
    rune = rune_cells[cid] * np.maximum(ring, dot) * smoothstep(14.0, 20.0, edge)
    col = col * (1 - 0.8 * rune[..., None]) + hexc("#7FF0FA") * 0.8 * rune[..., None]
    return np.clip(col, 0, 255)


# ---------------------------------------------------------------- Ruínas Digitais (#49)
def tex_ruin_ground(rng) -> np.ndarray:
    """Poeira de concreto e cascalho frio, com lascas de concreto e restos de fiação."""
    low, mid, hi = fbm(rng, 220, 3), fbm(rng, 40, 3), pnoise(rng, 5)
    brush = pnoise(rng, 12, aniso=4.0, angle=-0.4)
    v = 0.5 * low + 0.35 * mid + 0.15 * hi
    col = ramp(v, [(0.25, "#22262F"), (0.42, "#2E3340"), (0.55, "#373D4C"), (0.7, "#434A5B"), (0.85, "#525A6D")])
    col *= (0.92 + 0.16 * brush)[..., None]
    p = WrapPainter()
    cluster = fbm(rng, 90, 2)
    placed = 0
    while placed < 340:  # lascas de concreto: sombra, corpo anguloso, luz superior-esquerda
        wx, wy = rng.uniform(0, SIZE, 2)
        if rng.random() > smoothstep(0.48, 0.68, cluster[int(wy) % SIZE, int(wx) % SIZE]):
            continue
        placed += 1
        r = rng.uniform(1.8, 4.6)
        tone = rng.uniform(0.85, 1.15)
        body = tuple(int(min(255, c * tone)) for c in hexc("#5D6680")) + (255,)
        n = int(rng.integers(4, 7))
        ang0 = rng.uniform(0, math.pi)
        pts = [(r * math.cos(ang0 + 2 * math.pi * k / n) * rng.uniform(0.7, 1.1),
                r * 0.6 * math.sin(ang0 + 2 * math.pi * k / n) * rng.uniform(0.7, 1.1)) for k in range(n)]
        p.poly(wx, wy, [(x + 0.9, y + 0.9) for x, y in pts], (14, 16, 22, 150))
        p.poly(wx, wy, pts, body)
        p.ellipse(wx, wy, r * 0.45, r * 0.22, (150, 160, 184, 220), cx_s=-r * 0.3, cy_s=-r * 0.2, n=6)
    for _ in range(26):  # pedaços de cabo largados (curvas finas escuras com brilho de borda)
        wx, wy = rng.uniform(0, SIZE, 2)
        ang = rng.uniform(0, 2 * math.pi)
        x, y = 0.0, 0.0
        for _k in range(int(rng.integers(5, 10))):
            ang += rng.normal(0, 0.3)
            nx, ny = x + math.cos(ang) * 8, y + math.sin(ang) * 8
            for ox in (-SIZE, 0, SIZE):
                for oy in (-SIZE, 0, SIZE):
                    p.d.line([(wx + x + ox, wy + y + oy), (wx + nx + ox, wy + ny + oy)], fill=(20, 22, 30, 255), width=3)
                    p.d.line([(wx + x + ox - 1, wy + y + oy - 1), (wx + nx + ox - 1, wy + ny + oy - 1)], fill=(84, 92, 116, 255), width=1)
            x, y = nx, ny
    for _ in range(40):  # leds de circuito apagando (raros)
        wx, wy = rng.uniform(0, SIZE, 2)
        p.ellipse(wx, wy, 1.3, 0.9, (61, 255, 184, 170), n=8)
    return composite(col, p.img)


def tex_tech_slabs(rng) -> np.ndarray:
    """Placas técnicas quadradas (1 por tile: viram losangos alinhados à grade) com bisel, juntas,
    trilhas de circuito ciano-verde, placas faltando e rachaduras."""
    n = SIZE // PPU   # placas por lado = P
    yy, xx = np.mgrid[0:SIZE, 0:SIZE].astype(np.float64)
    fx, fy = (xx % PPU), (yy % PPU)
    cell = (yy // PPU).astype(int) * n + (xx // PPU).astype(int)
    edge = np.minimum(np.minimum(fx, PPU - fx), np.minimum(fy, PPU - fy))
    tones = rng.uniform(0.86, 1.1, n * n)
    missing = rng.random(n * n) < 0.08
    low, mid = fbm(rng, 160, 3), fbm(rng, 24, 3)
    v = 0.5 * low + 0.5 * mid
    col = ramp(v, [(0.3, "#3C4357"), (0.5, "#4B5470"), (0.65, "#59637F"), (0.8, "#6A7592")])
    col = col * tones[cell][..., None]
    inset = 18.0
    inner = smoothstep(inset - 1.5, inset + 1.5, edge)
    lit = np.where(fx < fy, 1.0, -1.0)
    bevel = (1 - smoothstep(2.0, 8.0, edge))
    col = col * (1 + 0.28 * lit[..., None] * bevel[..., None])
    groove = (1 - smoothstep(inset - 3.0, inset - 1.0, edge)) * smoothstep(inset - 5.0, inset - 3.0, edge)
    col = col * (1 - 0.45 * groove[..., None])
    gap = 1 - smoothstep(1.0, 3.0, edge)
    col = col * (1 - gap[..., None]) + hexc("#10121A") * gap[..., None]
    hole = missing[cell] * smoothstep(4.0, 7.0, edge)
    sub_floor = ramp(fbm(rng, 30, 2), [(0.3, "#15171F"), (0.7, "#232733")])
    col = col * (1 - hole[..., None]) + sub_floor * hole[..., None]
    trace = np.zeros((SIZE, SIZE))
    lo_b, hi_b = inset + 6, PPU - inset - 6
    for k in range(n * n):
        if missing[k] or rng.random() > 0.7:
            continue
        cy, cx = divmod(k, n)
        x0, y0 = cx * PPU, cy * PPU
        for _t in range(int(rng.integers(1, 3))):
            a = rng.uniform(lo_b, hi_b)
            b0, b1 = sorted(rng.uniform(lo_b, hi_b, 2))
            c2 = rng.uniform(lo_b, hi_b)
            lo, hi = sorted((a, c2))
            if rng.random() < 0.5:   # horizontal depois vertical
                trace[int(y0 + a) - 1:int(y0 + a) + 2, int(x0 + b0):int(x0 + b1)] = 1
                trace[int(y0 + lo):int(y0 + hi), int(x0 + b1) - 1:int(x0 + b1) + 2] = 1
                trace[int(y0 + c2) - 3:int(y0 + c2) + 4, int(x0 + b1) - 3:int(x0 + b1) + 4] = 1
            else:
                trace[int(y0 + b0):int(y0 + b1), int(x0 + a) - 1:int(x0 + a) + 2] = 1
                trace[int(y0 + b1) - 1:int(y0 + b1) + 2, int(x0 + lo):int(x0 + hi)] = 1
                trace[int(y0 + b1) - 3:int(y0 + b1) + 4, int(x0 + c2) - 3:int(x0 + c2) + 4] = 1
    flicker = smoothstep(0.3, 0.5, fbm(rng, 200, 2))   # parte das trilhas ainda acesa
    tiled = Image.new("L", (SIZE * 3, SIZE * 3))
    src = Image.fromarray((trace * flicker * 255).astype(np.uint8))
    for i in range(3):
        for j in range(3):
            tiled.paste(src, (i * SIZE, j * SIZE))
    glow = np.asarray(tiled.filter(ImageFilter.GaussianBlur(5)), dtype=np.float64)[SIZE:2 * SIZE, SIZE:2 * SIZE] / 255.0
    col = col + hexc("#3DFFB8") * 0.35 * glow[..., None]
    on = (trace * flicker)[..., None]
    off = (trace * (1 - flicker))[..., None]
    col = col * (1 - 0.85 * on - 0.6 * off) + hexc("#3DFFB8") * 0.85 * on + hexc("#2B3A44") * 0.6 * off
    crack = smoothstep(0.975, 0.992, 1.0 - np.abs(2.0 * fbm(rng, 90, 4, 0.6) - 1.0))
    col = col * (1 - 0.4 * crack[..., None])
    grime = smoothstep(0.55, 0.75, fbm(rng, 70, 3)) * (1 - inner * 0.6)
    col = col * (1 - 0.25 * grime[..., None])
    return np.clip(col, 0, 255)


def tex_lichen(rng) -> np.ndarray:
    """Líquen frio sobre o concreto: o musgo da floresta deslocado para a paleta das ruínas."""
    col = tex_moss(rng)
    lum = col.mean(axis=-1) / 255.0
    cold = ramp(lum, [(0.0, "#161B24"), (0.12, "#252D38"), (0.2, "#2F3B44"), (0.32, "#4A5E62"), (0.6, "#86B4A6")])
    return np.clip(0.12 * col + 0.88 * cold, 0, 255)


def tex_anomaly(rng) -> np.ndarray:
    """Anomalia: chão escurecido com veios magenta e blocos de glitch (deslocamento de dados)."""
    low, mid = fbm(rng, 200, 3), fbm(rng, 45, 3)
    v = 0.6 * low + 0.4 * mid
    col = ramp(v, [(0.25, "#1A0D18"), (0.45, "#2A1226"), (0.6, "#3A1834"), (0.8, "#4E2146")])
    ridged = 1.0 - np.abs(2.0 * fbm(rng, 150, 4, 0.55) - 1.0)
    veins = smoothstep(0.91, 0.965, ridged)
    core = smoothstep(0.955, 0.99, ridged)
    tiled = Image.new("L", (SIZE * 3, SIZE * 3))
    src = Image.fromarray((veins * 255).astype(np.uint8))
    for i in range(3):
        for j in range(3):
            tiled.paste(src, (i * SIZE, j * SIZE))
    glow = np.asarray(tiled.filter(ImageFilter.GaussianBlur(9)), dtype=np.float64)[SIZE:2 * SIZE, SIZE:2 * SIZE] / 255.0
    col = col + hexc("#FF4FA3") * 0.5 * glow[..., None]
    col = col * (1 - veins[..., None]) + hexc("#D93A8A") * veins[..., None]
    col = col * (1 - core[..., None]) + hexc("#FFC2E0") * core[..., None]
    for _ in range(70):  # blocos de glitch alinhados à grade de mundo, com borda clara
        x, y = rng.integers(0, SIZE, 2)
        w, h = int(rng.integers(8, 40)), int(rng.integers(3, 10))
        ys = np.arange(y, y + h) % SIZE
        xs = np.arange(x, x + w) % SIZE
        tint = hexc(["#FF4FA3", "#46E6FF", "#FF8AC8"][int(rng.integers(0, 3))])
        a = rng.uniform(0.35, 0.7)
        col[np.ix_(ys, xs)] = col[np.ix_(ys, xs)] * (1 - a) + tint * a
        col[np.ix_(ys[:1], xs)] = hexc("#FFE6F2") * 0.8 + col[np.ix_(ys[:1], xs)] * 0.2
    return np.clip(col, 0, 255)


# ---------------------------------------------------------------- projeção em losangos
def _tile_uv() -> tuple[np.ndarray, np.ndarray]:
    py, px = np.mgrid[0:TH, 0:TW].astype(np.float64)
    X = px + 0.5 - TW / 2
    Y = py + 0.5 - TH / 2
    u = 0.5 + (X / (TW / 2) + Y / (TH / 2)) / 2
    v = 0.5 + (Y / (TH / 2) - X / (TW / 2)) / 2
    return u, v


U, V = _tile_uv()


def sample(img: np.ndarray, c: int, r: int) -> np.ndarray:
    """Bilinear periódico da textura de mundo nas coords (c+u, r+v)."""
    x = ((c + U) * PPU - 0.5) % SIZE
    y = ((r + V) * PPU - 0.5) % SIZE
    x0 = np.floor(x).astype(int)
    y0 = np.floor(y).astype(int)
    fx = (x - x0)[..., None] if img.ndim == 3 else (x - x0)
    fy = (y - y0)[..., None] if img.ndim == 3 else (y - y0)
    x1 = (x0 + 1) % SIZE
    y1 = (y0 + 1) % SIZE
    return (img[y0, x0] * (1 - fx) * (1 - fy) + img[y0, x1] * fx * (1 - fy)
            + img[y1, x0] * (1 - fx) * fy + img[y1, x1] * fx * fy)


def diamond_alpha(bleed_px: float) -> np.ndarray:
    tol = bleed_px / (TW / 2)
    inside = (U >= -tol) & (U < 1 + tol) & (V >= -tol) & (V < 1 + tol)
    return inside.astype(np.float64)


EXACT = ((U >= 0) & (U < 1) & (V >= 0) & (V < 1)).astype(np.float64)
BLEED = diamond_alpha(1.0)


def base_sheet(tex: np.ndarray) -> Image.Image:
    sheet = np.zeros((P * TH, P * TW, 4))
    a = diamond_alpha(1.0)
    for r in range(P):
        for c in range(P):
            rgb = sample(tex, c, r)
            sheet[r * TH:(r + 1) * TH, c * TW:(c + 1) * TW, :3] = rgb
            sheet[r * TH:(r + 1) * TH, c * TW:(c + 1) * TW, 3] = a * 255
    return Image.fromarray(np.clip(sheet, 0, 255).astype(np.uint8), "RGBA")


# cantos: bit0=(c,r) topo, bit1=(c+1,r) direita, bit2=(c+1,r+1) baixo, bit3=(c,r+1) esquerda
def overlay_sheet(tex: np.ndarray, edge_noise: np.ndarray, rim_dark: float, rim_color: str | None,
                  shadow: float, glow_edge: str | None = None) -> Image.Image:
    sheet = np.zeros((4 * P * TH, 4 * P * TW, 4))
    rim_rgb = hexc(rim_color) if rim_color else None
    glow_rgb = hexc(glow_edge) if glow_edge else None
    for cfg in range(1, 16):
        b = cfg - 1
        bx, by = b % 4, b // 4
        k = [(cfg >> i) & 1 for i in range(4)]
        bil = (k[0] * (1 - U) * (1 - V) + k[1] * U * (1 - V) + k[2] * U * V + k[3] * (1 - U) * V)
        for r in range(P):
            for c in range(P):
                n = sample(edge_noise, c, r)
                m = bil + 0.42 * (n - 0.5) * 2.0 * 0.5
                if cfg == 15:
                    m = np.maximum(m, 0.75)
                alpha = smoothstep(0.47, 0.53, m)
                rgb = sample(tex, c, r)
                lip = smoothstep(0.5, 0.6, m)
                rgb = rgb * (1 - rim_dark * (1 - lip))[..., None]
                if rim_rgb is not None:
                    hl = smoothstep(0.52, 0.56, m) * (1 - smoothstep(0.58, 0.64, m))
                    rgb = rgb * (1 - 0.35 * hl[..., None]) + rim_rgb * 0.35 * hl[..., None]
                if glow_rgb is not None:
                    g = 1 - smoothstep(0.5, 0.6, m)
                    rgb = rgb * (1 - 0.6 * g[..., None]) + glow_rgb * 0.6 * g[..., None]
                sh = shadow * smoothstep(0.36, 0.5, m) * (1 - alpha)
                out_a = alpha + sh
                out_rgb = (rgb * alpha[..., None] + hexc("#0B1412") * sh[..., None]) / np.maximum(out_a, 1e-6)[..., None]
                out_a *= BLEED  # sangria de 1px: evita rachaduras com câmera em posição fracionária
                y0 = (by * P + r) * TH
                x0 = (bx * P + c) * TW
                sheet[y0:y0 + TH, x0:x0 + TW, :3] = out_rgb
                sheet[y0:y0 + TH, x0:x0 + TW, 3] = out_a * 255
    return Image.fromarray(np.clip(sheet, 0, 255).astype(np.uint8), "RGBA")


def preview(path: Path, bases: dict, overlays: dict, w: int = 22, h: int = 22) -> None:
    """Mapa de teste com os 16 casos de canto: terra base + musgo + corrupção."""
    rng = np.random.default_rng(7)
    yy, xx = np.mgrid[0:h + 1, 0:w + 1]
    moss_v = ((np.sin(xx * 0.45) + np.cos(yy * 0.38) + rng.normal(0, 0.5, xx.shape)) > -0.2).astype(int)
    cor_v = (((xx - 15) ** 2 + (yy - 14) ** 2) < 18 + rng.normal(0, 4, xx.shape)).astype(int)
    W_px = (w + h) * TW // 2 + TW
    H_px = (w + h) * TH // 2 + TH
    canvas = Image.new("RGBA", (W_px, H_px), (10, 14, 18, 255))
    ox = h * TW // 2

    def put(sheet, ax, ay, c, r):
        tile = sheet.crop((ax * TW, ay * TH, ax * TW + TW, ay * TH + TH))
        canvas.alpha_composite(tile, (ox + (c - r) * TW // 2, (c + r) * TH // 2))

    for r in range(h):
        for c in range(w):
            put(bases["dirt"], c % P, r % P, c, r)
    stone_v = (((xx - 6) ** 2 + (yy - 6) ** 2) < 14 + rng.normal(0, 3, xx.shape)).astype(int)
    for name, vtx in (("stone", stone_v), ("moss", moss_v), ("corrupt", cor_v)):
        for r in range(h):
            for c in range(w):
                cfg = vtx[r, c] | (vtx[r, c + 1] << 1) | (vtx[r + 1, c + 1] << 2) | (vtx[r + 1, c] << 3)
                if cfg == 0:
                    continue
                b = cfg - 1
                put(overlays[name], (b % 4) * P + c % P, (b // 4) * P + r % P, c, r)
    canvas.save(path)


def write_tileset(path: Path, bases: dict, overlays: dict, res_dir: str = "res://assets/tilesets/forest") -> None:
    """TileSet isométrico 2:1 (Skill godot4-isometric-tilemap): shape=ISOMETRIC, layout=DIAMOND_DOWN.
    Fontes: 0 = base terra, 1 = overlay musgo, 2 = overlay corrupção, 3 = overlay pedra."""
    sources = [("dirt", "base_dirt.png", bases["dirt"].size), ("moss", "overlay_moss.png", overlays["moss"].size),
               ("corrupt", "overlay_corrupt.png", overlays["corrupt"].size),
               ("stone", "overlay_stone.png", overlays["stone"].size)]
    lines = [f'[gd_resource type="TileSet" load_steps={len(sources) * 2 + 1} format=3]', ""]
    for i, (_n, f, _s) in enumerate(sources):
        lines.append(f'[ext_resource type="Texture2D" path="{res_dir}/{f}" id="t{i}"]')
    lines.append("")
    for i, (n, _f, (w, h)) in enumerate(sources):
        lines += [f'[sub_resource type="TileSetAtlasSource" id="src_{n}"]', f'texture = ExtResource("t{i}")',
                  "texture_region_size = Vector2i(128, 64)"]
        for y in range(h // TH):
            for x in range(w // TW):
                lines.append(f"{x}:{y}/0 = 0")
        lines.append("")
    lines += ["[resource]", "tile_shape = 1", "tile_layout = 5", "tile_size = Vector2i(128, 64)"]
    for i, (n, _f, _s) in enumerate(sources):
        lines.append(f'sources/{i} = SubResource("src_{n}")')
    path.write_text("\n".join(lines) + "\n", encoding="utf-8")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--preview", type=Path)
    ap.add_argument("--biome", choices=["forest", "ruins"], default="forest")
    a = ap.parse_args()
    if a.biome == "ruins":
        return main_ruins(a)
    rng = np.random.default_rng(SEED)
    OUT.mkdir(parents=True, exist_ok=True)
    moss = tex_moss(rng)
    dirt = tex_dirt(rng)
    corrupt, _ = tex_corrupt(rng)
    edge_moss = fbm(rng, 40, 3)
    edge_cor = fbm(rng, 30, 3)
    bases = {"dirt": base_sheet(dirt)}  # musgo/corrupção cheios = overlay config 15
    for k, im in bases.items():
        im.save(OUT / f"base_{k}.png", optimize=True)
    overlays = {
        "moss": overlay_sheet(moss, edge_moss, rim_dark=0.22, rim_color="#78B89A", shadow=0.45),
        "corrupt": overlay_sheet(corrupt, edge_cor, rim_dark=0.0, rim_color=None, shadow=0.3, glow_edge="#E15BFF"),
    }
    # pedra usa RNG próprio: acrescentá-la não altera as texturas existentes (saída estável)
    rng_stone = np.random.default_rng(SEED + 3)
    stone = tex_stone(rng_stone)
    overlays["stone"] = overlay_sheet(stone, fbm(rng_stone, 35, 3), rim_dark=0.3, rim_color="#9AA6BE", shadow=0.4)
    for k, im in overlays.items():
        im.save(OUT / f"overlay_{k}.png", optimize=True)
    meta = {
        "version": 1, "tile_size": [TW, TH], "period": P,
        "corner_bits": ["top(c,r)", "right(c+1,r)", "bottom(c+1,r+1)", "left(c,r+1)"],
        "base": {k: f"base_{k}.png" for k in bases},
        "overlay": {k: f"overlay_{k}.png" for k in overlays},
        "overlay_layout": "config 1..15 -> bloco b=config-1 em (b%4, b//4) de 8x8 tiles; tile = bloco*8 + (c%8, r%8)",
        "order": ["dirt", "stone", "moss", "corrupt"],
    }
    (OUT / "terrain.json").write_text(json.dumps(meta, indent=2, ensure_ascii=False), encoding="utf-8")
    write_tileset(OUT / "forest_tileset.tres", bases, overlays)
    if a.preview:
        preview(a.preview, bases, overlays)
    print("ok", {k: v.size for k, v in {**bases, **overlays}.items()})
    return 0


def main_ruins(a) -> int:
    """Ruínas Digitais (#49): mesmos nomes de camada (dirt/stone/moss/corrupt) e o mesmo layout de
    TileSet, para o RunWorld só trocar o recurso."""
    out = ROOT / "assets" / "tilesets" / "ruins"
    out.mkdir(parents=True, exist_ok=True)
    rng = np.random.default_rng(SEED + 49)
    bases = {"dirt": base_sheet(tex_ruin_ground(rng))}
    # o gerador espalha "musgo" pelo chão todo e "pedra" só nos salões: nas ruínas as placas
    # técnicas ocupam a camada dominante e o líquen fica nos salões (invertido em relação à floresta)
    lichen, slabs = tex_lichen(rng), tex_tech_slabs(rng)
    overlays = {
        "moss": overlay_sheet(slabs, fbm(rng, 40, 3), rim_dark=0.3, rim_color="#9AA6BE", shadow=0.45),
        "corrupt": overlay_sheet(tex_anomaly(rng), fbm(rng, 30, 3), rim_dark=0.0, rim_color=None, shadow=0.3,
                                 glow_edge="#FF4FA3"),
        "stone": overlay_sheet(lichen, fbm(rng, 35, 3), rim_dark=0.2, rim_color="#7FBFAF", shadow=0.4),
    }
    for k, im in bases.items():
        im.save(out / f"base_{k}.png", optimize=True)
    for k, im in overlays.items():
        im.save(out / f"overlay_{k}.png", optimize=True)
    meta = {
        "version": 1, "biome": "ruins", "tile_size": [TW, TH], "period": P,
        "corner_bits": ["top(c,r)", "right(c+1,r)", "bottom(c+1,r+1)", "left(c,r+1)"],
        "base": {k: f"base_{k}.png" for k in bases},
        "overlay": {k: f"overlay_{k}.png" for k in overlays},
        "materials": {"dirt": "poeira de concreto", "moss": "placas técnicas", "stone": "líquen frio",
                      "corrupt": "anomalia"},
        "order": ["dirt", "stone", "moss", "corrupt"],
    }
    (out / "terrain.json").write_text(json.dumps(meta, indent=2, ensure_ascii=False), encoding="utf-8")
    write_tileset(out / "ruins_tileset.tres", bases, overlays, "res://assets/tilesets/ruins")
    if a.preview:
        preview(a.preview, bases, overlays)
    print("ok ruins", {k: v.size for k, v in {**bases, **overlays}.items()})
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

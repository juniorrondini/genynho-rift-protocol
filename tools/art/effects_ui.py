#!/usr/bin/env python3
"""Texturas de efeitos e de interface (ART_DIRECTION §6 e §7).

Uso: python tools/art/effects_ui.py
Saída: assets/effects/*.png, assets/ui/*.png

Tema de UI "terminal arcano": painéis escuros translúcidos com cantos chanfrados, filete
ciano, brilho interno e acento laranja Genesys. Nada de retângulos lisos de painel web.
"""
from __future__ import annotations

import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
FX = ROOT / "assets" / "effects"
UI = ROOT / "assets" / "ui"
SS = 4  # superamostragem para bordas suaves

CYAN = (70, 230, 255)
ORANGE = (255, 122, 26)
PANEL = (13, 20, 32)


def _down(im: Image.Image, f: int = SS) -> Image.Image:
    return im.convert("RGBa").resize((im.width // f, im.height // f), Image.Resampling.LANCZOS).convert("RGBA")


def shadow_soft() -> None:
    w, h = 128, 64
    im = Image.new("L", (w, h), 0)
    ImageDraw.Draw(im).ellipse((14, 10, w - 14, h - 10), fill=200)
    im = im.filter(ImageFilter.GaussianBlur(9))
    # o desfoque chegava à borda (alfa 44): rampa até 0 nos 6 px de fora (auditoria #48)
    yy, xx = np.mgrid[0:h, 0:w]
    edge = np.minimum(np.minimum(xx, w - 1 - xx), np.minimum(yy, h - 1 - yy)).astype(np.float64)
    im = Image.fromarray((np.asarray(im, np.float64) * np.clip(edge / 6.0, 0, 1)).astype(np.uint8), "L")
    out = Image.new("RGBA", (w, h), (8, 16, 20, 0))
    out.putalpha(im)
    out.save(FX / "shadow_soft.png")


def glow_dot(name: str, rgb, size: int = 32) -> None:
    y, x = np.mgrid[0:size, 0:size]
    r = np.hypot(x - size / 2 + 0.5, y - size / 2 + 0.5) / (size / 2)
    a = np.clip(1 - r, 0, 1) ** 2.2
    core = np.clip(1 - r * 3, 0, 1)
    arr = np.zeros((size, size, 4))
    for i in range(3):
        arr[..., i] = rgb[i] * (1 - core) + 255 * core
    arr[..., 3] = a * 255
    Image.fromarray(arr.astype(np.uint8), "RGBA").save(FX / f"{name}.png")


def chamfer_poly(x0, y0, x1, y1, c):
    return [(x0 + c, y0), (x1 - c, y0), (x1, y0 + c), (x1, y1 - c), (x1 - c, y1), (x0 + c, y1), (x0, y1 - c), (x0, y0 + c)]


def panel() -> None:
    """Painel 9-slice 96x96 (margens 24)."""
    s = 96 * SS
    im = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    c = 18 * SS
    d.polygon(chamfer_poly(2 * SS, 2 * SS, s - 2 * SS, s - 2 * SS, c), fill=PANEL + (226,))
    # brilho interno ciano nas bordas
    glow = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    ImageDraw.Draw(glow).line(chamfer_poly(5 * SS, 5 * SS, s - 5 * SS, s - 5 * SS, c - 3 * SS) + [(5 * SS + c - 3 * SS, 5 * SS)],
                              fill=CYAN + (70,), width=6 * SS)
    glow = glow.filter(ImageFilter.GaussianBlur(5 * SS))
    im.alpha_composite(glow)
    d = ImageDraw.Draw(im)
    pts = chamfer_poly(2 * SS, 2 * SS, s - 2 * SS, s - 2 * SS, c)
    d.line(pts + [pts[0]], fill=CYAN + (220,), width=int(1.6 * SS))
    # acentos laranja nos chanfros superior-esquerdo e inferior-direito
    d.line([(2 * SS, 2 * SS + c), (2 * SS + c, 2 * SS)], fill=ORANGE + (255,), width=3 * SS)
    d.line([(s - 2 * SS, s - 2 * SS - c), (s - 2 * SS - c, s - 2 * SS)], fill=ORANGE + (255,), width=3 * SS)
    _down(im).save(UI / "panel.png")


def bar(name: str, w: int, h: int, fill_top, fill_bot, frame=True) -> None:
    """Barra: moldura (9-slice horizontal) + preenchimento com gradiente e brilho."""
    S = SS
    if frame:
        im = Image.new("RGBA", (w * S, h * S), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        c = h * S // 2
        pts = chamfer_poly(S, S, w * S - S, h * S - S, c)
        d.polygon(pts, fill=PANEL + (235,))
        d.line(pts + [pts[0]], fill=CYAN + (200,), width=int(1.4 * S))
        # o Lanczos afunda o interior perto do filete em (0,0,0): piso na cor do painel (§3/§7, #48)
        fr = np.asarray(_down(im)).copy()
        fr[..., :3] = np.where((fr[..., 3:] > 0), np.maximum(fr[..., :3], np.array(PANEL, np.uint8)), fr[..., :3])
        Image.fromarray(fr, "RGBA").save(UI / f"{name}_frame.png")
    arr = np.zeros((h, w, 4))
    t = np.linspace(0, 1, h)[:, None]
    for i in range(3):
        arr[..., i] = fill_top[i] * (1 - t) + fill_bot[i] * t
    hl = np.clip(1 - np.abs(t - 0.28) * 6, 0, 1) * 0.45
    arr[..., :3] = arr[..., :3] * (1 - hl[..., None]) + 255 * hl[..., None]
    # textura de energia: listras diagonais suaves
    yy, xx = np.mgrid[0:h, 0:w]
    stripes = 0.9 + 0.1 * np.sin((xx + yy * 1.5) * 0.55)
    arr[..., :3] *= stripes[..., None]
    mask = Image.new("L", (w * S, h * S), 0)
    inset = 3 * S
    ImageDraw.Draw(mask).polygon(chamfer_poly(inset, inset, w * S - inset, h * S - inset, max(1, h * S // 2 - inset)), fill=255)
    arr[..., 3] = np.asarray(mask.resize((w, h), Image.Resampling.LANCZOS), dtype=np.float64)
    Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGBA").save(UI / f"{name}_fill.png")


def slot() -> None:
    """Moldura de slot de habilidade (losango chanfrado ecoando o tile isométrico)."""
    s = 72 * SS
    im = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    c = 14 * SS
    pts = chamfer_poly(3 * SS, 3 * SS, s - 3 * SS, s - 3 * SS, c)
    d.polygon(pts, fill=(8, 14, 24, 235))
    glow = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    ImageDraw.Draw(glow).line(pts + [pts[0]], fill=CYAN + (160,), width=5 * SS)
    im.alpha_composite(glow.filter(ImageFilter.GaussianBlur(4 * SS)))
    d = ImageDraw.Draw(im)
    d.line(pts + [pts[0]], fill=CYAN + (235,), width=2 * SS)
    _down(im).save(UI / "slot.png")


def icon(name: str, draw) -> None:
    s = 64 * SS
    im = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    draw(im, s)
    _down(im).save(UI / f"icon_{name}.png")


def _glow_layer(s, fn, blur):
    g = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    fn(ImageDraw.Draw(g))
    return g.filter(ImageFilter.GaussianBlur(blur))


def icon_pulse(im, s):
    """Pulso Genesys: projétil de energia azul com rastro e anéis."""
    c = s / 2
    im.alpha_composite(_glow_layer(s, lambda d: d.ellipse((c - s * .3, c - s * .3, c + s * .3, c + s * .3), fill=(61, 139, 255, 200)), s * .08))
    d = ImageDraw.Draw(im)
    for k in range(6):  # rastro
        r = s * (0.05 + k * 0.012)
        x = c - s * 0.32 + k * s * 0.07
        y = c + s * 0.32 - k * s * 0.07
        d.ellipse((x - r, y - r, x + r, y + r), fill=(127, 243, 255, 60 + k * 25))
    d.ellipse((c - s * .17, c - s * .17, c + s * .17, c + s * .17), fill=(61, 139, 255, 255))
    d.ellipse((c - s * .11, c - s * .11, c + s * .11, c + s * .11), fill=(232, 244, 255, 255))
    d.arc((c - s * .27, c - s * .27, c + s * .27, c + s * .27), 200, 340, fill=(127, 243, 255, 230), width=int(s * .03))
    d.arc((c - s * .35, c - s * .35, c + s * .35, c + s * .35), 20, 120, fill=(127, 243, 255, 160), width=int(s * .02))


def icon_overload(im, s):
    """Sobrecarga: botão do Genynho irradiando raios."""
    c = s / 2
    im.alpha_composite(_glow_layer(s, lambda d: d.ellipse((c - s * .32, c - s * .32, c + s * .32, c + s * .32), fill=(255, 122, 26, 150)), s * .1))
    d = ImageDraw.Draw(im)
    for k in range(8):
        a = k * math.pi / 4 + math.pi / 8
        r0, r1 = s * 0.2, s * (0.42 if k % 2 == 0 else 0.34)
        w = s * 0.045
        p = [(c + math.cos(a) * r0 - math.sin(a) * w, c + math.sin(a) * r0 + math.cos(a) * w),
             (c + math.cos(a) * r1, c + math.sin(a) * r1),
             (c + math.cos(a) * r0 + math.sin(a) * w, c + math.sin(a) * r0 - math.cos(a) * w)]
        d.polygon(p, fill=(255, 176, 102, 255))
    d.pieslice((c - s * .18, c - s * .14, c + s * .18, c + s * .22), 180, 360, fill=(30, 91, 255, 255))
    d.chord((c - s * .12, c - s * .1, c + s * .04, c + s * .06), 190, 300, fill=(143, 176, 255, 255))
    d.rectangle((c - s * .22, c + s * .04, c + s * .22, c + s * .08), fill=(244, 246, 250, 255))


def icon_dash(im, s):
    """Dash: silhueta do Genynho com rastros de velocidade."""
    c = s / 2
    d = ImageDraw.Draw(im)
    for k, (alpha, off) in enumerate(((70, -0.26), (130, -0.13))):
        x = c + s * off
        d.polygon([(x - s * .14, c + s * .16), (x + s * .14, c + s * .16), (x + s * .09, c - s * .1), (x - s * .09, c - s * .1)],
                  fill=(127, 243, 255, alpha))
    x = c + s * 0.08
    d.polygon([(x - s * .17, c + s * .18), (x + s * .17, c + s * .18), (x + s * .11, c - s * .12), (x - s * .11, c - s * .12)],
              fill=(244, 246, 250, 255))
    d.line([(x - s * .12, c + s * .1), (x + s * .12, c + s * .1), (x + s * .08, c - s * .07), (x - s * .08, c - s * .07), (x - s * .12, c + s * .1)],
           fill=(255, 122, 26, 255), width=int(s * .03))
    d.ellipse((x - s * .05, c - s * .2, x + s * .05, c - s * .1), fill=(30, 91, 255, 255))
    for k in range(3):
        y = c - s * 0.1 + k * s * 0.12
        d.line([(s * 0.06, y), (s * 0.3, y)], fill=(127, 243, 255, 200), width=int(s * .025))


def icon_orbit(im, s):
    """Orbes Orbitais: três esferas de energia girando em volta de um núcleo, com trilha de órbita."""
    c = s / 2
    im.alpha_composite(_glow_layer(s, lambda d: d.ellipse((c - s * .36, c - s * .36, c + s * .36, c + s * .36), outline=(70, 230, 255, 160), width=int(s * .06)), s * .05))
    d = ImageDraw.Draw(im)
    d.ellipse((c - s * .34, c - s * .34, c + s * .34, c + s * .34), outline=(127, 243, 255, 120), width=int(s * .015))
    d.ellipse((c - s * .1, c - s * .1, c + s * .1, c + s * .1), fill=(30, 91, 255, 255))
    d.ellipse((c - s * .055, c - s * .055, c + s * .055, c + s * .055), fill=(232, 244, 255, 255))
    for k in range(3):
        a = -math.pi / 2 + k * 2 * math.pi / 3
        x, y = c + math.cos(a) * s * .34, c + math.sin(a) * s * .34
        im.alpha_composite(_glow_layer(s, lambda g, x=x, y=y: g.ellipse((x - s * .14, y - s * .14, x + s * .14, y + s * .14), fill=(70, 230, 255, 200)), s * .04))
        d = ImageDraw.Draw(im)
        for j in range(1, 4):   # rastro no sentido da órbita
            b = a - j * 0.22
            tx, ty = c + math.cos(b) * s * .34, c + math.sin(b) * s * .34
            r = s * (0.075 - j * 0.015)
            d.ellipse((tx - r, ty - r, tx + r, ty + r), fill=(127, 243, 255, 150 - j * 35))
        d.ellipse((x - s * .09, y - s * .09, x + s * .09, y + s * .09), fill=(61, 139, 255, 255))
        d.ellipse((x - s * .05, y - s * .06, x + s * .03, y + s * .02), fill=(232, 244, 255, 255))


def icon_chain(im, s):
    """Raios Encadeados: raio que salta entre três alvos."""
    pts = [(s * .14, s * .78), (s * .34, s * .55), (s * .28, s * .47), (s * .52, s * .38), (s * .46, s * .3), (s * .84, s * .16)]
    nodes = [pts[0], (s * .5, s * .42), pts[-1]]
    im.alpha_composite(_glow_layer(s, lambda d: d.line(pts, fill=(70, 230, 255, 230), width=int(s * .12), joint="curve"), s * .05))
    d = ImageDraw.Draw(im)
    d.line(pts, fill=(127, 243, 255, 255), width=int(s * .06), joint="curve")
    d.line(pts, fill=(244, 250, 255, 255), width=int(s * .025), joint="curve")
    for (x, y) in nodes:
        d.ellipse((x - s * .085, y - s * .085, x + s * .085, y + s * .085), fill=(255, 122, 26, 255))
        d.ellipse((x - s * .045, y - s * .045, x + s * .045, y + s * .045), fill=(255, 214, 160, 255))


def _hex(c, r, a0=-math.pi / 2):
    return [(c[0] + math.cos(a0 + k * math.pi / 3) * r, c[1] + math.sin(a0 + k * math.pi / 3) * r) for k in range(6)]


def icon_might(im, s):
    """Potência: núcleo azul com lâminas de energia laranja apontando para fora."""
    c = s / 2
    im.alpha_composite(_glow_layer(s, lambda d: d.ellipse((c - s * .3, c - s * .3, c + s * .3, c + s * .3), fill=(255, 122, 26, 170)), s * .08))
    d = ImageDraw.Draw(im)
    for k in range(4):
        a = k * math.pi / 2 - math.pi / 4
        tip = (c + math.cos(a) * s * .44, c + math.sin(a) * s * .44)
        l = (c + math.cos(a - .32) * s * .2, c + math.sin(a - .32) * s * .2)
        r = (c + math.cos(a + .32) * s * .2, c + math.sin(a + .32) * s * .2)
        d.polygon([l, tip, r], fill=(255, 176, 102, 255))
        d.line([(c + math.cos(a) * s * .22, c + math.sin(a) * s * .22), tip], fill=(255, 236, 210, 255), width=int(s * .02))
    d.polygon(_hex((c, c), s * .17), fill=(30, 91, 255, 255))
    d.polygon(_hex((c, c), s * .1), fill=(232, 244, 255, 255))


def icon_haste(im, s):
    """Ciclo acelerado: engrenagem com seta de rotação e rastros de velocidade."""
    c = s / 2
    im.alpha_composite(_glow_layer(s, lambda d: d.ellipse((c - s * .34, c - s * .34, c + s * .34, c + s * .34), outline=(70, 230, 255, 170), width=int(s * .07)), s * .05))
    d = ImageDraw.Draw(im)
    teeth = []
    for k in range(16):
        a = k * math.pi / 8
        r = s * (.3 if k % 2 == 0 else .24)
        for da in (-.12, .12):
            teeth.append((c + math.cos(a + da) * r, c + math.sin(a + da) * r))
    d.polygon(teeth, fill=(61, 139, 255, 255))
    d.ellipse((c - s * .14, c - s * .14, c + s * .14, c + s * .14), fill=(13, 20, 32, 255))
    d.arc((c - s * .1, c - s * .1, c + s * .1, c + s * .1), 200, 500, fill=(127, 243, 255, 255), width=int(s * .035))
    a = math.radians(140)
    tip = (c + math.cos(a) * s * .1, c + math.sin(a) * s * .1)
    d.polygon([(tip[0] - s * .06, tip[1] - s * .02), (tip[0] + s * .05, tip[1] - s * .04), (tip[0], tip[1] + s * .06)], fill=(127, 243, 255, 255))
    for k in range(3):
        y = c - s * .36 + k * s * .05
        d.line([(c + s * .16 + k * s * .04, y), (c + s * .42, y)], fill=(255, 176, 102, 220), width=int(s * .02))


def icon_thrusters(im, s):
    """Propulsores: dois bocais com chamas ciano e setas para frente."""
    c = s / 2
    for x in (c - s * .15, c + s * .15):
        im.alpha_composite(_glow_layer(s, lambda d, x=x: d.polygon([(x - s * .08, c + s * .08), (x + s * .08, c + s * .08), (x, c + s * .44)], fill=(70, 230, 255, 220)), s * .04))
        d = ImageDraw.Draw(im)
        d.polygon([(x - s * .05, c + s * .1), (x + s * .05, c + s * .1), (x, c + s * .34)], fill=(232, 244, 255, 255))
        d.polygon([(x - s * .1, c - s * .14), (x + s * .1, c - s * .14), (x + s * .07, c + s * .1), (x - s * .07, c + s * .1)], fill=(244, 246, 250, 255))
        d.line([(x - s * .085, c - s * .02), (x + s * .085, c - s * .02)], fill=(255, 122, 26, 255), width=int(s * .03))
    d = ImageDraw.Draw(im)
    for k in range(2):
        y = c - s * .26 - k * s * .1
        d.line([(c - s * .14, y + s * .07), (c, y), (c + s * .14, y + s * .07)], fill=(127, 243, 255, 230 - k * 80), width=int(s * .035), joint="curve")


def icon_plating(im, s):
    """Blindagem: escudo hexagonal com placa central e cruz de reparo."""
    c = s / 2
    im.alpha_composite(_glow_layer(s, lambda d: d.polygon(_hex((c, c), s * .4), fill=(61, 139, 255, 150)), s * .06))
    d = ImageDraw.Draw(im)
    d.polygon(_hex((c, c), s * .36), fill=(30, 91, 255, 255))
    d.polygon(_hex((c, c), s * .28), fill=(143, 176, 255, 255))
    d.polygon(_hex((c, c), s * .22), fill=(244, 246, 250, 255))
    w, l = s * .05, s * .13
    d.rectangle((c - w, c - l, c + w, c + l), fill=(255, 92, 110, 255))
    d.rectangle((c - l, c - w, c + l, c + w), fill=(255, 92, 110, 255))


def icon_magnet(im, s):
    """Ímã de fragmentos: ferradura que puxa cristais de XP."""
    c = s / 2
    for x, y, r in ((c - s * .02, c - s * .34, .05), (c + s * .22, c - s * .3, .04), (c - s * .25, c - s * .28, .035)):
        im.alpha_composite(_glow_layer(s, lambda g, x=x, y=y, r=r: g.ellipse((x - s * r * 2, y - s * r * 2, x + s * r * 2, y + s * r * 2), fill=(124, 255, 178, 170)), s * .03))
        d = ImageDraw.Draw(im)
        d.polygon([(x, y - s * r * 1.6), (x + s * r, y), (x, y + s * r * 1.6), (x - s * r, y)], fill=(124, 255, 178, 255))
    d = ImageDraw.Draw(im)
    d.arc((c - s * .3, c - s * .16, c + s * .3, c + s * .44), 0, 180, fill=(255, 92, 110, 255), width=int(s * .13))
    for x in (c - s * .3 + s * .065, c + s * .3 - s * .065):
        d.rectangle((x - s * .065, c - s * .02, x + s * .065, c + s * .15), fill=(255, 92, 110, 255))
        d.rectangle((x - s * .065, c - s * .1, x + s * .065, c - s * .02), fill=(244, 246, 250, 255))


def icon_precision(im, s):
    """Precisão: retícula com núcleo crítico laranja."""
    c = s / 2
    im.alpha_composite(_glow_layer(s, lambda d: d.ellipse((c - s * .08, c - s * .08, c + s * .08, c + s * .08), fill=(255, 122, 26, 230)), s * .05))
    d = ImageDraw.Draw(im)
    d.ellipse((c - s * .32, c - s * .32, c + s * .32, c + s * .32), outline=(127, 243, 255, 255), width=int(s * .035))
    d.ellipse((c - s * .18, c - s * .18, c + s * .18, c + s * .18), outline=(61, 139, 255, 255), width=int(s * .025))
    for a in (0, 90, 180, 270):
        r = math.radians(a)
        d.line([(c + math.cos(r) * s * .22, c + math.sin(r) * s * .22), (c + math.cos(r) * s * .44, c + math.sin(r) * s * .44)], fill=(244, 246, 250, 255), width=int(s * .035))
    d.ellipse((c - s * .05, c - s * .05, c + s * .05, c + s * .05), fill=(255, 214, 160, 255))


def icon_repair(im, s):
    """Nanorreparo: cápsula verde com partículas subindo."""
    c = s / 2
    im.alpha_composite(_glow_layer(s, lambda d: d.rounded_rectangle((c - s * .16, c - s * .3, c + s * .16, c + s * .36), s * .16, fill=(124, 255, 178, 150)), s * .06))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((c - s * .13, c - s * .26, c + s * .13, c + s * .32), s * .13, fill=(244, 246, 250, 255))
    d.rounded_rectangle((c - s * .13, c + s * .03, c + s * .13, c + s * .32), s * .13, fill=(60, 200, 130, 255))
    d.rectangle((c - s * .13, c + s * .03, c + s * .13, c + s * .1), fill=(60, 200, 130, 255))
    d.line([(c - s * .13, c + s * .03), (c + s * .13, c + s * .03)], fill=(30, 91, 255, 255), width=int(s * .025))
    for x, y, r in ((c + s * .26, c - s * .1, .035), (c + s * .32, c - s * .26, .025), (c - s * .27, c - s * .18, .03)):
        d.ellipse((x - s * r, y - s * r, x + s * r, y + s * r), fill=(124, 255, 178, 255))
    w, l = s * .025, s * .07
    d.rectangle((c - w, c + s * .17 - l, c + w, c + s * .17 + l), fill=(244, 246, 250, 255))
    d.rectangle((c - l, c + s * .17 - w, c + l, c + s * .17 + w), fill=(244, 246, 250, 255))


def card() -> None:
    """Moldura de carta de melhoria (9-slice). Filete claro e neutro: a raridade tinge por modulate."""
    w, h = 96 * SS, 128 * SS
    k = 14 * SS
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.polygon(chamfer_poly(SS, SS, w - SS - 1, h - SS - 1, k), fill=(18, 26, 40, 238))
    g = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(g).polygon(chamfer_poly(3 * SS, 3 * SS, w - 3 * SS - 1, h - 3 * SS - 1, k), outline=(235, 240, 250, 150), width=5 * SS)
    im.alpha_composite(g.filter(ImageFilter.GaussianBlur(3 * SS)))
    d = ImageDraw.Draw(im)
    pts = chamfer_poly(2 * SS, 2 * SS, w - 2 * SS - 1, h - 2 * SS - 1, k)
    d.line(pts + [pts[0]], fill=(240, 244, 252, 255), width=2 * SS)
    inner = chamfer_poly(7 * SS, 7 * SS, w - 7 * SS - 1, h - 7 * SS - 1, k - 4 * SS)
    d.line(inner + [inner[0]], fill=(240, 244, 252, 90), width=SS)
    _down(im).save(UI / "card.png")


def extra_icons() -> None:
    """Carta e ícones das melhorias (Issue #22); gerados por último, sem tocar nos existentes."""
    card()
    for name, fn in (("might", icon_might), ("haste", icon_haste), ("thrusters", icon_thrusters), ("plating", icon_plating),
                     ("magnet", icon_magnet), ("precision", icon_precision), ("repair", icon_repair)):
        icon(name, fn)


def objective_arrow() -> None:
    """Seta de objetivo na borda da tela (aponta para +x; o HUD gira): chevron magenta com brilho."""
    s = 48 * SS
    im = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    pts = [(s * .22, s * .18), (s * .84, s * .5), (s * .22, s * .82), (s * .38, s * .5)]
    im.alpha_composite(_glow_layer(s, lambda d: d.polygon(pts, fill=(225, 91, 255, 220)), s * .06))
    d = ImageDraw.Draw(im)
    d.polygon(pts, fill=(255, 138, 240, 255))
    d.line(pts + [pts[0]], fill=(255, 236, 252, 255), width=int(s * .035), joint="curve")
    _down(im).save(UI / "objective_arrow.png")


def phase_pip() -> None:
    """Marcador de fase na barra do chefe: losango dourado pequeno."""
    s = 16 * SS
    im = Image.new("RGBA", (s, s * 2), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    c = s / 2
    d.polygon([(c, 0), (s * .9, s), (c, s * 2 - 1), (s * .1, s)], fill=(255, 210, 122, 255))
    d.polygon([(c, s * .3), (s * .7, s), (c, s * 1.7), (s * .3, s)], fill=(255, 243, 200, 255))
    _down(im).save(UI / "phase_pip.png")


def boss_ui() -> None:
    """Barra de vida do chefe e marcadores (Issues #28/#29); gerados por último."""
    bar("bar_boss", 640, 22, (255, 79, 216), (138, 43, 255))
    objective_arrow()
    phase_pip()


def main() -> int:
    FX.mkdir(parents=True, exist_ok=True)
    UI.mkdir(parents=True, exist_ok=True)
    shadow_soft()
    glow_dot("spore", (124, 255, 178))
    glow_dot("spark_cyan", (70, 230, 255))
    glow_dot("spark_magenta", (225, 91, 255))
    panel()
    bar("bar_hp", 320, 26, (255, 92, 110), (170, 28, 60))
    bar("bar_xp", 520, 12, (127, 243, 255), (40, 130, 220))
    bar("bar_shield", 320, 26, (143, 176, 255), (61, 139, 255), frame=False)
    slot()
    icon("pulse", icon_pulse)
    icon("overload", icon_overload)
    icon("dash", icon_dash)
    icon("orbit", icon_orbit)
    icon("chain", icon_chain)
    extra_icons()
    boss_ui()
    print("efeitos e UI gerados")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

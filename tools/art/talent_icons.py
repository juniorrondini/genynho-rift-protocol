#!/usr/bin/env python3
"""Ícones dos talentos (#35) e peças de UI do HUB (#36), no mesmo estilo de effects_ui.py.

Uso: python tools/art/talent_icons.py
Saída: assets/ui/icon_<nome>.png, assets/ui/talent_node.png, assets/ui/prompt_key.png,
assets/effects/hub_backdrop.png (vazio do Rift atrás da plataforma flutuante)
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, str(Path(__file__).parent))
from effects_ui import FX, SS, UI, _down, _glow_layer, _hex, icon  # noqa: E402


def icon_shield(im, s):
    """Escudo de energia: escudo azul-claro com reflexo."""
    c = s / 2
    im.alpha_composite(_glow_layer(s, lambda d: d.ellipse((c - s * .4, c - s * .4, c + s * .4, c + s * .4), fill=(143, 176, 255, 150)), s * .06))
    d = ImageDraw.Draw(im)
    outer = [(c, c - s * .38), (c + s * .3, c - s * .24), (c + s * .26, c + s * .14), (c, c + s * .38),
             (c - s * .26, c + s * .14), (c - s * .3, c - s * .24)]
    inner = [(c, c - s * .28), (c + s * .21, c - s * .17), (c + s * .18, c + s * .1), (c, c + s * .27),
             (c - s * .18, c + s * .1), (c - s * .21, c - s * .17)]
    d.polygon(outer, fill=(61, 139, 255, 255))
    d.polygon(inner, fill=(143, 176, 255, 255))
    d.polygon([(c - s * .14, c - s * .14), (c - s * .02, c - s * .2), (c - s * .1, c + s * .06)], fill=(244, 250, 255, 255))
    d.line([(c, c - s * .28), (c, c + s * .27)], fill=(30, 91, 255, 255), width=int(s * .03))


def icon_resist(im, s):
    """Resistência: placas sobrepostas desviando um impacto."""
    c = s / 2
    d = ImageDraw.Draw(im)
    for k, col in enumerate(((61, 139, 255, 255), (127, 160, 220, 255), (232, 238, 250, 255))):
        o = (2 - k) * s * .07
        d.polygon(_hex((c - o, c + o), s * (.3 - k * .03)), fill=col)
    im.alpha_composite(_glow_layer(s, lambda g: g.line([(s * .84, s * .08), (s * .6, s * .32)], fill=(255, 122, 26, 230), width=int(s * .1)), s * .03))
    d = ImageDraw.Draw(im)
    d.line([(s * .84, s * .08), (s * .62, s * .3)], fill=(255, 214, 160, 255), width=int(s * .04))
    for a in (-0.7, 0.0, 0.7):
        d.line([(s * .6, s * .32), (s * .6 + math.cos(a + 2.4) * s * .12, s * .32 - math.sin(a + 2.4) * s * .12)],
               fill=(255, 176, 102, 255), width=int(s * .02))


def icon_revive(im, s):
    """Segundo Núcleo: cristal-núcleo com seta circular de retorno."""
    c = s / 2
    im.alpha_composite(_glow_layer(s, lambda d: d.ellipse((c - s * .22, c - s * .22, c + s * .22, c + s * .22), fill=(70, 230, 255, 200)), s * .07))
    d = ImageDraw.Draw(im)
    d.arc((c - s * .38, c - s * .38, c + s * .38, c + s * .38), 120, 400, fill=(255, 176, 102, 255), width=int(s * .06))
    a = math.radians(120)
    tip = (c + math.cos(a) * s * .38, c + math.sin(a) * s * .38)
    d.polygon([(tip[0] - s * .1, tip[1] - s * .02), (tip[0] + s * .06, tip[1] - s * .09), (tip[0] + s * .03, tip[1] + s * .09)],
              fill=(255, 176, 102, 255))
    d.polygon([(c, c - s * .2), (c + s * .12, c), (c, c + s * .2), (c - s * .12, c)], fill=(127, 243, 255, 255))
    d.polygon([(c, c - s * .2), (c + s * .12, c), (c, c)], fill=(232, 250, 255, 255))


def icon_area(im, s):
    """Campo ampliado: ondas concêntricas no chão a partir de um núcleo."""
    c = s / 2
    for k, r in enumerate((.42, .32, .22)):
        box = (c - s * r, c - s * r * .7, c + s * r, c + s * r * .7)
        im.alpha_composite(_glow_layer(s, lambda g, box=box: g.ellipse(box, outline=(70, 230, 255, 200), width=int(s * .04)), s * .02))
        d = ImageDraw.Draw(im)
        d.ellipse(box, outline=(127, 243, 255, 255 - k * 40), width=int(s * .025))
    d = ImageDraw.Draw(im)
    for a in (0, 90, 180, 270):
        r = math.radians(a)
        x, y = c + math.cos(r) * s * .44, c + math.sin(r) * s * .31
        d.polygon([(x + math.cos(r) * s * .05, y + math.sin(r) * s * .05), (x - math.sin(r) * s * .05, y + math.cos(r) * s * .05),
                   (x + math.sin(r) * s * .05, y - math.cos(r) * s * .05)], fill=(255, 176, 102, 255))
    d.ellipse((c - s * .08, c - s * .08, c + s * .08, c + s * .08), fill=(255, 214, 160, 255))


def _star(d, cx, cy, r, col):
    pts = []
    for k in range(8):
        a = -math.pi / 2 + k * math.pi / 4
        rr = r if k % 2 == 0 else r * .3
        pts.append((cx + math.cos(a) * rr, cy + math.sin(a) * rr))
    d.polygon(pts, fill=col)


def icon_luck(im, s):
    """Fortuna: estrela de quatro pontas dourada com brilhos menores."""
    c = s / 2
    im.alpha_composite(_glow_layer(s, lambda g: _star(g, c, c, s * .4, (255, 210, 122, 200)), s * .05))
    d = ImageDraw.Draw(im)
    _star(d, c, c, s * .36, (255, 210, 122, 255))
    _star(d, c, c, s * .2, (255, 243, 200, 255))
    _star(d, c + s * .3, c - s * .28, s * .1, (127, 243, 255, 255))
    _star(d, c - s * .3, c + s * .26, s * .08, (127, 243, 255, 255))


def icon_fragment(im, s):
    """Fragmentos de Núcleo: dois cristais âmbar facetados."""
    c = s / 2
    im.alpha_composite(_glow_layer(s, lambda d: d.ellipse((c - s * .3, c - s * .3, c + s * .3, c + s * .3), fill=(255, 122, 26, 150)), s * .08))
    d = ImageDraw.Draw(im)
    for (x, y, h, w) in ((c - s * .12, c + s * .06, .3, .1), (c + s * .1, c - s * .04, .4, .13)):
        top, bot = (x, y - s * h), (x, y + s * h * .6)
        mid = (x, y - s * h * .05)
        lp, rp = (x - s * w, mid[1]), (x + s * w, mid[1])
        d.polygon([top, rp, bot, lp], fill=(255, 140, 60, 255))
        d.polygon([top, mid, lp], fill=(255, 214, 160, 255))
        d.polygon([top, rp, mid], fill=(255, 176, 102, 255))
        d.line([top, rp, bot, lp, top], fill=(255, 236, 210, 255), width=int(s * .015))


def icon_purify(im, s):
    """Purificação: gota violeta dentro de um anel de runas."""
    c = s / 2
    im.alpha_composite(_glow_layer(s, lambda d: d.ellipse((c - s * .34, c - s * .34, c + s * .34, c + s * .34), outline=(199, 125, 255, 200), width=int(s * .06)), s * .05))
    d = ImageDraw.Draw(im)
    d.ellipse((c - s * .34, c - s * .34, c + s * .34, c + s * .34), outline=(232, 200, 255, 255), width=int(s * .02))
    for k in range(8):
        a = k * math.pi / 4
        x, y = c + math.cos(a) * s * .34, c + math.sin(a) * s * .34
        d.rectangle((x - s * .025, y - s * .025, x + s * .025, y + s * .025), fill=(199, 125, 255, 255))
    d.polygon([(c, c - s * .22), (c + s * .13, c + s * .04), (c - s * .13, c + s * .04)], fill=(199, 125, 255, 255))
    d.ellipse((c - s * .13, c - s * .06, c + s * .13, c + s * .19), fill=(199, 125, 255, 255))
    d.ellipse((c - s * .07, c - s * .02, c + s * .01, c + s * .07), fill=(244, 232, 255, 255))


def icon_xp(im, s):
    """Analisador: lente de varredura sobre um cristal de XP."""
    c = s / 2
    im.alpha_composite(_glow_layer(s, lambda g: g.polygon([(c, c - s * .02), (c + s * .12, c + s * .16), (c, c + s * .4), (c - s * .12, c + s * .16)],
                                                          fill=(124, 255, 178, 200)), s * .04))
    d = ImageDraw.Draw(im)
    d.polygon([(c, c + s * .02), (c + s * .1, c + s * .17), (c, c + s * .36), (c - s * .1, c + s * .17)], fill=(124, 255, 178, 255))
    d.ellipse((c - s * .3, c - s * .36, c + s * .3, c - s * .04), fill=(30, 91, 255, 255))
    d.ellipse((c - s * .3, c - s * .36, c + s * .3, c - s * .04), outline=(127, 243, 255, 255), width=int(s * .035))
    d.ellipse((c - s * .1, c - s * .3, c + s * .1, c - s * .1), fill=(244, 246, 250, 255))
    d.ellipse((c - s * .045, c - s * .245, c + s * .045, c - s * .155), fill=(30, 91, 255, 255))
    for dx in (-.16, 0.0, .16):
        d.line([(c + s * dx, c - s * .04), (c + s * dx * .4, c + s * .06)], fill=(127, 243, 255, 160), width=int(s * .015))


def icon_reroll(im, s):
    """Rerolagem: carta no centro e duas setas circulares."""
    c = s / 2
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((c - s * .13, c - s * .18, c + s * .13, c + s * .18), s * .03, fill=(244, 246, 250, 255))
    d.rounded_rectangle((c - s * .09, c - s * .14, c + s * .09, c + s * .14), s * .02, fill=(61, 139, 255, 255))
    d.polygon(_hex((c, c), s * .06), fill=(127, 243, 255, 255))
    for a0, a1, col in ((200, 330, (255, 176, 102, 255)), (20, 150, (127, 243, 255, 255))):
        d.arc((c - s * .38, c - s * .38, c + s * .38, c + s * .38), a0, a1, fill=col, width=int(s * .05))
        a = math.radians(a1)
        tip = (c + math.cos(a) * s * .38, c + math.sin(a) * s * .38)
        t = a + math.pi / 2
        d.polygon([(tip[0] + math.cos(t) * s * .09, tip[1] + math.sin(t) * s * .09),
                   (tip[0] + math.cos(a) * s * .07, tip[1] + math.sin(a) * s * .07),
                   (tip[0] - math.cos(a) * s * .07, tip[1] - math.sin(a) * s * .07)], fill=col)


def icon_vampiric(im, s):
    """Vampírico (afixo de elite, #27): gota vermelha sugada por duas presas."""
    c = s / 2
    im.alpha_composite(_glow_layer(s, lambda d: d.ellipse((c - s * .3, c - s * .26, c + s * .3, c + s * .34), fill=(255, 60, 90, 170)), s * .07))
    d = ImageDraw.Draw(im)
    for x in (c - s * .17, c + s * .17):
        d.polygon([(x - s * .09, c - s * .36), (x + s * .09, c - s * .36), (x, c - s * .06)], fill=(244, 240, 250, 255))
    d.polygon([(c, c - s * .1), (c + s * .15, c + s * .14), (c - s * .15, c + s * .14)], fill=(255, 70, 100, 255))
    d.ellipse((c - s * .15, c + s * .02, c + s * .15, c + s * .32), fill=(255, 70, 100, 255))
    d.ellipse((c - s * .08, c + s * .08, c - s * .01, c + s * .16), fill=(255, 200, 210, 255))


def icon_explosive(im, s):
    """Explosivo (afixo de elite): núcleo laranja com estilhaços em estrela."""
    c = s / 2
    im.alpha_composite(_glow_layer(s, lambda d: d.ellipse((c - s * .34, c - s * .34, c + s * .34, c + s * .34), fill=(255, 122, 26, 190)), s * .08))
    d = ImageDraw.Draw(im)
    pts = []
    for k in range(16):
        a = -math.pi / 2 + k * math.pi / 8
        r = s * (.44 if k % 2 == 0 else .22)
        pts.append((c + math.cos(a) * r, c + math.sin(a) * r))
    d.polygon(pts, fill=(255, 140, 50, 255))
    d.ellipse((c - s * .16, c - s * .16, c + s * .16, c + s * .16), fill=(255, 214, 160, 255))
    d.ellipse((c - s * .07, c - s * .07, c + s * .07, c + s * .07), fill=(255, 250, 235, 255))


def icon_rift(im, s):
    """Rift-tocado (afixo de elite): espiral magenta de uma fenda."""
    c = s / 2
    im.alpha_composite(_glow_layer(s, lambda d: d.ellipse((c - s * .36, c - s * .36, c + s * .36, c + s * .36), fill=(225, 91, 255, 170)), s * .07))
    d = ImageDraw.Draw(im)
    for k in range(3):
        r = s * (.36 - k * .1)
        a0 = k * 70
        d.arc((c - r, c - r, c + r, c + r), a0, a0 + 250, fill=(255, 138, 240, 255) if k != 1 else (127, 243, 255, 255), width=int(s * .05))
    d.ellipse((c - s * .06, c - s * .06, c + s * .06, c + s * .06), fill=(255, 236, 252, 255))


def icon_lock(im, s):
    """Personagem bloqueado (#37): cadeado holográfico selado pelo Rift (corpo violeta, arco ciano)."""
    c = s / 2
    im.alpha_composite(_glow_layer(s, lambda d: d.rounded_rectangle((c - s * .27, c - s * .04, c + s * .27, c + s * .34),
                                                                     radius=s * .07, fill=(199, 125, 255, 150)), s * .06))
    d = ImageDraw.Draw(im)
    d.arc((c - s * .19, c - s * .38, c + s * .19, c + s * .06), 180, 360, fill=(127, 243, 255, 255), width=int(s * .07))
    for x in (c - s * .19, c + s * .19):
        d.line((x, c - s * .16, x, c), fill=(127, 243, 255, 255), width=int(s * .07))
    d.rounded_rectangle((c - s * .27, c - s * .04, c + s * .27, c + s * .34), radius=s * .07, fill=(91, 58, 140, 255),
                        outline=(225, 91, 255, 255), width=int(s * .025))
    d.rounded_rectangle((c - s * .22, c + s * .0, c + s * .22, c + s * .07), radius=s * .03, fill=(154, 116, 214, 255))
    d.ellipse((c - s * .055, c + s * .1, c + s * .055, c + s * .21), fill=(255, 236, 252, 255))
    d.polygon([(c - s * .03, c + s * .18), (c + s * .03, c + s * .18), (c + s * .02, c + s * .28), (c - s * .02, c + s * .28)],
              fill=(255, 236, 252, 255))


def _bolt(c, s, k=1.0):
    return [(c + s * .06 * k, c - s * .36 * k), (c - s * .16 * k, c + s * .04 * k), (c - s * .01 * k, c + s * .04 * k),
            (c - s * .07 * k, c + s * .36 * k), (c + s * .17 * k, c - s * .06 * k), (c + s * .02 * k, c - s * .06 * k)]


def icon_surge(im, s):
    """Sobrecarga Energética (passiva, #25): raio ciano dentro de um arco de recarga laranja."""
    c = s / 2
    im.alpha_composite(_glow_layer(s, lambda d: d.polygon(_bolt(c, s), fill=(70, 230, 255, 220)), s * .07))
    d = ImageDraw.Draw(im)
    d.arc((c - s * .4, c - s * .4, c + s * .4, c + s * .4), 200, 470, fill=(255, 154, 61, 255), width=int(s * .055))
    a = math.radians(110)
    tip = (c + math.cos(a) * s * .4, c + math.sin(a) * s * .4)
    d.polygon([(tip[0] - s * .09, tip[1] - s * .05), (tip[0] + s * .08, tip[1] - s * .06), (tip[0], tip[1] + s * .09)],
              fill=(255, 154, 61, 255))
    d.polygon(_bolt(c, s), fill=(127, 243, 255, 255))
    d.polygon(_bolt(c, s, .55), fill=(240, 252, 255, 255))


def icon_shards(im, s):
    """Fragmentação (passiva): cristal violeta partindo-se em estilhaços para fora."""
    c = s / 2
    im.alpha_composite(_glow_layer(s, lambda d: d.ellipse((c - s * .3, c - s * .3, c + s * .3, c + s * .3), fill=(225, 91, 255, 170)), s * .08))
    d = ImageDraw.Draw(im)
    for k in range(6):
        a = -math.pi / 2 + k * math.pi / 3 + .3
        r0, r1 = s * .22, s * .44
        p0 = (c + math.cos(a) * r0, c + math.sin(a) * r0)
        p1 = (c + math.cos(a) * r1, c + math.sin(a) * r1)
        n = (-math.sin(a) * s * .045, math.cos(a) * s * .045)
        d.polygon([(p0[0] + n[0], p0[1] + n[1]), p1, (p0[0] - n[0], p0[1] - n[1])],
                  fill=(255, 138, 240, 255) if k % 2 == 0 else (199, 125, 255, 255))
    d.polygon([(c, c - s * .2), (c + s * .13, c), (c, c + s * .2), (c - s * .13, c)], fill=(160, 70, 220, 255))
    d.polygon([(c, c - s * .2), (c + s * .13, c), (c, c)], fill=(255, 220, 252, 255))
    d.line([(c - s * .07, c - s * .05), (c + s * .05, c + s * .08)], fill=(90, 30, 130, 255), width=int(s * .025))


def icon_thermal(im, s):
    """Núcleo Térmico (passiva): núcleo incandescente com chama laranja subindo."""
    c = s / 2
    im.alpha_composite(_glow_layer(s, lambda d: d.ellipse((c - s * .32, c - s * .26, c + s * .32, c + s * .38), fill=(255, 110, 30, 200)), s * .08))
    d = ImageDraw.Draw(im)
    flame = [(c, c - s * .42), (c + s * .1, c - s * .2), (c + s * .26, c - s * .12), (c + s * .28, c + s * .14),
             (c + s * .14, c + s * .34), (c - s * .14, c + s * .34), (c - s * .28, c + s * .14), (c - s * .22, c - s * .1),
             (c - s * .12, c - s * .04), (c - s * .08, c - s * .26)]
    d.polygon(flame, fill=(255, 122, 26, 255))
    inner = [(c + s * .02, c - s * .18), (c + s * .16, c + s * .06), (c + s * .1, c + s * .26), (c - s * .1, c + s * .26),
             (c - s * .16, c + s * .08), (c - s * .06, c - s * .02)]
    d.polygon(inner, fill=(255, 196, 90, 255))
    d.ellipse((c - s * .09, c + s * .06, c + s * .09, c + s * .24), fill=(255, 246, 220, 255))


def icon_reactive(im, s):
    """Escudo Reativo (passiva): escudo azul com rastro de dash atravessando."""
    c = s / 2
    d = ImageDraw.Draw(im)
    for k, a in enumerate((80, 150, 220)):
        y = c + s * (-.12 + k * .12)
        d.line([(s * .04, y), (s * .4, y)], fill=(127, 243, 255, a), width=int(s * .05))
    im.alpha_composite(_glow_layer(s, lambda g: g.ellipse((c - s * .26, c - s * .36, c + s * .38, c + s * .36), fill=(61, 139, 255, 160)), s * .06))
    d = ImageDraw.Draw(im)
    cx = c + s * .06
    outer = [(cx, c - s * .36), (cx + s * .28, c - s * .22), (cx + s * .24, c + s * .12), (cx, c + s * .36),
             (cx - s * .24, c + s * .12), (cx - s * .28, c - s * .22)]
    d.polygon(outer, fill=(61, 139, 255, 255))
    inner = [(cx, c - s * .26), (cx + s * .19, c - s * .16), (cx + s * .16, c + s * .08), (cx, c + s * .25),
             (cx - s * .16, c + s * .08), (cx - s * .19, c - s * .16)]
    d.polygon(inner, fill=(143, 176, 255, 255))
    d.polygon(_bolt(cx, s, .45), fill=(244, 250, 255, 255))


def icon_siphon(im, s):
    """Sifão de Dados (passiva): cristal de dados verde escorrendo para uma cruz de reparo."""
    c = s / 2
    im.alpha_composite(_glow_layer(s, lambda d: d.ellipse((c - s * .3, c - s * .3, c + s * .3, c + s * .3), fill=(124, 255, 178, 160)), s * .08))
    d = ImageDraw.Draw(im)
    d.polygon([(c - s * .18, c - s * .4), (c - s * .06, c - s * .26), (c - s * .18, c - s * .12), (c - s * .3, c - s * .26)],
              fill=(127, 243, 255, 255))
    for k in range(3):
        t = k / 3
        x = c - s * .14 + t * s * .16
        y = c - s * .08 + t * s * .1
        r = s * (.035 - k * .006)
        d.ellipse((x - r, y - r, x + r, y + r), fill=(124, 255, 178, 255))
    cx, cy, w, h = c + s * .1, c + s * .12, s * .1, s * .3
    d.rounded_rectangle((cx - w, cy - h, cx + w, cy + h), radius=s * .03, fill=(60, 210, 130, 255))
    d.rounded_rectangle((cx - h, cy - w, cx + h, cy + w), radius=s * .03, fill=(60, 210, 130, 255))
    d.rounded_rectangle((cx - w * .55, cy - h * .8, cx + w * .55, cy + h * .8), radius=s * .02, fill=(200, 255, 225, 255))
    d.rounded_rectangle((cx - h * .8, cy - w * .55, cx + h * .8, cy + w * .55), radius=s * .02, fill=(200, 255, 225, 255))


def icon_echo(im, s):
    """Eco do Dash (passiva): ondas de choque no chão a partir de uma pegada de propulsor."""
    c = s / 2
    d = ImageDraw.Draw(im)
    for k in range(3):
        rx, ry = s * (.2 + k * .1), s * (.1 + k * .05)
        cy = c + s * .14
        g = _glow_layer(s, lambda gd, rx=rx, ry=ry, cy=cy: gd.ellipse((c - rx, cy - ry, c + rx, cy + ry), outline=(127, 243, 255, 200), width=int(s * .04)), s * .02)
        im.alpha_composite(g)
        d = ImageDraw.Draw(im)
        d.ellipse((c - rx, cy - ry, c + rx, cy + ry), outline=(127, 243, 255, 255 - k * 60), width=int(s * .025))
    d.polygon([(c - s * .1, c - s * .38), (c + s * .1, c - s * .38), (c + s * .06, c + s * .02), (c - s * .06, c + s * .02)],
              fill=(61, 139, 255, 255))
    d.ellipse((c - s * .1, c - s * .44, c + s * .1, c - s * .3), fill=(244, 250, 255, 255))
    d.polygon([(c - s * .05, c + s * .02), (c + s * .05, c + s * .02), (c, c + s * .14)], fill=(255, 154, 61, 255))


def _gold_ring(im, s):
    """Moldura das armas evoluídas (#26): anel dourado fino, marca de evolução."""
    c = s / 2
    d = ImageDraw.Draw(im)
    # raio .42: as marcas em losango ficam a 3 px da borda do ícone (auditoria #48)
    d.ellipse((c - s * .42, c - s * .42, c + s * .42, c + s * .42), outline=(255, 214, 110, 255), width=int(s * .03))
    for a in (-90, 30, 150):
        x = c + math.cos(math.radians(a)) * s * .42
        y = c + math.sin(math.radians(a)) * s * .42
        d.polygon([(x, y - s * .05), (x + s * .04, y), (x, y + s * .05), (x - s * .04, y)], fill=(255, 236, 170, 255))


def icon_ion_storm(im, s):
    """Tempestade de Íons: raio ramificado com descargas em anel nos alvos."""
    c = s / 2
    pts = [(s * .2, s * .2), (s * .44, s * .4), (s * .36, s * .52), (s * .62, s * .7), (s * .8, s * .78)]
    im.alpha_composite(_glow_layer(s, lambda d: d.line(pts, fill=(127, 243, 255, 230), width=int(s * .09)), s * .05))
    d = ImageDraw.Draw(im)
    for (x, y) in (pts[0], pts[2], pts[4]):
        d.ellipse((x - s * .12, y - s * .06, x + s * .12, y + s * .06), outline=(127, 243, 255, 200), width=int(s * .02))
    d.line(pts, fill=(232, 252, 255, 255), width=int(s * .035))
    d.line([pts[1], (s * .66, s * .3)], fill=(232, 252, 255, 255), width=int(s * .025))
    for (x, y) in (pts[0], pts[2], pts[4]):
        d.ellipse((x - s * .05, y - s * .05, x + s * .05, y + s * .05), fill=(255, 176, 102, 255))
    _gold_ring(im, s)


def icon_solar_crown(im, s):
    """Coroa Solar: anel de cinco sóis incandescentes em volta de um núcleo."""
    c = s / 2
    im.alpha_composite(_glow_layer(s, lambda d: d.ellipse((c - s * .34, c - s * .34, c + s * .34, c + s * .34), outline=(255, 140, 40, 200), width=int(s * .08)), s * .05))
    d = ImageDraw.Draw(im)
    d.ellipse((c - s * .3, c - s * .3, c + s * .3, c + s * .3), outline=(255, 154, 61, 160), width=int(s * .02))
    for k in range(5):
        a = -math.pi / 2 + k * 2 * math.pi / 5
        x, y = c + math.cos(a) * s * .3, c + math.sin(a) * s * .3
        d.ellipse((x - s * .085, y - s * .085, x + s * .085, y + s * .085), fill=(255, 122, 26, 255))
        d.ellipse((x - s * .045, y - s * .045, x + s * .045, y + s * .045), fill=(255, 236, 190, 255))
    d.ellipse((c - s * .1, c - s * .1, c + s * .1, c + s * .1), fill=(61, 139, 255, 255))
    d.ellipse((c - s * .05, c - s * .05, c + s * .05, c + s * .05), fill=(200, 230, 255, 255))
    _gold_ring(im, s)


def icon_neural_net(im, s):
    """Rede Neural: nós ligados por sinapses, pulsos ricocheteando entre eles."""
    c = s / 2
    nodes = [(c, c - s * .26), (c + s * .25, c - s * .04), (c + s * .14, c + s * .26), (c - s * .16, c + s * .24),
             (c - s * .26, c - s * .06), (c, c + s * .02)]
    links = [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0), (5, 0), (5, 2), (5, 4), (5, 1), (5, 3)]
    im.alpha_composite(_glow_layer(s, lambda d: [d.line([nodes[a], nodes[b]], fill=(70, 230, 255, 200), width=int(s * .05)) for a, b in links], s * .03))
    d = ImageDraw.Draw(im)
    for a, b in links:
        d.line([nodes[a], nodes[b]], fill=(127, 243, 255, 255), width=int(s * .018))
    for k, (x, y) in enumerate(nodes):
        r = s * (.07 if k == 5 else .05)
        d.ellipse((x - r, y - r, x + r, y + r), fill=(61, 139, 255, 255) if k != 5 else (255, 154, 61, 255))
        d.ellipse((x - r * .45, y - r * .45, x + r * .45, y + r * .45), fill=(232, 250, 255, 255))
    _gold_ring(im, s)


def icon_singularity(im, s):
    """Singularidade: vórtice violeta em espiral com o núcleo escuro no centro."""
    c = s / 2
    im.alpha_composite(_glow_layer(s, lambda d: d.ellipse((c - s * .36, c - s * .36, c + s * .36, c + s * .36), fill=(199, 125, 255, 170)), s * .07))
    d = ImageDraw.Draw(im)
    for k in range(4):
        r = s * (.36 - k * .07)
        a0 = k * 55
        d.arc((c - r, c - r, c + r, c + r), a0, a0 + 230, fill=(255, 138, 240, 255) if k % 2 == 0 else (127, 243, 255, 255), width=int(s * .035))
    d.ellipse((c - s * .1, c - s * .1, c + s * .1, c + s * .1), fill=(20, 8, 36, 255), outline=(225, 91, 255, 255), width=int(s * .02))
    _gold_ring(im, s)


def talent_node() -> None:
    """Moldura hexagonal neutra do nó de talento (a cor do ramo tinge por modulate)."""
    s = 96 * SS
    im = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    c = s / 2
    im.alpha_composite(_glow_layer(s, lambda d: d.polygon(_hex((c, c), s * .46), fill=(255, 255, 255, 90)), s * .03))
    d = ImageDraw.Draw(im)
    d.polygon(_hex((c, c), s * .44), fill=(214, 222, 238, 255))
    d.polygon(_hex((c, c), s * .4), fill=(13, 20, 32, 240))
    d.polygon(_hex((c, c), s * .36), outline=(214, 222, 238, 140), width=int(s * .012))
    _down(im).save(UI / "talent_node.png")


def prompt_key() -> None:
    """Tecla de interação: placa clara com filete laranja (texto da tecla por cima)."""
    s = 48 * SS
    im = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((SS * 2, SS * 4, s - SS * 2, s - SS * 2), SS * 8, fill=(30, 40, 58, 255))
    d.rounded_rectangle((SS * 2, SS * 2, s - SS * 2, s - SS * 7), SS * 8, fill=(232, 238, 250, 255))
    d.rounded_rectangle((SS * 5, SS * 5, s - SS * 5, s - SS * 10), SS * 6, outline=(255, 122, 26, 255), width=SS * 2)
    _down(im).save(UI / "prompt_key.png")


def _fbm(h: int, w: int, rng: np.random.Generator, octaves: int = 6) -> np.ndarray:
    """Ruído fractal periódico (soma de oitavas de ruído de valor interpolado), em [0, 1]."""
    out = np.zeros((h, w), np.float32)
    amp, total = 1.0, 0.0
    for o in range(octaves):
        cells = 3 * 2 ** o
        grid = rng.random((cells, cells * w // h)).astype(np.float32)
        img = Image.fromarray((grid * 255).astype(np.uint8)).resize((w, h), Image.Resampling.BICUBIC)
        out += amp * np.asarray(img, np.float32) / 255.0
        total += amp
        amp *= 0.55
    out /= total
    return (out - out.min()) / (out.max() - out.min())


def hub_backdrop() -> None:
    """Vazio do Rift: azul-noite profundo, nebulosas ciano e violeta, estrelas e poeira."""
    w, h = 1920, 1080
    rng = np.random.default_rng(36)
    n1, n2, n3 = _fbm(h, w, rng), _fbm(h, w, rng), _fbm(h, w, rng, 4)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    vign = 1.0 - np.clip(np.hypot((xx - w / 2) / (w * 0.7), (yy - h / 2) / (h * 0.75)), 0, 1) ** 2
    base = np.array([10, 14, 28], np.float32)
    cyan = np.array([40, 150, 190], np.float32)
    violet = np.array([110, 50, 170], np.float32)
    c = np.clip((n1 - 0.5) * 2.4, 0, 1) ** 1.6 * (0.55 + 0.45 * n3)
    v = np.clip((n2 - 0.52) * 2.6, 0, 1) ** 1.8
    img = base[None, None] * (0.7 + 0.3 * vign[..., None]) + cyan[None, None] * c[..., None] * 0.55 + violet[None, None] * v[..., None] * 0.5
    im = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8), "RGB").filter(ImageFilter.GaussianBlur(2.0)).convert("RGBA")
    d = ImageDraw.Draw(im)
    for _ in range(900):   # estrelas: maioria minúscula, algumas com halo
        x, y = rng.uniform(0, w), rng.uniform(0, h)
        b = rng.uniform(0.25, 1.0) ** 2
        col = (int(180 + 75 * b), int(200 + 55 * b), 255, int(90 + 165 * b))
        r = 0.6 + b * 1.1
        d.ellipse((x - r, y - r, x + r, y + r), fill=col)
    glow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    for _ in range(40):
        x, y = rng.uniform(0, w), rng.uniform(0, h)
        r = rng.uniform(3, 7)
        gd.ellipse((x - r, y - r, x + r, y + r), fill=(150, 235, 255, 160))
    im.alpha_composite(glow.filter(ImageFilter.GaussianBlur(4)))
    im.convert("RGB").save(FX / "hub_backdrop.png")


def main() -> int:
    for name, fn in (("shield", icon_shield), ("resist", icon_resist), ("revive", icon_revive), ("area", icon_area),
                     ("luck", icon_luck), ("fragment", icon_fragment), ("purify", icon_purify), ("xp", icon_xp),
                     ("reroll", icon_reroll), ("vampiric", icon_vampiric), ("explosive", icon_explosive),
                     ("rift", icon_rift), ("lock", icon_lock), ("surge", icon_surge), ("shards", icon_shards),
                     ("thermal", icon_thermal), ("reactive", icon_reactive), ("siphon", icon_siphon), ("echo", icon_echo),
                     ("ion_storm", icon_ion_storm), ("solar_crown", icon_solar_crown), ("neural_net", icon_neural_net),
                     ("singularity", icon_singularity)):
        icon(name, fn)
    talent_node()
    prompt_key()
    hub_backdrop()
    print("ícones de talento e UI do HUB gerados")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

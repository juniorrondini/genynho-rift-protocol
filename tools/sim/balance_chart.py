#!/usr/bin/env python3
"""Gráfico do relatório de balanceamento (Issue #45): taxa de vitória por perfil contra a faixa-meta
e curva de nível mediana. Lê `data/balance/summary.json` e `runs.csv`.

Uso: .venv/Scripts/python tools/sim/balance_chart.py <saida.webp>
Só PIL (sem dependências extras). Uma série por painel; texto em tinta neutra, cor só nas marcas.
"""
from __future__ import annotations

import csv
import json
import statistics
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
BG, PANEL, GRID, INK, MUTED = "#0F131C", "#161C28", "#2A3242", "#E8ECF3", "#8E9BB3"
BAND = "#2F3A4E"
# ordem categórica fixa (identidade do perfil, nunca pelo ranking)
COLORS = {"novato": "#46E6FF", "veterano": "#FFB066", "mestre": "#C58BFF"}
PROFILES = ["novato", "veterano", "mestre"]


def font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont:
    for f in ("assets/ui/fonts/Manrope-ExtraBold.ttf" if bold else "assets/ui/fonts/Manrope-SemiBold.ttf",
              "C:/Windows/Fonts/segoeuib.ttf" if bold else "C:/Windows/Fonts/segoeui.ttf"):
        p = ROOT / f if not f.startswith("C:") else Path(f)
        if p.exists():
            return ImageFont.truetype(str(p), size)
    return ImageFont.load_default()


def main() -> int:
    out = Path(sys.argv[1])
    summary = json.loads((ROOT / "data/balance/summary.json").read_text(encoding="utf-8"))
    rows = list(csv.DictReader((ROOT / "data/balance/runs.csv").open(encoding="utf-8")))
    W, H = 1600, 760
    im = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(im)
    d.text((48, 28), "Balanceamento — 30 runs simuladas (seeds 1–10 por perfil)", fill=INK, font=font(30, True))
    d.text((48, 72), "Jogo real em headless jogado por um bot; metas do GDD em cinza.", fill=MUTED, font=font(18))

    # ---- painel 1: vitória por perfil x faixa-meta
    x0, y0, w, h = 48, 130, 700, 560
    d.rounded_rectangle((x0, y0, x0 + w, y0 + h), 14, fill=PANEL)
    d.text((x0 + 24, y0 + 18), "Taxa de vitória", fill=INK, font=font(22, True))
    px0, py0, pw, ph = x0 + 90, y0 + 70, w - 130, h - 140
    for v in range(0, 101, 25):
        y = py0 + ph - ph * v / 100
        d.line((px0, y, px0 + pw, y), fill=GRID, width=1)
        d.text((px0 - 56, y - 11), f"{v} %", fill=MUTED, font=font(16))
    bw = pw / len(PROFILES)
    for i, p in enumerate(PROFILES):
        lo, hi = summary["targets"]["win_rate"][p]
        cx = px0 + bw * (i + 0.5)
        d.rectangle((cx - bw * 0.36, py0 + ph - ph * hi, cx + bw * 0.36, py0 + ph - ph * lo), fill=BAND)
        wr = float(summary["profiles"][p]["win_rate"])
        top = py0 + ph - ph * wr
        d.rounded_rectangle((cx - 34, top, cx + 34, py0 + ph), 4, fill=COLORS[p])
        d.rectangle((cx - 34, top + 6, cx + 34, py0 + ph), fill=COLORS[p])   # cantos arredondados só no topo
        d.text((cx, top - 30), f"{round(wr * 100)} %", fill=INK, font=font(20, True), anchor="ma")
        d.text((cx, py0 + ph + 14), p, fill=INK, font=font(18, True), anchor="ma")
        d.text((cx, py0 + ph + 40), f"meta {round(lo * 100)}–{round(hi * 100)} %", fill=MUTED, font=font(15), anchor="ma")

    # ---- painel 2: curva de nível mediana por minuto
    x0, w = 780, W - 780 - 48
    d.rounded_rectangle((x0, y0, x0 + w, y0 + h), 14, fill=PANEL)
    d.text((x0 + 24, y0 + 18), "Nível mediano por minuto de jogo", fill=INK, font=font(22, True))
    px0, py0, pw, ph = x0 + 70, y0 + 70, w - 230, h - 140
    max_min, max_lvl = 12, 22
    for v in range(0, max_lvl + 1, 5):
        y = py0 + ph - ph * v / max_lvl
        d.line((px0, y, px0 + pw, y), fill=GRID, width=1)
        d.text((px0 - 40, y - 11), str(v), fill=MUTED, font=font(16))
    for m in range(0, max_min + 1, 2):
        x = px0 + pw * m / max_min
        d.text((x, py0 + ph + 12), f"{m}′", fill=MUTED, font=font(16), anchor="ma")
    # Rift às 11:00
    xr = px0 + pw * 11 / max_min
    d.line((xr, py0, xr, py0 + ph), fill="#5E6B82", width=2)
    d.text((xr - 6, py0 + 4), "Rift 11:00", fill=MUTED, font=font(15), anchor="ra")
    for p in PROFILES:
        runs = [r for r in rows if r["profile"] == p]
        pts = []
        for m in range(0, max_min + 1):
            lv = []
            for r in runs:
                if float(r["time"]) < m * 60:
                    continue
                times = json.loads(r["level_times"]) if r["level_times"].startswith("[") else []
                lv.append(1 + sum(1 for t in times if t <= m * 60))
            if len(lv) >= 3:
                pts.append((px0 + pw * m / max_min, py0 + ph - ph * statistics.median(lv) / max_lvl))
        if len(pts) > 1:
            d.line(pts, fill=COLORS[p], width=3, joint="curve")
            for x, y in pts:
                d.ellipse((x - 5, y - 5, x + 5, y + 5), fill=COLORS[p], outline=PANEL, width=2)
    for i, p in enumerate(PROFILES):   # legenda fixa (as curvas terminam juntas)
        ly = py0 + 10 + i * 30
        d.line((px0 + pw + 20, ly + 11, px0 + pw + 44, ly + 11), fill=COLORS[p], width=3)
        d.text((px0 + pw + 54, ly), p, fill=INK, font=font(17, True))
    out.parent.mkdir(parents=True, exist_ok=True)
    im.save(out, quality=90)
    print("ok", out)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

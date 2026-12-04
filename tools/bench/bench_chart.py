#!/usr/bin/env python3
"""Gráfico dos benchmarks (Issue #46): FPS médio (mediana das execuções) por número de inimigos,
nas qualidades Média e Alta, contra a meta de 60 FPS e o teto da horda no jogo (140).

Uso: .venv/Scripts/python tools/bench/bench_chart.py <saida.webp>
"""
from __future__ import annotations

import json
import statistics
import sys
from pathlib import Path

from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "sim"))
from balance_chart import BG, GRID, INK, MUTED, PANEL, font  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SERIES = {1: ("Média", "#46E6FF"), 2: ("Alta", "#FFB066")}
ENEMIES = [50, 100, 200, 400]


def main() -> int:
    out = Path(sys.argv[1])
    data = json.loads((ROOT / "data/benchmarks/results.json").read_text(encoding="utf-8"))
    W, H = 1400, 760
    im = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(im)
    d.text((48, 28), "Desempenho com a horda — FPS médio", fill=INK, font=font(30, True))
    d.text((48, 72), f"i5-10500T + UHD 630 · 300 projéteis + 150 fragmentos · mediana de {data['runs_per_case']} execuções",
           fill=MUTED, font=font(18))
    x0, y0, w, h = 48, 120, W - 96, 590
    d.rounded_rectangle((x0, y0, x0 + w, y0 + h), 14, fill=PANEL)
    px0, py0, pw, ph = x0 + 80, y0 + 40, w - 260, h - 110
    max_fps = 150
    for v in range(0, max_fps + 1, 30):
        y = py0 + ph - ph * v / max_fps
        d.line((px0, y, px0 + pw, y), fill=GRID, width=1)
        d.text((px0 - 50, y - 11), str(v), fill=MUTED, font=font(16))

    def xpos(n: int) -> float:
        return px0 + pw * ENEMIES.index(n) / (len(ENEMIES) - 1)

    # meta de 60 FPS e teto da horda no jogo
    y60 = py0 + ph - ph * 60 / max_fps
    for x in range(int(px0), int(px0 + pw), 14):
        d.line((x, y60, x + 7, y60), fill="#8E9BB3", width=2)
    d.text((px0 + pw + 12, y60 - 11), "meta 60", fill=MUTED, font=font(16))
    xcap = xpos(100) + (xpos(200) - xpos(100)) * 0.4   # 140 entre 100 e 200
    d.line((xcap, py0, xcap, py0 + ph), fill="#5E6B82", width=2)
    d.text((xcap + 8, py0 + 4), "teto do jogo: 140 vivos", fill=MUTED, font=font(15))
    for n in ENEMIES:
        d.text((xpos(n), py0 + ph + 14), f"{n} inimigos", fill=INK, font=font(17, True), anchor="ma")
    for i, (q, (name, color)) in enumerate(SERIES.items()):
        pts = []
        for n in ENEMIES:
            runs = [r["avg_fps"] for r in data["runs"] if r["quality"] == q and r["enemies"] == n]
            if runs:
                pts.append((xpos(n), py0 + ph - ph * min(max_fps, statistics.median(runs)) / max_fps, statistics.median(runs)))
        d.line([(x, y) for x, y, _ in pts], fill=color, width=3, joint="curve")
        for x, y, v in pts:
            d.ellipse((x - 6, y - 6, x + 6, y + 6), fill=color, outline=PANEL, width=2)
            other = [r["avg_fps"] for r in data["runs"] if r["quality"] != q and abs(xpos(r["enemies"]) - x) < 1]
            above = not other or v >= statistics.median(other)
            d.text((x + 10, y - 30 if above else y + 8), f"{v:.0f}", fill=INK, font=font(16, True))
        ly = py0 + 10 + i * 30
        d.line((px0 + pw + 20, ly + 50, px0 + pw + 44, ly + 50), fill=color, width=3)
        d.text((px0 + pw + 54, ly + 39), name, fill=INK, font=font(17, True))
    out.parent.mkdir(parents=True, exist_ok=True)
    im.save(out, quality=90)
    print("ok", out)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

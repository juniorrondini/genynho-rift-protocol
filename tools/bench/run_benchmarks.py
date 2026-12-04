#!/usr/bin/env python3
"""Benchmarks de estresse (Issue #46): 50/100/200/400 inimigos nas qualidades Média e Alta.

Uso: .venv/Scripts/python tools/bench/run_benchmarks.py [--runs 3] [--seconds 10] [--report-only]

Cada cenário roda `--screen=bench` (arena real, vsync desligado, FPS ilimitado) com o jogador
invulnerável cercado pela horda, `PROJECTILES` projéteis ativos e `GEMS` fragmentos de XP no chão
(o meio de uma run tardia). Grava `data/benchmarks/results.json` e `docs/BENCHMARKS.md`.
Não roda com outro processo pesado aberto: o número mede a máquina inteira.
"""
from __future__ import annotations

import argparse
import json
import os
import platform
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT_JSON = ROOT / "data" / "benchmarks" / "results.json"
OUT_MD = ROOT / "docs" / "BENCHMARKS.md"
ENEMIES = [50, 100, 200, 400]
QUALITIES = {1: "Média", 2: "Alta"}
PROJECTILES = 300
GEMS = 150
TARGET_FPS = 60.0
HARDWARE = "Intel i5-10500T, Intel UHD Graphics 630 (iGPU), 16 GB RAM, Windows 11 Pro"


def godot() -> str:
    env = os.environ.get("GODOT")
    if env:
        return env
    return str(ROOT.parent / "_toolchain" / "godot" / "Godot_v4.7.2-stable_win64_console.exe")


def run_one(enemies: int, quality: int, seconds: float) -> dict:
    cmd = [godot(), "--path", str(ROOT), "--resolution", "1600x900", "--",
           "--screen=bench", f"--bench-enemies={enemies}", f"--bench-count={PROJECTILES}",
           f"--bench-gems={GEMS}", f"--bench-seconds={seconds}", f"--quality={quality}",
           "--profile=bench", "--profile-reset"]
    p = subprocess.run(cmd, capture_output=True, text=True, timeout=seconds + 120)
    m = re.search(r"^BENCH (\{.*\})$", p.stdout, re.M)
    if not m:
        raise RuntimeError(f"sem linha BENCH ({enemies} inimigos, q{quality}):\n{p.stdout[-2000:]}\n{p.stderr[-2000:]}")
    return json.loads(m.group(1))


def fmt(v: float) -> str:
    return f"{v:.0f}"


def write_md(data: dict) -> None:
    rows = []
    for q, qname in QUALITIES.items():
        for e in ENEMIES:
            runs = [r for r in data["runs"] if r["quality"] == q and r["enemies"] == e]
            if not runs:
                continue
            avg = " / ".join(fmt(r["avg_fps"]) for r in runs)
            low = " / ".join(fmt(r["p1_low_fps"]) for r in runs)
            worst = " / ".join(f"{r['worst_frame_ms']:.0f}" for r in runs)
            phys = f"{min(r['avg_physics_ms'] for r in runs):.1f}–{max(r['avg_physics_ms'] for r in runs):.1f}"
            ok = "sim" if min(r["avg_fps"] for r in runs) >= TARGET_FPS else "**não**"
            rows.append(f"| {qname} | {e} | {avg} | {low} | {worst} ms | {phys} ms | {ok} |")
    md = f"""# Benchmarks (Issue #46)

Gerado por `tools/bench/run_benchmarks.py` em {data['date']}. Meta: **60 FPS médios** na máquina de
referência com a qualidade adequada a ela.

## Hardware e configuração

- **Máquina:** {HARDWARE}
- **Godot** 4.7.2, renderizador `{data['renderer']}`, GPU `{data['gpu']}`, janela 1600×900 (viewport 1920×1080)
- **Cenário:** arena de combate real (terreno, 130+ props, luzes), jogador invulnerável cercado
  pela horda (inimigos reaparecem ao morrer), **{PROJECTILES} projéteis** ativos que atravessam tudo
  (acertos contínuos, pior caso) e **{GEMS} fragmentos de XP** no chão; vsync desligado e FPS
  ilimitado, 3 s de aquecimento, {data['seconds']:.0f} s medidos, {data['runs_per_case']} execuções por cenário.
- **1% low** = FPS do percentil 99 do tempo de frame.

## Resultados

| Qualidade | Inimigos | FPS médio | 1% low | Pior frame | Física | ≥ 60 FPS |
|---|---|---|---|---|---|---|
{chr(10).join(rows)}

## Como reproduzir

```powershell
.venv/Scripts/python tools/bench/run_benchmarks.py --runs 3 --seconds 10
# um cenário isolado:
& $env:GODOT --path . -- --screen=bench --bench-enemies=200 --bench-count={PROJECTILES} --bench-gems={GEMS} --quality=1
```

{data.get('notes', '')}
"""
    OUT_MD.write_text(md, encoding="utf-8")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--runs", type=int, default=3)
    ap.add_argument("--seconds", type=float, default=10.0)
    ap.add_argument("--report-only", action="store_true")
    ap.add_argument("--notes", type=Path, help="markdown acrescentado ao fim do relatório")
    a = ap.parse_args()
    if a.report_only:
        data = json.loads(OUT_JSON.read_text(encoding="utf-8"))
    else:
        runs = []
        for q in QUALITIES:
            for e in ENEMIES:
                for i in range(a.runs):
                    r = run_one(e, q, a.seconds)
                    r["quality"] = q
                    runs.append(r)
                    print(f"q{q} {e:>3} inimigos #{i + 1}: {r['avg_fps']} FPS (1% low {r['p1_low_fps']})", flush=True)
        import datetime
        data = {"date": datetime.date.today().isoformat(), "seconds": a.seconds, "runs_per_case": a.runs,
                "projectiles": PROJECTILES, "gems": GEMS, "renderer": runs[0]["renderer"], "gpu": runs[0]["gpu"],
                "host": platform.platform(), "runs": runs}
    if a.notes:
        data["notes"] = a.notes.read_text(encoding="utf-8")
    OUT_JSON.parent.mkdir(parents=True, exist_ok=True)
    OUT_JSON.write_text(json.dumps(data, indent=2, ensure_ascii=False), encoding="utf-8")
    write_md(data)
    print("ok", OUT_MD)
    return 0


if __name__ == "__main__":
    sys.exit(main())

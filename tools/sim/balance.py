#!/usr/bin/env python3
"""Lote de simulações de run completa e relatório de balanceamento (Issue #45).

Roda `tools/sim/run_sim.gd` (um processo Godot headless por run, `--fixed-fps 60`) para cada
perfil x seed, em paralelo, e grava:
  data/balance/runs.csv          uma linha por run (planilha para abrir em qualquer editor)
  data/balance/summary.json      agregados por perfil (usados pelo teste de metas)
  docs/BALANCE_REPORT.md         relatório: metas, resultados, curva de nível, economia

Uso:
  python tools/sim/balance.py --seeds 1-10 --profiles novato,veterano,mestre --jobs 10
  python tools/sim/balance.py --report-only        # refaz o relatório do runs.csv existente

Metas (docs/GDD.md, Issue #45): duração da run 11–14 min (Rift às 10:00 + chefe); vitória
30–55 % no perfil novato, 55–80 % no veterano, ≥ 80 % no mestre.
"""
from __future__ import annotations

import argparse
import csv
import json
import os
import statistics
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT_DIR = ROOT / "data" / "balance"
REPORT = ROOT / "docs" / "BALANCE_REPORT.md"
TARGETS = {
    "duration_min": (11.0, 14.0),
    "win_rate": {"novato": (0.30, 0.55), "veterano": (0.55, 0.80), "mestre": (0.80, 1.00)},
}
FIELDS = ["profile", "seed", "result", "time", "kills", "elites", "level", "fragments_earned",
          "fragments", "damage_taken", "reached_boss", "boss_time", "hp_at_boss", "level_at_boss",
          "talents_spent", "weapons", "picks", "level_times"]


def godot() -> str:
    env = os.environ.get("GODOT")
    if env:
        return env
    local = ROOT.parent / "_toolchain" / "godot" / "Godot_v4.7.2-stable_win64_console.exe"
    return str(local)


def run_one(profile: str, seed: int, timeout: int) -> dict | None:
    args = [godot(), "--headless", "--fixed-fps", "60", "--path", str(ROOT), "-s", "res://tools/sim/run_sim.gd",
            "--", f"--seed={seed}", f"--sim-profile={profile}", f"--profile=sim_{profile}_{seed}",
            "--profile-reset", "--auto-ability"]
    try:
        out = subprocess.run(args, capture_output=True, text=True, encoding="utf-8", errors="replace",
                             timeout=timeout).stdout
    except subprocess.TimeoutExpired:
        print(f"  {profile} seed {seed}: tempo esgotado", flush=True)
        return None
    for line in out.splitlines():
        if line.startswith("RUN_SIM "):
            row = json.loads(line[len("RUN_SIM "):])
            print(f"  {profile:9s} seed {seed:3d}: {row['result']:8s} {row['time'] / 60:5.1f} min  nível {row['level']:2d}",
                  flush=True)
            return row
    print(f"  {profile} seed {seed}: sem resultado", flush=True)
    return None


def parse_range(s: str) -> list[int]:
    out: list[int] = []
    for part in s.split(","):
        if "-" in part:
            a, b = part.split("-")
            out += list(range(int(a), int(b) + 1))
        else:
            out.append(int(part))
    return out


def write_csv(rows: list[dict]) -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    with open(OUT_DIR / "runs.csv", "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=FIELDS)
        w.writeheader()
        for r in sorted(rows, key=lambda r: (r["profile"], r["seed"])):
            w.writerow({k: json.dumps(r[k], ensure_ascii=False) if isinstance(r.get(k), (dict, list)) else r.get(k)
                        for k in FIELDS})


def read_csv() -> list[dict]:
    rows = []
    with open(OUT_DIR / "runs.csv", encoding="utf-8") as f:
        for r in csv.DictReader(f):
            for k in ("time", "boss_time", "hp_at_boss", "damage_taken"):
                r[k] = float(r[k])
            for k in ("seed", "kills", "elites", "level", "fragments_earned", "fragments", "level_at_boss",
                      "talents_spent"):
                r[k] = int(r[k])
            r["reached_boss"] = r["reached_boss"] in ("True", "true", "1")
            for k in ("weapons", "picks", "level_times"):
                r[k] = json.loads(r[k])
            rows.append(r)
    return rows


def summarize(rows: list[dict]) -> dict:
    out = {}
    for prof in ("novato", "veterano", "mestre"):
        rs = [r for r in rows if r["profile"] == prof]
        if not rs:
            continue
        wins = [r for r in rs if r["result"] == "vitoria"]
        out[prof] = {
            "runs": len(rs),
            "win_rate": round(len(wins) / len(rs), 3),
            "reached_boss": round(sum(r["reached_boss"] for r in rs) / len(rs), 3),
            "duration_min_median": round(statistics.median(r["time"] for r in rs) / 60, 2),
            "duration_win_min_median": round(statistics.median(r["time"] for r in wins) / 60, 2) if wins else None,
            "death_min_median": round(statistics.median(r["time"] for r in rs if r["result"] != "vitoria") / 60, 2)
            if len(wins) < len(rs) else None,
            "level_median": statistics.median(r["level"] for r in rs),
            "level_at_boss_median": statistics.median(r["level_at_boss"] for r in rs if r["reached_boss"])
            if any(r["reached_boss"] for r in rs) else None,
            "kills_median": statistics.median(r["kills"] for r in rs),
            "fragments_median": statistics.median(r["fragments"] for r in rs),
            "boss_time_median": round(statistics.median(r["boss_time"] for r in rs if r["reached_boss"]), 1)
            if any(r["reached_boss"] for r in rs) else None,
            "talents_spent": rs[0]["talents_spent"],
        }
    return out


def level_curve(rows: list[dict], prof: str) -> list[float]:
    """Nível mediano ao fim de cada minuto (0..12)."""
    rs = [r for r in rows if r["profile"] == prof]
    curve = []
    for m in range(0, 13):
        lv = [1 + sum(1 for x in r["level_times"] if x <= m * 60) for r in rs if r["time"] >= m * 60]
        curve.append(statistics.median(lv) if lv else float("nan"))
    return curve


def report(rows: list[dict], summary: dict, notes: str) -> None:
    lo, hi = TARGETS["duration_min"]
    lines = ["# Relatório de balanceamento (Issue #45)", "",
             "Gerado por `python tools/sim/balance.py` a partir de `data/balance/runs.csv` (uma linha por",
             "run simulada). Cada run é o jogo real em modo headless (`tools/sim/run_sim.gd`, 60 passos de",
             "física por segundo de jogo) jogado por um bot simples (`tools/sim/run_bot.gd`): foge da horda,",
             "pega XP quando está calmo, escolhe cartas por uma heurística de jogador comum, vai à arena",
             "quando o Rift abre e luta com o comportamento do playtest do chefe (#29). O bot não usa",
             "eventos do mapa (santuário, terminal, baús selados), então é um jogador mais fraco que a média.",
             "", "## Metas", "",
             f"- Duração de uma run vencida: **{lo:g}–{hi:g} min** (Rift às 11:00 + luta com o Guardião).",
             "- Taxa de vitória: " + ", ".join(f"**{p}** {a * 100:.0f}–{b * 100:.0f} %"
                                                  for p, (a, b) in TARGETS["win_rate"].items()) + ".",
             "- Perfis: novato = sem talentos; veterano = 300 fragmentos em talentos (≈ 6–8 runs);",
             "  mestre = 1500 fragmentos.", "", "## Resultados", "",
             "| Perfil | Runs | Vitória | Meta | Chegou ao chefe | Duração (vitória) | Morte (mediana) | Nível final | Nível no chefe | Luta com o chefe | Abates | Fragmentos/run |",
             "|---|---|---|---|---|---|---|---|---|---|---|---|"]
    for prof, s in summary.items():
        a, b = TARGETS["win_rate"][prof]
        ok = "✅" if a <= s["win_rate"] <= b else "⚠️"
        dur = s["duration_win_min_median"]
        dur_txt = f"{dur:.1f} min {'✅' if dur and lo <= dur <= hi else '⚠️'}" if dur else "—"
        death = f"{s['death_min_median']:.1f} min" if s["death_min_median"] else "—"
        lines.append(f"| {prof} | {s['runs']} | {s['win_rate'] * 100:.0f} % {ok} | {a * 100:.0f}–{b * 100:.0f} % | "
                     f"{s['reached_boss'] * 100:.0f} % | {dur_txt} | {death} | {s['level_median']} | "
                     f"{s['level_at_boss_median'] if s['level_at_boss_median'] is not None else '—'} | "
                     f"{s['boss_time_median'] if s['boss_time_median'] is not None else '—'} s | "
                     f"{s['kills_median']} | {s['fragments_median']} |")
    lines += ["", "## Curva de nível (mediana ao fim de cada minuto)", "",
              "| Perfil | " + " | ".join(f"{m}′" for m in range(13)) + " |",
              "|---|" + "---|" * 13]
    for prof in summary:
        lines.append(f"| {prof} | " + " | ".join("—" if c != c else f"{c:g}" for c in level_curve(rows, prof)) + " |")
    nov = summary.get("novato")
    if nov:
        per_run = max(1.0, float(nov["fragments_median"]))
        lines += ["", "## Economia", "",
                  f"- Fragmentos por run do novato (mediana, já com a regra de derrota): **{per_run:g}**.",
                  f"- Runs até o perfil veterano (300 investidos): **≈ {300 / per_run:.1f}**; até o mestre "
                  f"(1500): **≈ {1500 / max(per_run, float(summary.get('veterano', nov)['fragments_median'])):.0f}** "
                  "(fragmentos do veterano por run)."]
    lines += ["", "## Ajustes desta rodada", "", notes.strip() or "—", ""]
    REPORT.write_text("\n".join(lines), encoding="utf-8")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--seeds", default="1-10")
    ap.add_argument("--profiles", default="novato,veterano,mestre")
    ap.add_argument("--jobs", type=int, default=max(1, (os.cpu_count() or 4) - 2))
    ap.add_argument("--timeout", type=int, default=3600)
    ap.add_argument("--report-only", action="store_true")
    ap.add_argument("--notes", default="", help="arquivo com o texto de ajustes desta rodada")
    a = ap.parse_args()
    if a.report_only:
        rows = read_csv()
    else:
        jobs = [(p, s) for p in a.profiles.split(",") for s in parse_range(a.seeds)]
        print(f"{len(jobs)} runs em {a.jobs} processos", flush=True)
        with ThreadPoolExecutor(a.jobs) as ex:
            rows = [r for r in ex.map(lambda j: run_one(j[0], j[1], a.timeout), jobs) if r is not None]
        write_csv(rows)
    summary = summarize(rows)
    (OUT_DIR / "summary.json").write_text(json.dumps({"targets": TARGETS, "profiles": summary}, indent=2,
                                                     ensure_ascii=False), encoding="utf-8")
    notes = Path(a.notes).read_text(encoding="utf-8") if a.notes else ""
    report(rows, summary, notes)
    print(json.dumps(summary, indent=2, ensure_ascii=False))


if __name__ == "__main__":
    sys.exit(main())

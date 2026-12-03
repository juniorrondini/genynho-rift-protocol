#!/usr/bin/env python3
"""Abre uma cena no Godot, captura o viewport após N frames e sai (autoload DevTools).

Uso: python tools/screenshot.py <res://cena.tscn | -> <saida.png> [--frames 120]
"-" usa a cena principal. Requer $GODOT (ou o caminho padrão do toolchain).
"""
import argparse
import os
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_GODOT = Path(r"D:\GAME BONITO\_toolchain\godot\Godot_v4.7.2-stable_win64_console.exe")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("scene")
    ap.add_argument("out")
    ap.add_argument("--frames", type=int, default=120)
    ap.add_argument("--resolution", default="1920x1080")
    ap.add_argument("--extra", default="", help="args extras para a cena, ex.: --player-cell=0,0")
    a = ap.parse_args()
    godot = os.environ.get("GODOT") or str(DEFAULT_GODOT)
    out = Path(a.out).resolve()
    cmd = [godot, "--path", str(ROOT), "--resolution", a.resolution]
    if a.scene != "-":
        cmd.append(a.scene)
    cmd += ["--", f"--screenshot={out.as_posix()}", f"--frames={a.frames}"] + a.extra.split()
    r = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=300)
    errors = [ln for ln in (r.stdout + r.stderr).splitlines() if "ERROR" in ln or "SCRIPT ERROR" in ln]
    for ln in errors:
        print(ln)
    ok = out.exists()
    print("screenshot:", out if ok else "FALHOU")
    return 0 if ok and r.returncode == 0 else 1


if __name__ == "__main__":
    sys.exit(main())

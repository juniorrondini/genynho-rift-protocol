#!/usr/bin/env python3
"""Pós-processamento da cinemática de abertura e codificação para o Godot (Ogg Theora).

Uso: .venv/Scripts/python tools/art/intro_post.py [--raw DIR] [--frames-only]
     .venv/Scripts/python tools/art/intro_post.py --menu      # fundo animado do menu

Entrada: quadros PNG de tools/art/intro_cinematic.py (tools/art/_work/intro/raw).
Saída: assets/cinematics/intro.ogv (1280×720, 24 fps, sem áudio: a trilha
assets/audio/music/intro.wav toca pelo barramento de música do jogo, respeitando o volume).

Por quadro:
  - bloom em três escalas, só das áreas claras (cristal, Rift, veias, jato);
  - vinheta suave e grão leve;
  - fade de entrada, lampejo magenta quando o Rift rasga, clarão branco na passagem para a
    floresta e escurecimento no fim (o título entra por cima no Godot).
"""
from __future__ import annotations

import argparse
import shutil
import subprocess
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
RAW = ROOT / "tools" / "art" / "_work" / "intro" / "raw"
POST = ROOT / "tools" / "art" / "_work" / "intro" / "post"
OUT = ROOT / "assets" / "cinematics" / "intro.ogv"
MENU_RAW = ROOT / "tools" / "art" / "_work" / "menu_sky" / "raw"
MENU_OUT = ROOT / "assets" / "cinematics" / "menu_sky.ogv"
STARS = ROOT / "assets" / "effects" / "hub_backdrop.png"
LOOP = 240     # 10 s de laço
BLEND = 48     # 2 s fundidos (fim -> início)
FPS = 24


def bump(t: float, center: float, rise: float, fall: float) -> float:
    """0→1→0 em volta de `center` (sobe em `rise` s, desce em `fall` s)."""
    if t < center - rise or t > center + fall:
        return 0.0
    if t <= center:
        x = (t - (center - rise)) / rise
    else:
        x = 1.0 - (t - center) / fall
    return x * x * (3 - 2 * x)


def bloom(img: np.ndarray) -> np.ndarray:
    # só o que brilha de verdade: claro E saturado (Rift, cristais, veias, jato); o corpo branco
    # do Genynho não estoura
    mx = img.max(axis=-1)
    sat = (mx - img.min(axis=-1)) / (mx + 1e-4)
    bright = img * (np.clip((mx - 0.72) / 0.28, 0, 1) * (0.15 + 0.85 * sat))[..., None]
    h, w = mx.shape
    out = np.zeros_like(img)
    small = Image.fromarray((np.clip(bright, 0, 1) * 255).astype(np.uint8)).resize((w // 4, h // 4), Image.BILINEAR)
    for radius, weight in ((2, 0.5), (6, 0.45), (16, 0.45)):
        b = small.filter(ImageFilter.GaussianBlur(radius)).resize((w, h), Image.BILINEAR)
        out += np.asarray(b, np.float32) / 255.0 * weight
    return out


def grade(img: np.ndarray, t: float, rng: np.random.Generator, vign: np.ndarray) -> np.ndarray:
    x = img + bloom(img)
    x = x * vign[..., None]
    # cores de acento por momento
    magenta = np.array([1.0, 0.31, 0.85], np.float32)
    white = np.array([1.0, 0.97, 1.0], np.float32)
    x = x + magenta * 0.35 * bump(t, 5.95, 0.15, 0.6)               # o Rift rasga
    flash = bump(t, 15.5, 0.35, 0.55)                               # mergulho -> floresta
    x = x * (1 - flash) + white * flash
    x = x + np.array([0.55, 0.1, 0.5], np.float32) * 0.12 * bump(t, 18.55, 0.05, 0.4)   # pouso
    fade = min(1.0, t / 1.2) * (1.0 - 0.55 * min(1.0, max(0.0, (t - 20.4) / 1.4)))
    x = x * fade
    x = x + rng.normal(0, 0.012, x.shape[:2])[..., None].astype(np.float32)               # grão
    return np.clip(x, 0, 1)


def menu_loop() -> int:
    """Fundo do menu: a nebulosa (escurecida) sobre o campo de estrelas fixo do HUB, em laço de
    10 s sem emenda: os quadros 240–287 se fundem com os 0–47."""
    frames = sorted(p for p in MENU_RAW.glob("*.png") if p.stem.isdigit())
    if len(frames) < LOOP + BLEND:
        print("faltam quadros em", MENU_RAW)
        return 1
    post = POST.parent / "menu_post"
    if post.exists():
        shutil.rmtree(post)
    post.mkdir(parents=True)
    stars = np.asarray(Image.open(STARS).convert("RGB"), np.float32) / 255.0

    def load(i: int) -> np.ndarray:
        return np.asarray(Image.open(frames[i]).convert("RGB"), np.float32) / 255.0

    for i in range(LOOP):
        neb = load(i)
        if i < BLEND:
            k = i / BLEND
            neb = neb * k + load(i + LOOP) * (1 - k)
        out = np.clip(stars + neb * 0.42, 0, 1)
        Image.fromarray((out * 255 + 0.5).astype(np.uint8)).save(post / f"{i:04d}.png")
    MENU_OUT.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-framerate", str(FPS), "-i", str(post / "%04d.png"),
                    "-c:v", "libtheora", "-q:v", "7", "-pix_fmt", "yuv420p", "-an", str(MENU_OUT)], check=True)
    print(f"{MENU_OUT.relative_to(ROOT)}  {MENU_OUT.stat().st_size / 1e6:.1f} MB")
    return 0


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--raw", type=Path, default=RAW)
    ap.add_argument("--frames-only", action="store_true")
    ap.add_argument("--menu", action="store_true")
    a = ap.parse_args()
    if a.menu:
        return menu_loop()
    frames = sorted(p for p in a.raw.glob("*.png") if p.stem.isdigit())
    if not frames:
        print("sem quadros em", a.raw)
        return 1
    if POST.exists():
        shutil.rmtree(POST)
    POST.mkdir(parents=True)
    rng = np.random.default_rng(24)
    w, h = Image.open(frames[0]).size
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    r = np.hypot((xx - w / 2) / (w / 2), (yy - h / 2) / (h / 2))
    vign = (1.0 - 0.32 * np.clip(r - 0.45, 0, 1) ** 1.5).astype(np.float32)
    for f in frames:
        i = int(f.stem)
        img = np.asarray(Image.open(f).convert("RGB"), np.float32) / 255.0
        out = grade(img, i / FPS, rng, vign)
        Image.fromarray((out * 255 + 0.5).astype(np.uint8)).save(POST / f.name)
    print(f"{len(frames)} quadros pós-processados")
    if a.frames_only:
        return 0
    OUT.parent.mkdir(parents=True, exist_ok=True)
    cmd = ["ffmpeg", "-y", "-loglevel", "error", "-framerate", str(FPS), "-i", str(POST / "%04d.png"),
           "-c:v", "libtheora", "-q:v", "6", "-pix_fmt", "yuv420p", "-an", str(OUT)]
    subprocess.run(cmd, check=True)
    print(f"{OUT.relative_to(ROOT)}  {OUT.stat().st_size / 1e6:.1f} MB")
    return 0


if __name__ == "__main__":
    sys.exit(main())

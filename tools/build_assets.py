#!/usr/bin/env python3
"""Pipeline completo de arte em um comando (Skill asset-pipeline-automation).

Uso:
  .venv/Scripts/python tools/build_assets.py                 # tudo
  .venv/Scripts/python tools/build_assets.py --only terrain,props
  .venv/Scripts/python tools/build_assets.py --skip-render    # reprocessa renders existentes

Etapas: genynho, slime, beetle, drone (Blender 8 direções -> atlas + SpriteFrames), portrait,
props (Blender -> atlas), terrain (Python -> tiles + TileSet), ui (Python), manifest+validate.
Requer $BLENDER (ou tools/env.ps1). Falha alto em qualquer erro.
"""
from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ART = ROOT / "tools" / "art"
WORK = ART / "_work"
PY = sys.executable
DEFAULT_BLENDER = Path(r"D:\GAME BONITO\_toolchain\blender-5.2.5-windows-x64\blender.exe")


def blender() -> str:
    b = os.environ.get("BLENDER") or (str(DEFAULT_BLENDER) if DEFAULT_BLENDER.exists() else "")
    if not b:
        sys.exit("ERRO: defina BLENDER (ver tools/env.example.ps1)")
    return b


def run(cmd: list[str]) -> None:
    print("$", " ".join(Path(c).name if i == 0 else c for i, c in enumerate(cmd)), flush=True)
    r = subprocess.run(cmd, cwd=ROOT)
    if r.returncode != 0:
        sys.exit(f"ERRO: etapa falhou ({r.returncode})")


def bl(script: str, *args: str) -> None:
    run([blender(), "-b", "--factory-startup", "-P", str(ART / script), "--", *args])


def step_genynho(render: bool) -> None:
    raw = WORK / "genynho" / "raw"
    if render:
        bl("render_genynho.py", str(raw))
    run([PY, str(ART / "process_sprites.py"), str(raw), "genynho", "assets/characters/genynho"])


def _enemy_step(name: str):
    """Inimigo pré-renderizado: tools/art/<name>_model.py -> assets/enemies/<name>/."""
    def step(render: bool) -> None:
        raw = WORK / name / "raw"
        if render:
            bl("render_character.py", f"{name}_model", str(raw))
        run([PY, str(ART / "process_sprites.py"), str(raw), name, f"assets/enemies/{name}"])
    return step


step_slime = _enemy_step("slime")
step_beetle = _enemy_step("beetle")
step_drone = _enemy_step("drone")
step_guardian = _enemy_step("guardian")


def step_portrait(render: bool) -> None:
    raw = WORK / "portrait"
    if render:
        bl("render_portrait.py", str(raw))
    run([PY, str(ART / "process_portrait.py"), str(raw)])


def step_props(render: bool) -> None:
    raw = WORK / "props" / "raw"
    if render:
        bl("render_props.py", str(raw))
    run([PY, str(ART / "process_props.py"), str(raw), "assets/art/props/forest"])


def step_hub(render: bool) -> None:
    raw = WORK / "hub" / "raw"
    if render:
        bl("render_props.py", str(raw), "all", "hub_models")
    run([PY, str(ART / "process_props.py"), str(raw), "assets/art/props/hub", "hub_props"])


def step_events(render: bool) -> None:
    raw = WORK / "events" / "raw"
    if render:
        bl("render_props.py", str(raw), "all", "event_models")
    run([PY, str(ART / "process_props.py"), str(raw), "assets/art/props/events", "event_props"])


def step_ruins(render: bool) -> None:
    raw = WORK / "ruins" / "raw"
    if render:
        bl("render_props.py", str(raw), "all", "ruins_models")
    run([PY, str(ART / "process_props.py"), str(raw), "assets/art/props/ruins", "ruins_props"])


def step_terrain(_render: bool) -> None:
    run([PY, str(ART / "terrain.py")])
    run([PY, str(ART / "terrain.py"), "--biome", "ruins"])


def step_ui(_render: bool) -> None:
    run([PY, str(ART / "effects_ui.py")])
    run([PY, str(ART / "talent_icons.py")])


def step_vfx(_render: bool) -> None:
    run([PY, str(ART / "vfx.py")])


def step_cinematics(render: bool) -> None:
    """Abertura (~1 h de render na iGPU) e fundo animado do menu: Blender -> pós -> Ogg Theora."""
    if render:
        bl("intro_cinematic.py", str(WORK / "intro" / "raw"))
        bl("menu_sky.py", str(WORK / "menu_sky" / "raw"))
    run([PY, str(ROOT / "tools" / "audio" / "intro_music.py")])
    run([PY, str(ART / "intro_post.py")])
    run([PY, str(ART / "intro_post.py"), "--menu"])


def step_sfx(_render: bool) -> None:
    run([PY, str(ROOT / "tools" / "audio" / "sfx.py")])
    run([PY, str(ROOT / "tools" / "audio" / "music.py")])


def write_manifest() -> None:
    atlases = []
    for js in sorted(ROOT.glob("assets/**/*_atlas.json")) + sorted(ROOT.glob("assets/art/props/**/*.json")):
        img = js.with_suffix(".png")
        atlases.append({"image": img.relative_to(ROOT).as_posix(), "map": js.relative_to(ROOT).as_posix()})
    sprites = [{"path": p.relative_to(ROOT).as_posix(), "anchor": "center"} for p in sorted(ROOT.glob("assets/ui/*.png"))]
    sprites += [{"path": p.relative_to(ROOT).as_posix(), "anchor": "center"} for p in sorted(ROOT.glob("assets/effects/*.png"))]
    sprites += [{"path": p.relative_to(ROOT).as_posix(), "anchor": "tile"} for p in sorted(ROOT.glob("assets/tilesets/**/*.png"))]
    audio = [{"path": p.relative_to(ROOT).as_posix()} for p in sorted(ROOT.glob("assets/audio/**/*.wav"))]
    manifest = {"version": 1, "atlases": atlases, "sprites": sprites, "audio": audio}
    (ROOT / "data" / "asset_manifest.json").write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    print(f"manifesto: {len(atlases)} atlas, {len(sprites)} sprites, {len(audio)} sons")


STEPS = {"genynho": step_genynho, "slime": step_slime, "beetle": step_beetle, "drone": step_drone, "guardian": step_guardian, "portrait": step_portrait, "props": step_props, "hub": step_hub, "events": step_events, "ruins": step_ruins,
         "terrain": step_terrain, "ui": step_ui, "vfx": step_vfx, "sfx": step_sfx, "cinematics": step_cinematics}


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", default="")
    ap.add_argument("--skip-render", action="store_true")
    a = ap.parse_args()
    names = a.only.split(",") if a.only else list(STEPS)
    for n in names:
        print(f"== {n}", flush=True)
        STEPS[n](not a.skip_render)
    write_manifest()
    run([PY, str(ROOT / "tools" / "validate_assets.py")])
    for d in (WORK / "props").glob("sprites*"):
        shutil.rmtree(d, ignore_errors=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())

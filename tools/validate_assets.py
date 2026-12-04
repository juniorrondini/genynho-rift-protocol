#!/usr/bin/env python3
"""Valida o manifesto de assets (Skill asset-pipeline-automation, passo 3/6).

Falha (exit 1) se:
- um sprite/atlas referenciado em data/asset_manifest.json não existir;
- uma entrada não tiver âncora definida;
- um frame de atlas apontar para fora da imagem;
- um som não for WAV PCM 16 bits mono 44,1 kHz, estiver vazio ou saturado (clipping).
"""
import json
import sys
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MANIFEST = ROOT / "data" / "asset_manifest.json"


def main() -> int:
    if not MANIFEST.exists():
        print(f"ERRO: manifesto ausente: {MANIFEST}")
        return 1
    data = json.loads(MANIFEST.read_text(encoding="utf-8"))
    errors: list[str] = []
    count = 0
    for atlas in data.get("atlases", []):
        img_path = ROOT / atlas["image"]
        map_path = ROOT / atlas["map"]
        if not img_path.exists():
            errors.append(f"atlas ausente: {atlas['image']}")
            continue
        if not map_path.exists():
            errors.append(f"mapa ausente: {atlas['map']}")
            continue
        from PIL import Image
        with Image.open(img_path) as im:
            w, h = im.size
        frames = json.loads(map_path.read_text(encoding="utf-8"))
        frames = frames.get("frames", frames)
        for name, f in frames.items():
            count += 1
            if "anchorX" not in f or "anchorY" not in f:
                errors.append(f"{atlas['map']}:{name} sem âncora")
            if f["x"] < 0 or f["y"] < 0 or f["x"] + f["w"] > w or f["y"] + f["h"] > h:
                errors.append(f"{atlas['map']}:{name} fora do atlas")
    for sprite in data.get("sprites", []):
        count += 1
        if not (ROOT / sprite["path"]).exists():
            errors.append(f"sprite ausente: {sprite['path']}")
        if "anchor" not in sprite:
            errors.append(f"sprite sem âncora: {sprite['path']}")
    for snd in data.get("audio", []):
        count += 1
        path = ROOT / snd["path"]
        if not path.exists():
            errors.append(f"som ausente: {snd['path']}")
            continue
        try:
            with wave.open(str(path)) as w:
                fmt = (w.getnchannels(), w.getsampwidth(), w.getframerate())
                pcm = w.readframes(w.getnframes())
        except wave.Error as exc:
            errors.append(f"som inválido: {snd['path']} ({exc})")
            continue
        # efeitos: mono/16 bits/44,1 kHz; música e ambiente (laços longos, #42): 22,05 kHz basta
        expected = (1, 2, 22050) if snd["path"].startswith("assets/audio/music/") else (1, 2, 44100)
        if fmt != expected:
            errors.append(f"som fora do padrão (mono/16 bits/{expected[2] / 1000:g} kHz): {snd['path']} {fmt}")
        samples = memoryview(pcm).cast("h")
        if len(samples) == 0:
            errors.append(f"som vazio: {snd['path']}")
        elif max(abs(min(samples)), max(samples)) >= 32767:
            errors.append(f"som saturado: {snd['path']}")
    for e in errors:
        print("ERRO:", e)
    print(f"{count} referências verificadas, {len(errors)} erro(s)")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())

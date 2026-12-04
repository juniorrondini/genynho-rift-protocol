#!/usr/bin/env python3
"""Gera os dados das Ruínas Digitais (Issue #49) a partir dos da floresta.

Uso: .venv/Scripts/python tools/data/biome_variants.py

Os inimigos e o chefe das ruínas são variantes dos da floresta: mesma arte com outra paleta
(`hue_shift_deg`/`saturation` no shader do sprite) e atributos multiplicados. Gerar a partir da
floresta mantém o balanceamento (#45) propagado: ajustou a floresta, rode de novo.

Saída:
  data/enemies/ruins/<id>.tres     variantes dos inimigos
  data/bosses/guardian_ruins.tres  variante do chefe
  data/spawning/ruins_waves.tres   ondas da floresta apontando para as variantes
"""
from __future__ import annotations

import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

# id -> (nome, matiz em graus, saturação, cor da luz)
ENEMIES = {
    "slime": ("ENEMY_SLIME_RUINS", 118.0, 1.1, "Color(0.24, 1, 0.72, 0.5)"),     # roxo -> verde-circuito
    "beetle": ("ENEMY_BEETLE_RUINS", 75.0, 0.85, "Color(0.27, 0.9, 1, 0.35)"),   # carapaça -> aço com veios ciano
    "drone": ("ENEMY_DRONE_RUINS", -60.0, 1.2, "Color(1, 0.31, 0.64, 0.55)"),     # magenta -> anomalia rosa
}
# Ruínas: segundo bioma, mais duro que a floresta (GDD: progressão de dificuldade por bioma).
MULT = {"max_health": 1.35, "contact_damage": 1.15, "move_speed": 1.05, "xp_value": 1.25}
BOSS_MULT = {"max_health": 1.3, "contact_damage": 1.15}
BOSS_HUE = (100.0, 0.85)


def _scale_field(text: str, field: str, mult: float, integer: bool = False) -> str:
    def rep(m: re.Match) -> str:
        v = float(m.group(2)) * mult
        return f"{m.group(1)}{int(round(v))}" if integer else f"{m.group(1)}{round(v, 1)}"
    new, n = re.subn(rf"^({field} = )([0-9.]+)$", rep, text, count=1, flags=re.M)
    assert n == 1, f"campo {field} ausente"
    return new


def _set_after(text: str, anchor_field: str, lines: str) -> str:
    new, n = re.subn(rf"^({anchor_field} = .*)$", lambda m: m.group(1) + "\n" + lines, text, count=1, flags=re.M)
    assert n == 1, f"âncora {anchor_field} ausente"
    return new


def enemy_variant(eid: str) -> str:
    name, hue, sat, light = ENEMIES[eid]
    t = (ROOT / "data" / "enemies" / f"{eid}.tres").read_text(encoding="utf-8")
    t = re.sub(r'^id = &"[^"]+"$', f'id = &"{eid}_ruins"', t, count=1, flags=re.M)
    t = re.sub(r'^name_key = "[^"]+"$', f'name_key = "{name}"', t, count=1, flags=re.M)
    for f, m in MULT.items():
        t = _scale_field(t, f, m, integer=(f == "xp_value"))
    t = re.sub(r"^(hue_shift_deg|saturation) = .*\n", "", t, flags=re.M)
    t = _set_after(t, "name_key", f"hue_shift_deg = {hue}\nsaturation = {sat}")
    t, n = re.subn(r"^light_color = .*$", f"light_color = {light}", t, count=1, flags=re.M)
    assert n == 1, "light_color ausente"
    return t


def boss_variant() -> str:
    t = (ROOT / "data" / "bosses" / "guardian.tres").read_text(encoding="utf-8")
    t = re.sub(r'^id = &"guardian"$', 'id = &"guardian_ruins"', t, count=1, flags=re.M)
    t = re.sub(r'^name_key = "BOSS_GUARDIAN"$', 'name_key = "BOSS_GUARDIAN_RUINS"', t, count=1, flags=re.M)
    for f, m in BOSS_MULT.items():
        t = _scale_field(t, f, m)
    t = re.sub(r"^(hue_shift_deg|saturation) = .*\n", "", t, flags=re.M)
    t = _set_after(t, "name_key", f"hue_shift_deg = {BOSS_HUE[0]}\nsaturation = {BOSS_HUE[1]}")
    t = re.sub(r"^reward_fragments_min = (\d+)$", lambda m: f"reward_fragments_min = {int(m.group(1)) * 3 // 2}", t, flags=re.M)
    t = re.sub(r"^reward_fragments_max = (\d+)$", lambda m: f"reward_fragments_max = {int(m.group(1)) * 3 // 2}", t, flags=re.M)
    t = re.sub(r'^reward_unlock = &"[^"]*"$', 'reward_unlock = &""', t, flags=re.M)
    # o chefe das ruínas invoca drones das ruínas (o mesmo padrão, outra variante)
    t = t.replace('[ext_resource type="SpriteFrames"',
                  '[ext_resource type="Resource" path="res://data/enemies/ruins/drone.tres" id="9_summon"]\n'
                  '[ext_resource type="SpriteFrames"', 1)
    t = re.sub(r"^summon = .*\n", "", t, flags=re.M)
    t = _set_after(t, "saturation", 'summon = ExtResource("9_summon")')
    return t


def waves() -> str:
    t = (ROOT / "data" / "spawning" / "forest_waves.tres").read_text(encoding="utf-8")
    for eid in ENEMIES:
        t = t.replace(f'path="res://data/enemies/{eid}.tres"', f'path="res://data/enemies/ruins/{eid}.tres"')
    return t


def main() -> int:
    out = ROOT / "data" / "enemies" / "ruins"
    out.mkdir(parents=True, exist_ok=True)
    for eid in ENEMIES:
        (out / f"{eid}.tres").write_text(enemy_variant(eid), encoding="utf-8")
    (ROOT / "data" / "bosses" / "guardian_ruins.tres").write_text(boss_variant(), encoding="utf-8")
    (ROOT / "data" / "spawning" / "ruins_waves.tres").write_text(waves(), encoding="utf-8")
    print("ok", sorted(p.name for p in out.iterdir()))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

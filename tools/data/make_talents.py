"""Gera data/talents/*.tres (Issue #34) e as chaves de tradução em data/i18n/strings.csv.

Uma tabela é a fonte: ramo, anel, custo, níveis, pré-requisitos, efeitos (atributo/tipo -> valor
por nível) e mecânicas. Posições radiais: ramo i no ângulo i·360/7 (a partir do topo), anel t a
RING·t px do Núcleo; irmãos no mesmo anel se abrem em leque. Rodar de novo dá o mesmo resultado.
"""
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "data" / "talents"
CSV = ROOT / "data" / "i18n" / "strings.csv"
RING = 150.0
FAN_DEG = 13.0

BRANCHES = ["OFFENSE", "DEFENSE", "MOBILITY", "ENERGY", "TECHNOLOGY", "EXPLORATION", "PURIFICATION"]

# id, ramo, anel, custo, max_rank, requisitos, efeitos, mecânicas, nome, descrição
T = [
    ("off_power", 0, 1, 10, 5, [], {"damage/inc": 0.05}, {}, "Potência", "+5% de dano por nível."),
    ("off_precision", 0, 2, 15, 3, ["off_power"], {"crit_chance/flat": 0.03}, {}, "Precisão", "+3% de chance de crítico por nível."),
    ("off_overload", 0, 3, 20, 3, ["off_precision"], {"crit_mult/inc": 0.15}, {}, "Sobrecarga", "+15% de dano crítico por nível."),
    ("off_core_breaker", 0, 4, 60, 1, ["off_overload"], {"damage/more": 0.10}, {}, "Quebra-Núcleo", "10% a mais de dano, multiplicado à parte."),
    ("def_plating", 1, 1, 10, 5, [], {"max_health/flat": 10.0}, {}, "Blindagem", "+10 de vida máxima por nível."),
    ("def_hardening", 1, 2, 15, 3, ["def_plating"], {"resist_physical/flat": 0.05}, {}, "Têmpera", "+5% de resistência física por nível."),
    ("def_shield", 1, 2, 20, 3, ["def_plating"], {"shield/flat": 15.0}, {}, "Escudo de Fase", "+15 de escudo por nível. O escudo absorve dano e volta após 4 s sem levar dano."),
    ("def_second_core", 1, 3, 80, 1, ["def_shield"], {}, {"revive": 1}, "Núcleo Reserva", "Uma vez por run, volta com 50% da vida ao ser destruído."),
    ("mob_thrusters", 2, 1, 10, 5, [], {"move_speed/inc": 0.04}, {}, "Propulsores", "+4% de velocidade por nível."),
    ("mob_dash", 2, 2, 15, 3, ["mob_thrusters"], {"dash_cooldown/inc": -0.08}, {}, "Dash Rápido", "−8% de recarga do dash por nível."),
    ("mob_magnet", 2, 2, 10, 3, ["mob_thrusters"], {"pickup_radius/inc": 0.10}, {}, "Ímã de Dados", "+10% de raio de coleta por nível."),
    ("en_capacitor", 3, 1, 12, 5, [], {"cooldown_reduction/flat": 0.03}, {}, "Capacitor", "−3% de recarga das armas por nível."),
    ("en_field", 3, 2, 15, 3, ["en_capacitor"], {"area/inc": 0.08}, {}, "Campo Expandido", "+8% de área por nível (órbita, alcance do raio, projétil)."),
    ("en_resonance", 3, 2, 12, 3, ["en_capacitor"], {"resist_energy/flat": 0.06}, {}, "Ressonância", "+6% de resistência a energia por nível."),
    ("en_overclock", 3, 3, 50, 1, ["en_field"], {}, {"start_level": 1}, "Overclock", "A arma inicial começa um nível acima."),
    ("tec_nanites", 4, 1, 12, 5, [], {"regen/flat": 0.2}, {}, "Nanorreparo", "+0,2 de vida por segundo por nível."),
    ("tec_analyzer", 4, 2, 15, 3, ["tec_nanites"], {"xp_gain/inc": 0.06}, {}, "Analisador", "+6% de XP por nível."),
    ("tec_reroll", 4, 3, 25, 2, ["tec_analyzer"], {}, {"rerolls": 1}, "Recompilar", "+1 rerolagem no level up por nível."),
    ("exp_salvage", 5, 1, 15, 5, [], {"fragment_gain/inc": 0.06}, {}, "Recuperação", "+6% de fragmentos por nível."),
    ("exp_fortune", 5, 2, 20, 3, ["exp_salvage"], {"luck/flat": 0.3}, {}, "Fortuna", "+0,3 de sorte por nível: cartas raras aparecem mais."),
    ("exp_scavenger", 5, 3, 40, 1, ["exp_fortune"], {"fragment_gain/more": 0.10}, {}, "Catador do Rift", "10% a mais de fragmentos, multiplicado à parte."),
    ("pur_filter", 6, 1, 12, 3, [], {"resist_corruption/flat": 0.06}, {}, "Filtro", "+6% de resistência à corrupção por nível."),
    ("pur_cleanse", 6, 2, 15, 3, ["pur_filter"], {"max_health/inc": 0.05}, {}, "Núcleo Purificado", "+5% de vida máxima por nível."),
    ("pur_aegis", 6, 3, 25, 2, ["pur_cleanse"], {"shield/flat": 10.0, "shield/inc": 0.20}, {}, "Égide", "+10 de escudo e +20% de escudo por nível."),
]

# ícone de cada talento (assets/ui/icon_<nome>.png; tools/art/talent_icons.py e effects_ui.py)
ICONS = {
    "off_power": "might", "off_precision": "precision", "off_overload": "overload", "off_core_breaker": "chain",
    "def_plating": "plating", "def_hardening": "resist", "def_shield": "shield", "def_second_core": "revive",
    "mob_thrusters": "thrusters", "mob_dash": "dash", "mob_magnet": "magnet",
    "en_capacitor": "haste", "en_field": "area", "en_resonance": "resist", "en_overclock": "pulse",
    "tec_nanites": "repair", "tec_analyzer": "xp", "tec_reroll": "reroll",
    "exp_salvage": "fragment", "exp_fortune": "luck", "exp_scavenger": "fragment",
    "pur_filter": "purify", "pur_cleanse": "repair", "pur_aegis": "shield",
}


def gd_value(v):
    if isinstance(v, float):
        return repr(v)
    return str(v)


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for f in OUT.glob("*.tres"):
        f.unlink()
    # posições: irmãos (mesmo ramo e anel) em leque
    groups = {}
    for t in T:
        groups.setdefault((t[1], t[2]), []).append(t[0])
    keys = []
    for (tid, br, tier, cost, max_rank, req, eff, mech, name, desc) in T:
        sibs = groups[(br, tier)]
        k = sibs.index(tid) - (len(sibs) - 1) / 2.0
        ang = math.radians(-90.0 + br * 360.0 / 7.0 + k * FAN_DEG * 2.0 / max(1, tier) * 1.5)
        x, y = math.cos(ang) * RING * tier, math.sin(ang) * RING * tier
        up = tid.upper()
        keys.append((f"TALENT_{up}", name))
        keys.append((f"TALENT_{up}_DESC", desc))
        reqs = ", ".join(f'&"{r}"' for r in req)
        effd = ", ".join(f'"{a}": {gd_value(b)}' for a, b in eff.items())
        mechd = ", ".join(f'"{a}": {gd_value(b)}' for a, b in mech.items())
        txt = f'''[gd_resource type="Resource" script_class="TalentDef" load_steps=3 format=3]

[ext_resource type="Script" path="res://scripts/defs/talent_def.gd" id="1_t"]
[ext_resource type="Texture2D" path="res://assets/ui/icon_{ICONS[tid]}.png" id="2_i"]

[resource]
script = ExtResource("1_t")
id = &"{tid}"
name_key = "TALENT_{up}"
description_key = "TALENT_{up}_DESC"
branch = {br}
tier = {tier}
cost = {cost}
max_rank = {max_rank}
requires = Array[StringName]([{reqs}])
position = Vector2({x:.1f}, {y:.1f})
effects = {{{effd}}}
mechanics = {{{mechd}}}
icon = ExtResource("2_i")
'''
        (OUT / f"{tid}.tres").write_text(txt, encoding="utf-8", newline="\n")
    # tradução: linhas existentes intactas; as chaves TALENT_* são regravadas ao fim
    lines = [ln for ln in CSV.read_text(encoding="utf-8").splitlines() if not ln.startswith("TALENT_")]
    for k, v in keys:
        lines.append(k + ',"' + v.replace('"', '""') + '"')
    CSV.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
    print(f"{len(T)} talentos em {OUT}")


if __name__ == "__main__":
    main()

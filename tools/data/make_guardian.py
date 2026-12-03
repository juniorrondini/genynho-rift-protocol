"""Gera data/bosses/guardian.tres (Issue #29; GDD §9). Rodar de novo para mudar números."""
from pathlib import Path

OUT = Path(__file__).resolve().parents[2] / "data" / "bosses" / "guardian.tres"

D = dict(weight=1.0, windup=0.9, active=0.4, recover=0.8, cooldown=4.0, damage=20.0, radius=200.0, length=600.0,
         width=80.0, angle_deg=50.0, count=1, min_range=0.0, max_range=0.0, kind="", chain_to="")

PATTERNS = {
    # fase 1 — Protocolo
    "p1_stomp": dict(id="stomp", weight=3.0, windup=1.0, active=0.25, recover=1.0, cooldown=4.0, damage=22.0,
                     radius=260.0, max_range=420.0),
    "p1_laser": dict(id="laser", weight=2.0, windup=1.1, active=1.6, recover=1.0, cooldown=6.0, damage=12.0,
                     length=760.0, width=70.0, angle_deg=70.0),
    "p1_summon": dict(id="summon", weight=1.2, windup=1.0, active=0.2, recover=0.8, cooldown=12.0, count=3),
    # fase 2 — Rachadura
    "p2_rain": dict(id="crystal_rain", weight=3.0, windup=1.2, active=0.2, recover=0.7, cooldown=5.0, damage=20.0,
                    radius=95.0, count=5),
    "p2_charge": dict(id="charge", weight=2.5, windup=0.9, active=0.55, recover=1.1, cooldown=4.5, damage=26.0,
                      length=640.0, width=150.0, min_range=180.0),
    "p2_laser2": dict(id="laser_double", kind="laser", weight=2.0, windup=1.1, active=1.8, recover=1.0, cooldown=7.0,
                      damage=9.0, length=780.0, width=70.0, angle_deg=110.0, count=2),
    "p2_stomp": dict(id="stomp", weight=1.5, windup=0.95, active=0.25, recover=0.9, cooldown=4.0, damage=24.0,
                     radius=270.0, max_range=420.0),
    # fase 3 — Colapso (núcleo exposto, combos)
    "p3_combo": dict(id="stomp_combo", kind="stomp", weight=2.5, windup=0.9, active=0.25, recover=0.35, cooldown=5.0,
                     damage=24.0, radius=280.0, max_range=460.0, chain_to="charge"),
    "p3_charge": dict(id="charge", weight=1.5, windup=0.8, active=0.5, recover=0.9, cooldown=3.5, damage=28.0,
                      length=680.0, width=150.0, min_range=160.0),
    "p3_rain": dict(id="crystal_rain", weight=2.0, windup=1.1, active=0.2, recover=0.6, cooldown=4.5, damage=22.0,
                    radius=95.0, count=7),
    "p3_laser2": dict(id="laser_double", kind="laser", weight=2.0, windup=1.0, active=1.8, recover=0.8, cooldown=6.0,
                      damage=10.0, length=800.0, width=74.0, angle_deg=120.0, count=2),
    "p3_summon": dict(id="summon", weight=0.8, windup=0.9, active=0.2, recover=0.6, cooldown=14.0, count=2),
}

PHASES = [
    dict(sid="ph1", name="Protocolo", threshold=1.0, patterns=["p1_stomp", "p1_laser", "p1_summon"], move=1.0,
         taken=1.0, recover=1.0, idle=0.9),
    dict(sid="ph2", name="Rachadura", threshold=0.65, patterns=["p2_rain", "p2_charge", "p2_laser2", "p2_stomp"],
         move=1.15, taken=1.0, recover=1.0, idle=0.7),
    dict(sid="ph3", name="Colapso", threshold=0.30, patterns=["p3_combo", "p3_charge", "p3_rain", "p3_laser2", "p3_summon"],
         move=1.25, taken=1.5, recover=0.75, idle=0.5),
]


def val(v):
    if isinstance(v, str):
        return f'&"{v}"'
    if isinstance(v, float):
        return repr(v)
    return str(v)


lines = []
for sid, p in PATTERNS.items():
    lines.append(f'[sub_resource type="Resource" id="{sid}"]')
    lines.append('script = ExtResource("2_p")')
    for k, v in {**D, **p}.items():
        if k in ("kind", "chain_to") and v == "":
            continue
        lines.append(f"{k} = {val(v)}")
    lines.append("")
for ph in PHASES:
    lines.append(f'[sub_resource type="Resource" id="{ph["sid"]}"]')
    lines.append('script = ExtResource("3_ph")')
    lines.append(f'name = "{ph["name"]}"')
    lines.append(f'threshold = {ph["threshold"]}')
    pats = ", ".join(f'SubResource("{x}")' for x in ph["patterns"])
    lines.append(f'patterns = Array[ExtResource("2_p")]([{pats}])')
    lines.append(f'move_speed_mult = {ph["move"]}')
    lines.append(f'damage_taken_mult = {ph["taken"]}')
    lines.append(f'recover_mult = {ph["recover"]}')
    lines.append(f'idle_between = {ph["idle"]}')
    lines.append("")

n = len(PATTERNS) + len(PHASES) + 4
head = f'''[gd_resource type="Resource" script_class="BossDef" load_steps={n} format=3]

[ext_resource type="Script" path="res://scripts/defs/boss_def.gd" id="1_b"]
[ext_resource type="Script" path="res://scripts/defs/boss_pattern.gd" id="2_p"]
[ext_resource type="Script" path="res://scripts/defs/boss_phase.gd" id="3_ph"]
[ext_resource type="SpriteFrames" path="res://assets/enemies/guardian/guardian_frames.tres" id="4_f"]

'''
phases = ", ".join(f'SubResource("{ph["sid"]}")' for ph in PHASES)
tail = f'''[resource]
script = ExtResource("1_b")
id = &"guardian"
name_key = "BOSS_GUARDIAN"
max_health = 4700.0
contact_damage = 10.0
move_speed = 78.0
radius = 74.0
hurt_radius = 86.0
hurt_height = 150.0
sprite_frames = ExtResource("4_f")
sprite_offset = Vector2(0, -172)
visual_scale = 1.0
phases = Array[ExtResource("3_ph")]([{phases}])
transition_time = 1.6
reward_fragments_min = 40
reward_fragments_max = 80
reward_unlock = &"stability_core"
'''
OUT.parent.mkdir(parents=True, exist_ok=True)
OUT.write_text(head + "\n".join(lines) + "\n" + tail, encoding="utf-8", newline="\n")
print("ok", OUT)

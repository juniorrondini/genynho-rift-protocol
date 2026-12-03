class_name ProjectileVisuals
extends RefCounted
## Visuais de projétil do ProjectilePool (tiras horizontais de `frames` quadros).
## Separado do pool para que WeaponDef possa validar sem dependência circular.

const ALL := {
	&"pulse": {"texture": preload("res://assets/effects/pulse_projectile.png"), "frames": 4,
		"size": Vector2(96, 48), "offset": Vector2(-17, 0), "scale": 1.4},
	&"spore": {"texture": preload("res://assets/effects/spore_projectile.png"), "frames": 4,
		"size": Vector2(64, 40), "offset": Vector2(-9, 0), "scale": 1.8},
}

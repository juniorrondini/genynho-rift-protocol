class_name Atmosphere
extends RefCounted
## Atmosfera da Floresta Corrompida: buffer de luz (LightField) e esporos flutuando em volta do
## jogador. Compartilhada pela cena de referência e pela run procedural (#14).


static func setup(parent: Node, player: Node2D, lights: bool, biome: StringName = &"forest") -> void:
	if lights:
		var lf := LightField.new()
		lf.name = "LightField"
		lf.apply_biome(BiomeDef.get_def(biome))   # luz ambiente e brilho do bioma (#43)
		parent.add_child(lf)
	var spores := CPUParticles2D.new()
	spores.texture = load("res://assets/effects/spore.png")
	spores.set_meta(&"base_amount", 70)
	spores.amount = maxi(1, roundi(70 * float(Settings.quality()["particles"])))
	spores.add_to_group(Settings.PARTICLES_GROUP)
	spores.lifetime = 7.0
	spores.preprocess = 7.0
	spores.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	spores.emission_rect_extents = Vector2(1100, 650)
	spores.direction = Vector2(0.2, -1)
	spores.spread = 40.0
	spores.gravity = Vector2.ZERO
	spores.initial_velocity_min = 6.0
	spores.initial_velocity_max = 18.0
	spores.scale_amount_min = 0.25
	spores.scale_amount_max = 0.6
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0))
	ramp.add_point(0.3, Color(1, 1, 1, 0.9))
	ramp.set_color(ramp.get_point_count() - 1, Color(1, 1, 1, 0))
	spores.color_ramp = ramp
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	spores.material = mat
	spores.z_index = 50
	player.add_child(spores)

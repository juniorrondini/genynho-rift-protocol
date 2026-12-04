extends TestCase
## Issue #43: iluminação por bioma (ambiente = CanvasModulate do LightField), brilho e partículas
## pela qualidade, dissolução na morte dos inimigos.

var _tree: SceneTree
var _root: Node2D
var _keep_quality: int


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	_root = Node2D.new()
	_tree.root.add_child(_root)
	_keep_quality = int(Settings.get_value("video/quality"))


func after_each() -> void:
	Settings.set_value("video/quality", _keep_quality, false)
	if is_instance_valid(_root):
		_root.free()
	_tree.paused = false


func _shader_param(lf: LightField, name: StringName) -> Variant:
	return (lf._rect.material as ShaderMaterial).get_shader_parameter(name)


func test_biome_def_drives_light_and_music() -> void:
	var b := BiomeDef.get_def(&"forest")
	t.check(b != null, "bioma forest em data/biomes")
	t.eq(b.validate().size(), 0, "bioma válido: %s" % [b.validate()])
	var lf := LightField.new()
	_root.add_child(lf)
	lf.apply_biome(b)
	t.eq(_shader_param(lf, &"ambient"), b.ambient, "ambiente do bioma no shader (papel do CanvasModulate)")
	t.near(float(_shader_param(lf, &"glow_threshold")), b.glow_threshold, 0.001, "limiar do brilho do bioma")
	Music.enter_biome(&"forest")
	t.eq(Music.current, b.music, "música do bioma vem do BiomeDef")
	t.eq(Music.ambience, b.ambience, "ambiente sonoro do BiomeDef")
	Music.stop(0.0)
	Music.stop_ambience(0.0)


func test_glow_and_light_follow_quality() -> void:
	var lf := LightField.new()
	_root.add_child(lf)
	await _tree.process_frame
	var by_q: Array = []
	for q in 3:
		Settings.set_value("video/quality", q, false)
		by_q.append([float(_shader_param(lf, &"glow")), int(_shader_param(lf, &"glow_rings")), lf.buffer_size().x])
	t.eq(by_q[0][1], 0, "baixa: sem brilho (sem amostras extras)")
	t.check(by_q[1][1] >= 1 and by_q[1][0] > 0.0, "média: brilho leve %s" % [by_q[1]])
	t.check(by_q[2][1] > by_q[1][1] and by_q[2][0] > by_q[1][0], "alta: brilho mais forte e mais largo %s" % [by_q[2]])
	t.check(by_q[0][2] < by_q[1][2] and by_q[1][2] < by_q[2][2], "buffer de luz cresce com a qualidade")
	var r_low := float(_shader_param(lf, &"glow_radius_px")) / lf.resolution_scale
	Settings.set_value("video/quality", 1, false)
	t.near(float(_shader_param(lf, &"glow_radius_px")) / lf.resolution_scale, r_low, 0.01, "halo do mesmo tamanho na tela")


func test_death_bursts_scale_with_quality_and_pool() -> void:
	var fb := CombatFeedback.new()
	_root.add_child(fb)
	Settings.set_value("video/quality", 0, false)
	t.eq(fb.burst(Vector2.ZERO), null, "baixa: sem faíscas")
	Settings.set_value("video/quality", 1, false)
	var mid := fb.burst(Vector2(10, 0))
	Settings.set_value("video/quality", 2, false)
	var high := fb.burst(Vector2(20, 0))
	t.check(mid != null and high != null, "média e alta emitem")
	t.check(high.amount > mid.amount, "alta: mais faíscas (%d > %d)" % [high.amount, mid.amount])
	t.check(high.emitting and high.global_position == Vector2(20, 0), "emissor no ponto da morte")
	t.check(high.visibility_layer & GlowLight.LIGHT_LAYER != 0, "faíscas contam como luz (brilham)")
	for k in 40:
		fb.burst(Vector2(k, 0))
	t.eq(fb.bursts.size(), CombatFeedback.BURST_POOL, "pool fixo de emissores")
	var e: Enemy = (load("res://scenes/enemies/enemy.tscn") as PackedScene).instantiate()
	_root.add_child(e)
	var before := fb._burst_next
	EventBus.enemy_killed.emit(e, 1)
	t.eq(fb._burst_next, (before + 1) % CombatFeedback.BURST_POOL, "inimigo derrotado solta faíscas")


func test_enemy_dissolves_on_death() -> void:
	var e: Enemy = (load("res://scenes/enemies/enemy.tscn") as PackedScene).instantiate()
	_root.add_child(e)
	e.set_physics_process(false)
	await _tree.process_frame
	var mat := e.sprite.material as ShaderMaterial
	var d0: Variant = mat.get_shader_parameter(&"dissolve")
	t.check(d0 == null or float(d0) == 0.0, "vivo: inteiro (sem dissolução)")
	e.health.take_damage(e.health.max_health * 10.0)
	var seen := 0.0
	for k in 240:
		if not is_instance_valid(e):
			break
		var v: Variant = mat.get_shader_parameter(&"dissolve")
		seen = maxf(seen, float(v) if v != null else 0.0)
		await _tree.process_frame
	t.check(seen > 0.5, "dissolve avançou na morte (%.2f)" % seen)
	t.check(not is_instance_valid(e), "inimigo sai da cena depois de dissolver")
	var noise := Enemy.dissolve_noise()
	t.check(noise != null and noise.get_width() == 128, "ruído compartilhado gerado na hora")
	t.check(Enemy.dissolve_noise() == noise, "ruído reaproveitado")

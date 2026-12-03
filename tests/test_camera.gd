extends TestCase
## CameraRig (Issue #10): nunca mostra fora dos limites, zoom limitado, look-ahead.

const BOUNDS := Rect2(Vector2(-2000, -1200), Vector2(4000, 2200))


func _frames(n: int) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	for i in n:
		await tree.process_frame


func _rig(at: Vector2) -> Array:
	var tree := Engine.get_main_loop() as SceneTree
	var root := Node2D.new()
	tree.root.add_child(root)
	var p: Player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	p.position = at
	root.add_child(p)
	var cam := CameraRig.new()
	root.add_child(cam)
	cam.setup(p, BOUNDS)
	cam.make_current()
	return [root, p, cam]


func _inside(cam: CameraRig, label: String) -> void:
	var v := cam.visible_world_rect()
	var ok := v.position.x >= BOUNDS.position.x - 1.0 and v.position.y >= BOUNDS.position.y - 1.0 \
		and v.end.x <= BOUNDS.end.x + 1.0 and v.end.y <= BOUNDS.end.y + 1.0
	t.check(ok, "%s: visível %s fora de %s" % [label, str(v), str(BOUNDS)])


func test_never_shows_outside_bounds_at_corners() -> void:
	var corners := [BOUNDS.position, Vector2(BOUNDS.end.x, BOUNDS.position.y), BOUNDS.end,
		Vector2(BOUNDS.position.x, BOUNDS.end.y)]
	for c: Vector2 in corners:
		var r := _rig(c)
		await _frames(3)
		_inside(r[2], "canto %s" % str(c))
		r[0].free()


func test_zoom_is_clamped_and_still_inside() -> void:
	var r := _rig(BOUNDS.position + Vector2(10, 10))
	var cam: CameraRig = r[2]
	for i in 20:
		cam.set_zoom_level(cam.zoom_level() - 0.1, true)
	t.check(cam.zoom_level() >= cam.min_allowed_zoom() - 0.0001, "zoom mínimo respeitado (%.3f)" % cam.zoom_level())
	await _frames(3)
	_inside(cam, "zoom mínimo no canto")
	for i in 20:
		cam.set_zoom_level(cam.zoom_level() + 0.1, true)
	t.check(is_equal_approx(cam.zoom_level(), cam.zoom_max), "zoom máximo respeitado (%.3f)" % cam.zoom_level())
	r[0].free()


func test_look_ahead_leads_movement() -> void:
	var r := _rig(Vector2.ZERO)
	var p: Player = r[1]
	var cam: CameraRig = r[2]
	p.set_physics_process(false)
	p.velocity = Vector2(260, 0)
	await _frames(60)
	t.check(cam.global_position.x > p.global_position.x + 30.0,
		"câmera antecipa o movimento (cam.x=%.1f, player.x=%.1f)" % [cam.global_position.x, p.global_position.x])
	r[0].free()

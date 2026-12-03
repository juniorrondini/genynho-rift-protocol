extends TestCase
## Movimento do Genynho: 8 direções, velocidade isométrica, dash com invulnerabilidade.

func _spawn() -> Player:
	var tree := Engine.get_main_loop() as SceneTree
	var p: Player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	tree.root.add_child(p)
	return p


func _step(_p: Player, frames: int) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	for i in frames:
		await tree.physics_frame


func _release_all() -> void:
	for a in ["move_left", "move_right", "move_up", "move_down", "dash"]:
		Input.action_release(a)


func test_moves_right_and_faces_east() -> void:
	var p := _spawn()
	Input.action_press("move_right")
	await _step(p, 30)
	_release_all()
	t.check(p.position.x > 100.0, "andou para a direita (x=%.1f)" % p.position.x)
	t.check(absf(p.position.y) < 1.0, "sem deriva vertical (y=%.2f)" % p.position.y)
	t.eq(p.facing, "e", "direção")
	p.free()


func test_diagonal_follows_tile_axis() -> void:
	var p := _spawn()
	Input.action_press("move_right")
	Input.action_press("move_down")
	await _step(p, 30)
	_release_all()
	# eixo do tile em 2:1: deslocamento vertical é metade do horizontal
	var ratio := p.position.y / maxf(p.position.x, 0.001)
	t.check(absf(ratio - 0.5) < 0.05, "razão dy/dx = %.3f (esperado 0.5)" % ratio)
	t.eq(p.facing, "se", "direção diagonal")
	p.free()


func test_dash_is_fast_and_invulnerable() -> void:
	var p := _spawn()
	p.facing = "e"
	p.request_dash()
	await _step(p, 1)
	t.check(p.invulnerable, "invulnerável durante o dash")
	await _step(p, 15)
	t.check(not p.invulnerable, "invulnerabilidade termina")
	t.check(p.position.x > 150.0, "dash percorreu distância (x=%.1f)" % p.position.x)
	p.free()

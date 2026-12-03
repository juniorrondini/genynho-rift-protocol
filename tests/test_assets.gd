extends TestCase
## Skills isometric-object-sprites / isometric-character-sprites: toda arte tem âncora e
## todas as animações existem nas 8 direções.

const DIRS := ["s", "se", "e", "ne", "n", "nw", "w", "sw"]
const ENEMY_ANIMS := ["idle", "move", "windup", "attack", "hurt", "death"]


func test_props_have_anchor_and_footprint() -> void:
	var lib := PropLibrary.new()
	t.check(lib.names().size() >= 12, "pelo menos 12 objetos (%d)" % lib.names().size())
	for n in lib.names():
		var node := lib.make(n, false)
		var spr := node.get_child(0) as Sprite2D
		var reg := (spr.texture as AtlasTexture).region
		var anchor := -spr.offset
		t.check(anchor.x > 0 and anchor.x < reg.size.x and anchor.y > 0 and anchor.y <= reg.size.y,
			"%s: âncora %s fora do sprite %s" % [n, str(anchor), str(reg.size)])
		t.check(lib.footprint_px(n) > 0.0, "%s sem footprint" % n)
		node.free()


func _check_frames(path: String, anims: Array) -> void:
	var sf: SpriteFrames = load(path)
	t.check(sf != null, "SpriteFrames ausente: " + path)
	if sf == null:
		return
	var size0 := Vector2.ZERO
	for a in anims:
		for d in DIRS:
			var key := "%s_%s" % [a, d]
			if not sf.has_animation(key):
				t.check(false, "%s: falta %s" % [path, key])
				continue
			# frame lógico idêntico em todas as direções (âncora fixa, sem "pulo")
			var sz := sf.get_frame_texture(key, 0).get_size()
			if size0 == Vector2.ZERO:
				size0 = sz
			t.eq(sz, size0, "%s %s tamanho lógico" % [path, key])


func test_genynho_has_all_animations_8_dirs() -> void:
	_check_frames("res://assets/characters/genynho/genynho_frames.tres",
		["idle", "walk", "run", "dash", "attack", "cast", "hurt", "death", "victory"])


func test_slime_has_all_animations_8_dirs() -> void:
	_check_frames("res://assets/enemies/slime/slime_frames.tres", ENEMY_ANIMS)


func test_beetle_has_all_animations_8_dirs() -> void:
	_check_frames("res://assets/enemies/beetle/beetle_frames.tres", ENEMY_ANIMS)


func test_drone_has_all_animations_8_dirs() -> void:
	_check_frames("res://assets/enemies/drone/drone_frames.tres", ENEMY_ANIMS)


func test_enemy_defs_are_valid_and_distinct() -> void:
	var seen := {}
	for id in ["slime", "beetle", "drone"]:
		var def: EnemyDef = load("res://data/enemies/%s.tres" % id)
		t.check(def != null, "def %s existe" % id)
		if def == null:
			continue
		t.eq(def.validate().size(), 0, "%s válido %s" % [id, str(def.validate())])
		seen[def.archetype] = id
	t.eq(seen.size(), 3, "um arquétipo por inimigo (perseguidor, tanque, atirador)")

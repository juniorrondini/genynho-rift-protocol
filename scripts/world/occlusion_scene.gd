extends Node2D
## Cena de validação de profundidade (Issues #9 e #12, Skill depth-sorting-occlusion):
## Genynho nos 4 lados de uma árvore e 3 objetos sobre o mesmo tile, num World com Y-sort.
## Esperado: ao norte (y menor) o Genynho fica ATRÁS do tronco/copa; ao sul, NA FRENTE.

const SIZE: int = 12

@onready var ground: TileMapLayer = $Ground
@onready var moss: TileMapLayer = $Moss
@onready var world: Node2D = $World


func _ready() -> void:
	var vtx := PackedByteArray()
	vtx.resize((SIZE + 1) * (SIZE + 1))
	vtx.fill(1)
	GroundBuilder.build(ground, SIZE, SIZE, [[moss, GroundBuilder.SRC_MOSS, vtx]], Vector2i(-SIZE / 2, -SIZE / 2))
	var lib := PropLibrary.new()
	var tree := lib.make("tree_ancient_a", false)
	world.add_child(tree)
	var frames: SpriteFrames = load("res://assets/characters/genynho/genynho_frames.tres")
	# norte, leste, sul, oeste do tronco (em px de tela; o eixo y é achatado 2:1)
	var spots := {"n": Vector2(0, -60), "e": Vector2(120, 0), "s": Vector2(0, 60), "w": Vector2(-120, 0)}
	var facing := {"n": "s", "e": "w", "s": "n", "w": "e"}
	for k: String in spots:
		world.add_child(_genynho(frames, spots[k], facing[k]))
	# 3 objetos sobre um único tile (posicionamento por âncora)
	var tile := ground.map_to_local(Vector2i(2, 1))
	var trio := [["rock_a", Vector2(-26, -6)], ["mushrooms_b", Vector2(22, -4)], ["bush_b", Vector2(0, 12)]]
	for item in trio:
		var n := lib.make(item[0], false)
		n.position = tile + item[1]
		world.add_child(n)
	var cam := Camera2D.new()
	cam.position = Vector2(60, -40)
	cam.zoom = Vector2(1.6, 1.6)
	add_child(cam)
	cam.make_current()


func _genynho(frames: SpriteFrames, pos: Vector2, dir: String) -> Node2D:
	var root := Node2D.new()
	root.position = pos
	var sh := Sprite2D.new()
	sh.texture = load("res://assets/effects/shadow_soft.png")
	root.add_child(sh)
	var spr := AnimatedSprite2D.new()
	spr.sprite_frames = frames
	spr.offset = Vector2(0, -72)
	spr.play("idle_" + dir)
	root.add_child(spr)
	return root

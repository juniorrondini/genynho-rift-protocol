class_name RunLoot
extends Node
## Saque da run (Issues #27/#30): todo elite derrotado deixa um Baú selado (garantido) onde caiu.
## Os baús ficam no nó World (Y-sort) e usam seeds derivadas da seed da run.

var world: Node2D
var run_seed: int = 0
var chests_dropped: int = 0


static func attach(parent: Node, world_node: Node2D, seed_value: int) -> RunLoot:
	var l := RunLoot.new()
	l.name = "RunLoot"
	l.world = world_node
	l.run_seed = seed_value
	parent.add_child(l)
	return l


func _ready() -> void:
	EventBus.enemy_killed.connect(_on_enemy_killed)


func _on_enemy_killed(enemy: Node2D, _xp: int) -> void:
	var e := enemy as Enemy
	if e == null or e.definition == null or not e.definition.elite:
		return
	drop_chest(Chest.Rarity.SEALED, e.global_position + Vector2(0, 8))


func drop_chest(r: Chest.Rarity, at: Vector2) -> Chest:
	chests_dropped += 1
	var c := Chest.make(r, hash([run_seed, "chest", chests_dropped]))
	c.position = at
	world.add_child.call_deferred(c)
	return c

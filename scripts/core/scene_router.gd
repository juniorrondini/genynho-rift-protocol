class_name SceneRouter
extends Node
## Troca de telas dentro da cena Main: carrega a nova cena no `container`, com fade.
## Mantém a Main (e os autoloads) vivos; a tela anterior é liberada após o fade-out.

signal screen_changed(path: String)

const SCREENS := {
	&"reference": "res://scenes/reference/reference_scene.tscn",
	&"occlusion": "res://scenes/reference/occlusion_scene.tscn",
	&"combat": "res://scenes/sandbox/combat_sandbox.tscn",
	&"bench": "res://scenes/bench/projectile_bench.tscn",
	&"projectiles": "res://scenes/sandbox/projectile_showcase.tscn",
	&"ai": "res://scenes/sandbox/ai_showcase.tscn",
	&"run": "res://scenes/world/run_world.tscn",
	&"hub": "res://scenes/world/hub_world.tscn",
	&"menu": "res://scenes/ui/main_menu.tscn",
	&"intro": "res://scenes/ui/intro.tscn",
}

@export var container: Node
@export var fade: ColorRect
@export var fade_time: float = 0.25

var current: Node = null
var current_path: String = ""
var _busy: bool = false


## O roteador da cena Main (null quando a tela roda sozinha, ex.: testes e `--scene`).
static func find(tree: SceneTree) -> SceneRouter:
	return tree.root.find_child("Router", true, false) as SceneRouter


## Vai para uma tela pelo nome (SCREENS) ou caminho `res://`. Retorna false se ocupado ou inválido.
func go_to(target: String, instant: bool = false) -> bool:
	if _busy:
		return false
	var path: String = SCREENS.get(StringName(target), target)
	if not ResourceLoader.exists(path):
		push_error("SceneRouter: cena inexistente %s" % path)
		return false
	_busy = true
	if not instant and fade != null and current != null:
		await _fade_to(1.0)
	if current != null:
		current.queue_free()
		current = null
	var packed := load(path) as PackedScene
	current = packed.instantiate()
	container.add_child(current)
	current_path = path
	screen_changed.emit(path)
	if not instant and fade != null:
		await _fade_to(0.0)
	elif fade != null:
		fade.modulate.a = 0.0
	_busy = false
	return true


func _fade_to(alpha: float) -> void:
	fade.visible = true
	var tw := create_tween()
	tw.tween_property(fade, "modulate:a", alpha, fade_time)
	await tw.finished
	fade.visible = alpha > 0.0

extends Node
## Benchmark de projéteis (Issue #17). Roda sobre a arena de combate real (terreno, props, luzes,
## inimigos vivos) e mantém `count` projéteis ativos, medindo o tempo de cada frame.
##
##   godot --path . -- --screen=bench [--bench-count=1000] [--bench-seconds=10] [--bench-enemies=60]
##
## Vsync desligado e FPS ilimitado: mede a capacidade real, não o teto de 60.
## Imprime uma linha `BENCH {json}` e sai.

const WARMUP_S: float = 3.0

var count: int = 1000
var seconds: float = 10.0
var enemies: int = 60
var gems: int = 0   ## fragmentos de XP mantidos no chão (Issue #21)
var no_lights: bool = false  ## diagnóstico: remove todas as PointLight2D

var _arena: Node
var _pool: ProjectilePool
var _player: Player
var _weapons: Array[WeaponDef] = []  # alcances diferentes: vidas escalonadas, sem expirar em bloco
var _angle: float = 0.0
var _t: float = 0.0
var _last_us: int = 0
var _frame_ms: PackedFloat32Array = []
var _physics_ms: PackedFloat32Array = []
var _process_ms: PackedFloat32Array = []
var _active_samples: PackedInt32Array = []


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--bench-count="):
			count = int(arg.get_slice("=", 1))
		elif arg.begins_with("--bench-seconds="):
			seconds = float(arg.get_slice("=", 1))
		elif arg.begins_with("--bench-enemies="):
			enemies = int(arg.get_slice("=", 1))
		elif arg.begins_with("--bench-gems="):
			gems = int(arg.get_slice("=", 1))
		elif arg == "--bench-no-lights":
			no_lights = true
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var scene: PackedScene = load("res://scenes/sandbox/combat_sandbox.tscn")
	_arena = scene.instantiate()
	_arena.set("live_count", enemies)
	_arena.set("use_director", false)   # contagem fixa: medição comparável
	add_child(_arena)
	for k in 8:
		var w := (load("res://data/weapons/pulse.tres") as WeaponDef).duplicate() as WeaponDef
		w.projectile_speed = 240.0
		w.range_px = 1200.0 + 240.0 * k  # vida 5-12 s
		w.pierce = 9999   # atravessa tudo: pior caso de detecção (acertos contínuos), sem esvaziar
		_weapons.append(w)
	await get_tree().process_frame
	_pool = get_tree().get_first_node_in_group(ProjectilePool.GROUP) as ProjectilePool
	_player = get_tree().get_first_node_in_group(&"player") as Player
	_player.invulnerable = true
	_player.set_physics_process(false)
	_last_us = Time.get_ticks_usec()


func _process(delta: float) -> void:
	if _pool == null:
		return
	var now := Time.get_ticks_usec()
	var dt_ms := (now - _last_us) / 1000.0
	_last_us = now
	_t += delta
	if no_lights and Engine.get_process_frames() % 15 == 0:
		for l in _arena.find_children("*", "PointLight2D", true, false):
			l.queue_free()
	# repõe até `count` ativos, em espiral a partir do jogador
	var origin := _player.global_position
	var budget := 200
	while _pool.active_count < count and budget > 0:
		_angle += 2.39996  # ângulo áureo: espalha uniformemente
		var dir := Vector2(cos(_angle), sin(_angle) * 0.5).normalized()
		_pool.fire(origin, dir, _weapons[budget % _weapons.size()], _player, HitboxComponent.Team.PLAYER)
		budget -= 1
	_refill_gems(origin)
	if _t < WARMUP_S:
		return
	_frame_ms.append(dt_ms)
	_physics_ms.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	_process_ms.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	_active_samples.append(_pool.active_count)
	if _t >= WARMUP_S + seconds:
		_report()


## Mantém `gems` fragmentos: 1 em 5 nasce dentro do raio de coleta (fluxo contínuo de atração).
func _refill_gems(origin: Vector2) -> void:
	if gems <= 0:
		return
	var field := get_tree().get_first_node_in_group(XpGemField.GROUP) as XpGemField
	if field == null:
		return
	var budget := 60
	while field.active_count < gems and budget > 0:
		_angle += 2.39996
		var near := budget % 5 == 0
		var r := randf_range(40.0, 85.0) if near else randf_range(160.0, 1100.0)
		field.spawn(origin + Vector2(cos(_angle) * r, sin(_angle) * r * 0.5), 1 + budget % 7, near)
		budget -= 1


func _report() -> void:
	set_process(false)
	var sorted := _frame_ms.duplicate()
	sorted.sort()
	var n := sorted.size()
	var total := 0.0
	for v in sorted:
		total += v
	var avg := total / n
	var p99 := sorted[int(n * 0.99)]
	var min_active := 1 << 30
	for a in _active_samples:
		min_active = mini(min_active, a)
	var result := {
		"count": count,
		"enemies": enemies,
		"gems": gems,
		"frames": n,
		"avg_fps": snappedf(1000.0 / avg, 0.1),
		"p1_low_fps": snappedf(1000.0 / p99, 0.1),
		"avg_frame_ms": snappedf(avg, 0.01),
		"p99_frame_ms": snappedf(p99, 0.01),
		"worst_frame_ms": snappedf(sorted[n - 1], 0.01),
		"avg_physics_ms": snappedf(_mean(_physics_ms), 0.01),
		"avg_process_ms": snappedf(_mean(_process_ms), 0.01),
		"min_active": min_active,
		"renderer": RenderingServer.get_current_rendering_method(),
		"gpu": RenderingServer.get_video_adapter_name(),
		"window": str(get_viewport().get_visible_rect().size),
		"lights": not no_lights,
	}
	print("BENCH " + JSON.stringify(result))
	get_tree().quit()


static func _mean(a: PackedFloat32Array) -> float:
	var s := 0.0
	for v in a:
		s += v
	return s / maxf(1.0, a.size())

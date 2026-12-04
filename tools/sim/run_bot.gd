extends Node
## Bot de run completa (Issue #45): joga uma run real (RunWorld) do começo ao fim e relata
## duração, resultado, curva de nível, abates e fragmentos. Um "jogador simples": só usa o que o
## jogador usa (direcional via Input.action_press, dash, disparo e Sobrecarga automáticos) e as
## mesmas telas (escolhe a carta de level up por uma heurística).
## - Sobrevivência: foge dos inimigos próximos (repulsão no chão), pega XP quando a área está calma
##   e passeia por pontos do mapa em caminho A* (NavGrid da run); desvia de parede.
## - Rift aberto: caminha até a arena; luta: o `boss_bot.gd` (#29) assume a direção.
## Carregado por `tools/sim/run_sim.gd` (uma run por processo, `--fixed-fps 60`).

const SAFE_RADIUS: float = 240.0    ## px no chão: inimigos dentro disso empurram
const GEM_RADIUS: float = 460.0
const TIME_LIMIT: float = 1500.0    ## segurança: 25 min de jogo
const WANDER_MIN: int = 7
const WANDER_MAX: int = 18

var run: RunWorld
var player: Player
var profile_name: String = "novato"
var rng := RandomNumberGenerator.new()
var t: float = 0.0
var damage_taken: float = 0.0
var level_times: Array[float] = []
var hp_at_boss: float = -1.0
var level_at_boss: int = 0
var boss_start: float = -1.0
var picks: Dictionary = {}          ## tipo de carta -> quantas
var _boss_bot: Node
var _path: Array[Vector2i] = []
var _repath: float = 0.0
var _done: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # escolhe cartas com a árvore pausada
	player.autofire = true
	player.health.damaged.connect(func(a: float, _s: Node) -> void: damage_taken += a)
	EventBus.level_up.connect(func(_l: int) -> void: level_times.append(snappedf(t, 0.1)))
	EventBus.run_ended.connect(_on_run_ended)


func _physics_process(delta: float) -> void:
	if _done:
		return
	_log_progress()
	if get_tree().paused:
		_screens()
		return
	t += delta
	if t > TIME_LIMIT and GameState.is_running():
		GameState.end_run(false)
		return
	var arena := run.arena
	if arena != null and arena.phase == BossArena.Phase.FIGHT:
		if _boss_bot == null:
			boss_start = t
			hp_at_boss = player.health.health / player.health.max_health
			level_at_boss = GameState.run.level if GameState.run != null else 0
			_boss_bot = (load("res://tools/sim/boss_bot.gd") as GDScript).new()
			_boss_bot.set(&"player", player)
			_boss_bot.set(&"arena", arena)
			add_child(_boss_bot)
		return
	if arena != null and arena.phase == BossArena.Phase.OPEN:
		_go_to(arena.center, 1.0)
		return
	_survive(delta)


var _next_log: float = 0.0


## Linha de progresso a cada minuto de jogo (stderr): acompanha runs longas no lote.
func _log_progress() -> void:
	if get_tree().paused or t < _next_log:
		return
	_next_log += 60.0
	printerr("SIM t=%.0fs nível=%d hp=%.0f inimigos=%d fase=%s" % [t, GameState.run.level if GameState.run != null else 0,
			player.health.health, get_tree().get_nodes_in_group(&"enemies").size(), run.arena.phase if run.arena != null else -1])


# ----------------------------------------------------------------- telas
func _screens() -> void:
	var lvl := run.get_node_or_null(^"LevelUpScreen") as LevelUpScreen
	if lvl != null and lvl.visible and not lvl.cards.is_empty():
		var i := pick(lvl.cards)
		var kind := String(UpgradeDrafter.Kind.keys()[int(lvl.cards[i]["kind"])])
		var before := lvl.pending
		lvl.set(&"_opened_ms", -LevelUpScreen.INPUT_GRACE_MS)   # o bot "já leu" as cartas (proteção é de tempo real)
		lvl.choose(i)
		if lvl.pending != before or not lvl.visible:
			picks[kind] = int(picks.get(kind, 0)) + 1


## Heurística de um jogador comum: evolução > arma nova (até 3) > nível de arma > passiva > atributo.
func pick(cards: Array) -> int:
	var best := 0
	var best_score := -INF
	for i in cards.size():
		var c: Dictionary = cards[i]
		var s := rng.randf() * 8.0
		match int(c["kind"]):
			UpgradeDrafter.Kind.EVOLUTION:
				s += 100.0
			UpgradeDrafter.Kind.NEW_WEAPON:
				s += 60.0 if player.inventory.slots.size() < 3 else 5.0
			UpgradeDrafter.Kind.WEAPON_LEVEL:
				s += 42.0
			UpgradeDrafter.Kind.PASSIVE:
				s += 30.0
			_:
				s += 24.0 + 4.0 * int(c.get("rarity", 0))
		if s > best_score:
			best_score = s
			best = i
	return best


# ----------------------------------------------------------------- movimento
static func _g(v: Vector2) -> Vector2:
	return Vector2(v.x, v.y * 2.0)


var _stuck_check: float = 1.0
var _stuck_from: Vector2 = Vector2.INF
var _unstick: float = 0.0


func _survive(delta: float) -> void:
	# preso em obstáculo (moveu < 12 px em 1 s): segue um caminho A* por 2 s
	_stuck_check -= delta
	if _stuck_check <= 0.0:
		_stuck_check = 1.0
		if _stuck_from != Vector2.INF and _stuck_from.distance_to(player.global_position) < 12.0:
			_unstick = 2.0
			_pick_wander()
		_stuck_from = player.global_position
	if _unstick > 0.0:
		_unstick -= delta
		_press(_avoid_walls(_follow_path()))
		return
	var pg := _g(player.global_position)
	var push := Vector2.ZERO
	var close := 0
	for n in get_tree().get_nodes_in_group(&"enemies"):
		var e := n as Node2D
		if e == null or e.get(&"dead") == true:
			continue
		var d := pg - _g(e.global_position)
		var l := d.length()
		if l < SAFE_RADIUS and l > 0.01:
			var k := 1.0 - l / SAFE_RADIUS
			push += d / l * k * k * 3.0
			if l < 120.0:
				close += 1
	# XP sempre puxa (como um jogador que coleta enquanto foge); mais forte com a área calma
	var want := push
	var gem := _nearest_gem(pg)
	if gem != Vector2.INF:
		want += (gem - pg).normalized() * (1.4 if push.length() < 0.6 else 0.8)
	else:
		want += _wander_dir(delta) * (1.0 if push.length() < 0.6 else 0.35)
	_press(_avoid_walls(want))
	var hp := player.health.health / player.health.max_health
	if close >= 4 or (hp < 0.5 and close >= 2):
		player.request_dash()


func _nearest_gem(pg: Vector2) -> Vector2:
	var field := run.world.get_node_or_null(^"XpGems") as XpGemField
	if field == null:
		return Vector2.INF
	var best := Vector2.INF
	var best_d := GEM_RADIUS
	for i in field.active_count:
		var gp := _g(field._pos[i])
		var d := gp.distance_to(pg)
		if d < best_d:
			best_d = d
			best = gp
	return best


func _wander_dir(delta: float) -> Vector2:
	_repath -= delta
	if _path.is_empty() or _repath <= 0.0:
		_pick_wander()
	return _follow_path()


func _pick_wander() -> void:
	_repath = 6.0
	var nav := run.nav
	var here := nav.cell_of(player.global_position)
	for attempt in 30:
		var r := rng.randi_range(WANDER_MIN, WANDER_MAX)
		var a := rng.randf() * TAU
		var c := here + Vector2i(roundi(cos(a) * r), roundi(sin(a) * r))
		if nav.in_bounds(c) and nav.is_walkable(c):
			var p := nav.find_path(here, c)
			if p.size() > 1:
				_path = p
				return
	_path = []


func _follow_path() -> Vector2:
	var nav := run.nav
	while not _path.is_empty() and nav.center_of(_path[0]).distance_to(player.global_position) < 40.0:
		_path.pop_front()
	if _path.is_empty():
		return Vector2.ZERO
	return (_g(nav.center_of(_path[0])) - _g(player.global_position)).normalized()


## Caminho A* até `target` (mundo); recalcula a cada 1,5 s. O centro da arena e a célula sob o
## jogador podem estar ocupados (objeto, borda): usa a célula livre mais próxima de cada um.
## Preso (< 12 px em 1 s): passeia 1,5 s por um caminho aleatório e tenta de novo.
func _go_to(target: Vector2, weight: float) -> void:
	var dt := get_physics_process_delta_time()
	_stuck_check -= dt
	if _stuck_check <= 0.0:
		_stuck_check = 1.0
		if _stuck_from != Vector2.INF and _stuck_from.distance_to(player.global_position) < 12.0:
			_unstick = 1.5
			_pick_wander()
		_stuck_from = player.global_position
	if _unstick > 0.0:
		_unstick -= dt
		_repath = 0.0
		_press(_avoid_walls(_follow_path()))
		return
	_repath -= dt
	if _path.is_empty() or _repath <= 0.0:
		_repath = 1.5
		var nav := run.nav
		_path = nav.find_path(_nearest_walkable(nav.cell_of(player.global_position)), _nearest_walkable(nav.cell_of(target)))
	var dir := _follow_path()
	if dir == Vector2.ZERO:
		dir = (_g(target) - _g(player.global_position)).normalized()
	_press(_avoid_walls(dir * weight))


## Célula andável mais próxima de `c` (anéis de raio até 8); `c` se nenhuma.
func _nearest_walkable(c: Vector2i) -> Vector2i:
	var nav := run.nav
	if nav.is_walkable(c):
		return c
	for r in range(1, 9):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) == r and nav.is_walkable(c + Vector2i(dx, dy)):
					return c + Vector2i(dx, dy)
	return c


## Gira a direção até achar chão andável 48 px à frente (paredes e objetos do mapa).
func _avoid_walls(want: Vector2) -> Vector2:
	if want.length() < 0.01:
		return Vector2.ZERO
	var dir := want.normalized()
	for ang in [0.0, 0.6, -0.6, 1.2, -1.2, 1.9, -1.9]:
		var d := dir.rotated(ang)
		if run.nav.is_walkable_at(player.global_position + Iso.input_to_screen(d) * 48.0):
			return d
	return dir


func _press(d: Vector2) -> void:
	_axis("move_right", "move_left", d.x)
	_axis("move_down", "move_up", d.y)


func _axis(pos: String, neg: String, v: float) -> void:
	if v > 0.05:
		Input.action_press(pos, minf(v, 1.0))
		Input.action_release(neg)
	elif v < -0.05:
		Input.action_press(neg, minf(-v, 1.0))
		Input.action_release(pos)
	else:
		Input.action_release(pos)
		Input.action_release(neg)


# ----------------------------------------------------------------- relatório
func _on_run_ended(victory: bool, time: float, kills: int) -> void:
	if _done:
		return
	_done = true
	for a in ["move_left", "move_right", "move_up", "move_down"]:
		Input.action_release(a)
	var r := GameState.run
	var weapons := {}
	for s in player.inventory.slots:
		weapons[String((s["base"] as WeaponDef).id)] = int(s["level"])
	var line := {
		"profile": profile_name, "seed": run.map_seed, "result": "vitoria" if victory else "derrota",
		"time": snappedf(time, 0.1), "kills": kills, "elites": r.elites if r != null else 0,
		"level": r.level if r != null else 0, "level_times": level_times,
		"fragments_earned": r.fragments_earned if r != null else 0, "fragments": r.fragments if r != null else 0,
		"damage_taken": snappedf(damage_taken, 1.0), "reached_boss": boss_start >= 0.0,
		"boss_time": snappedf(time - boss_start, 0.1) if boss_start >= 0.0 else 0.0,
		"hp_at_boss": snappedf(hp_at_boss, 0.01), "level_at_boss": level_at_boss,
		"weapons": weapons, "picks": picks,
		"talents_spent": TalentTree.spent(SaveService.profile),
		"total_xp": r.total_xp if r != null else 0,
		"xp_on_ground": (run.world.get_node(^"XpGems") as XpGemField).total_value(),
	}
	print("RUN_SIM " + JSON.stringify(line))
	get_tree().quit()

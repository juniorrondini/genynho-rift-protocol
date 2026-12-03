extends Node
## Playtest automatizado do Guardião (Issue #29): um bot joga a luta com uma build e relata o
## resultado (vitória/derrota/tempo esgotado, duração, vida, dano sofrido, fase alcançada).
## O bot só usa o que um jogador usa: direcional (Input.action_press), dash e disparo automático, e
## só "vê" o que está na tela: os avisos no chão (círculo, faixa, cone), o feixe e a muralha.
## Comportamento: circula o chefe a ~380 px, foge de avisos (para fora do círculo, de lado da faixa,
## para longe do feixe), dá dash quando o aviso está para estourar, fica dentro da área segura.
## Carregado por tools/sim/boss_sim.gd, ou acoplado a uma run real com `--boss --boss-bot` (evidência
## em vídeo): nesse modo `player` e `arena` já vêm da run e o bot não encerra o jogo.

const LIMIT: float = 300.0
const KEEP: float = 380.0

var build: Dictionary = {}
var build_name: String = ""
var run_seed: int = 1
var t: float = 0.0
var player: Player
var arena: BossArena
var damage_taken: float = 0.0
var max_phase: int = 0
## origem do dano -> total (padrão do chefe, contato, drone, muralha)
var by_source: Dictionary = {}
var _done: bool = false
var attached: bool = false


func _ready() -> void:
	if player != null and arena != null:   # modo acoplado (run real)
		attached = true
		player.autofire = true
		player.health.damaged.connect(_on_hit)
		return
	var world := Node2D.new()
	add_child(world)
	var pool := ProjectilePool.new()
	world.add_child(pool)
	var fb := CombatFeedback.new()
	add_child(fb)
	player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	player.position = Vector2(0, 260)
	world.add_child(player)
	player.autofire = true
	for w: String in build.get("weapons", {}):
		var def: WeaponDef = load("res://data/weapons/%s.tres" % w)
		for i in int(build["weapons"][w]):
			player.inventory.add(def)
	for u: String in build.get("upgrades", {}):
		for i in int(build["upgrades"][u]):
			player.stats.add(load("res://data/upgrades/%s.tres" % u), UpgradeDef.Rarity.COMMON)
	player.apply_stats()
	player.health.revive()
	player.health.damaged.connect(_on_hit)
	GameState.start_run(run_seed)
	arena = BossArena.new()
	add_child(arena)
	arena.setup(Vector2.ZERO, 620.0, world, player, null)
	arena.lock()
	arena.boss.rng.seed = run_seed


func _on_hit(amount: float, source: Node) -> void:
	damage_taken += amount
	var k := "outro"
	var boss := arena.boss
	if source == arena:
		k = "muralha"
	elif source is Enemy:
		k = "drone"
	elif source == boss and boss != null:
		k = String(boss.pattern.id) if boss.state == BossController.State.ACTIVE and boss.pattern != null else "contato"
	by_source[k] = snappedf(float(by_source.get(k, 0.0)) + amount, 1.0)


func _physics_process(delta: float) -> void:
	if _done:
		return
	t += delta
	var boss := arena.boss
	if attached and get_tree().paused:
		return
	if boss != null and is_instance_valid(boss):
		max_phase = maxi(max_phase, boss.phase)
	var over := ""
	if boss == null or not is_instance_valid(boss) or boss.dead:
		over = "vitoria"
	elif player.health.is_dead():
		over = "derrota"
	elif t >= LIMIT:
		over = "tempo"
	if over != "":
		_finish(over)
		return
	_steer(boss)


func _finish(result: String) -> void:
	_done = true
	for a in ["move_left", "move_right", "move_up", "move_down"]:
		Input.action_release(a)
	var boss := arena.boss
	var line := {
		"build": build_name, "seed": run_seed, "result": result, "time": snappedf(t, 0.1),
		"player_hp": snappedf(player.health.health, 1.0), "damage_taken": snappedf(damage_taken, 1.0),
		"boss_hp_pct": snappedf(100.0 * boss.fraction(), 0.1) if is_instance_valid(boss) else 0.0,
		"phase_reached": max_phase + 1, "by_source": by_source, "arena_r": snappedf(arena.radius, 1.0),
		"weapons": player.inventory.slots.size(), "might": snappedf(player.stats.get_stat("damage_mult"), 0.01),
	}
	print("BOSS_SIM " + JSON.stringify(line))
	if not attached:
		get_tree().quit()


static func _g(v: Vector2) -> Vector2:
	return Vector2(v.x, v.y * 2.0)


func _steer(boss: GuardianBoss) -> void:
	var pg := _g(player.global_position)
	var bg := _g(boss.global_position)
	var rel := pg - bg
	var dist := maxf(rel.length(), 1.0)
	var away := rel / dist
	# circular o chefe na distância de conforto
	var desired := away.orthogonal() * 0.9 + away * clampf((KEEP - dist) / 120.0, -1.0, 1.0)
	var danger := false
	var urgent := false
	for tel in boss._telegraphs:
		if not is_instance_valid(tel) or not tel.visible:
			continue
		var prog := tel.progress()
		if tel.texture == Telegraph.TEX_CIRCLE:
			var c := _g(tel.global_position)
			var r := tel.scale.x * Telegraph.TEX_CIRCLE.get_width() * 0.5 + 45.0
			var to := pg - c
			if to.length() < r:
				desired = to.normalized() * 2.0 if to.length() > 1.0 else away * 2.0
				danger = true
				urgent = urgent or prog > 0.7
		elif tel.texture == Telegraph.TEX_LINE:
			var dir := boss._charge_dir
			var along := rel.dot(dir)
			var side := rel.cross(dir)
			if along > -60.0 and absf(side) < boss.pattern.width * 0.5 + 60.0:
				desired = dir.orthogonal() * (1.0 if side < 0.0 else -1.0) * 2.0
				danger = true
				urgent = urgent or prog > 0.6
		elif tel.texture == Telegraph.TEX_CONE:
			# o feixe vai varrer o arco: afastar para fora do alcance ou ficar atrás do chefe
			if dist < boss.pattern.length + 40.0:
				var axis := Vector2.from_angle(boss._beam_base)
				var behind := -axis
				desired = (behind * 1.5 + away.orthogonal() * 0.5).normalized() * 2.0
				danger = true
	# feixe ativo: fugir do feixe mais próximo pelo lado de fora da varredura
	for b in boss._beams:
		if not is_instance_valid(b) or b.points.size() < 2:
			continue
		var tip := _g(b.points[1]) - bg
		var ang := absf(away.angle_to(tip.normalized()))
		if ang < 0.45 and dist < boss.pattern.length:
			desired = -tip.normalized() * 1.5 + away.orthogonal() * 1.0
			danger = true
			urgent = ang < 0.2
	# área segura da fase final
	var to_center := _g(arena.center) - pg
	var from_center := to_center.length()
	if from_center > arena.safe_radius * 0.82:
		desired += to_center.normalized() * 2.5
	_press(desired.normalized() if desired.length() > 0.01 else Vector2.ZERO)
	if danger and urgent:
		player.request_dash()


func _press(d: Vector2) -> void:
	_axis("move_right", "move_left", d.x)
	_axis("move_down", "move_up", d.y)


func _axis(pos: String, neg: String, v: float) -> void:
	if v > 0.05:
		Input.action_press(pos, v)
		Input.action_release(neg)
	elif v < -0.05:
		Input.action_press(neg, -v)
		Input.action_release(pos)
	else:
		Input.action_release(pos)
		Input.action_release(neg)

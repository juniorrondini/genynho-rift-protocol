class_name Chest
extends Node2D
## Baú da run (Issues #27/#30): abre quando o Genynho encosta e entrega a recompensa da raridade.
##   COMUM   explosão de XP (fragmentos de dados) + 10% de vida
##   RARO    carta extra (sorte +1) + um pouco de XP
##   ÉPICO   carta extra (sorte +3) + 6 Fragmentos de Núcleo + vida
##   SELADO  cai de elites (garantido): conteúdo raro, com 35% de chance de épico
## Sprite pré-renderizado (atlas event_props, fechado/aberto); origem nos pés (Y-sort).

enum Rarity { COMMON, RARE, EPIC, SEALED }

const LOOK: PackedStringArray = ["common", "rare", "epic", "sealed"]
const NAMES: PackedStringArray = ["Baú comum", "Baú raro", "Baú épico", "Baú selado"]
const COLORS: Array[Color] = [Color("#46E6FF"), Color("#5BA8FF"), Color("#C77DFF"), Color("#E15BFF")]
## Raio (px de chão) em que o Genynho abre o baú.
const OPEN_RADIUS: float = 70.0
const SEALED_EPIC_CHANCE: float = 0.35
## Escala do sprite no mundo (o baú precisa ler bem ao lado dos elites).
const SCALE: float = 1.25
## Recompensas por conteúdo (raridade efetiva, sem SELADO).
const REWARDS := {
	Rarity.COMMON: {"xp_frac": 0.45, "heal": 0.10, "card_luck": -1.0, "fragments": 0},
	Rarity.RARE: {"xp_frac": 0.2, "heal": 0.0, "card_luck": 1.0, "fragments": 0},
	Rarity.EPIC: {"xp_frac": 0.2, "heal": 0.15, "card_luck": 3.0, "fragments": 6},
}

static var _lib: PropLibrary

var rarity: Rarity = Rarity.COMMON
var opened: bool = false
## Conteúdo sorteado ao abrir (raridade efetiva) e o que foi entregue (testes/telemetria).
var content: Rarity = Rarity.COMMON
var granted: Dictionary = {}
var rng := RandomNumberGenerator.new()

var _closed: Node2D
var _open: Node2D
var _light: GlowLight


static func lib() -> PropLibrary:
	if _lib == null:
		_lib = PropLibrary.new("res://assets/art/props/events/event_props.json", "res://assets/art/props/events/event_props.png")
	return _lib


static func make(r: Rarity, seed_value: int) -> Chest:
	var c := Chest.new()
	c.rarity = r
	c.rng.seed = seed_value
	c.name = "Chest%s" % LOOK[r].capitalize()
	return c


func _ready() -> void:
	add_to_group(&"chests")
	scale = Vector2.ONE * SCALE
	_closed = lib().make("chest_%s_closed" % LOOK[rarity], false, false)
	_open = lib().make("chest_%s_open" % LOOK[rarity], false, false)
	_open.visible = false
	add_child(_closed)
	add_child(_open)
	_light = GlowLight.make(COLORS[rarity], 0.55, 0.9)
	_light.position = Vector2(0, -30)
	add_child(_light)
	if rarity >= Rarity.EPIC:   # épico e selado brilham mais e pulsam
		var tw := _light.create_tween().set_loops()
		tw.tween_property(_light, ^"energy", 1.0, 0.7)
		tw.tween_property(_light, ^"energy", 0.5, 0.7)
	_closed.scale = Vector2(0.2, 0.2)
	create_tween().tween_property(_closed, ^"scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _physics_process(_delta: float) -> void:
	if opened:
		return
	var p := get_tree().get_first_node_in_group(&"player") as Node2D
	if p == null:
		return
	var d := p.global_position - global_position
	if Vector2(d.x, d.y * 2.0).length() <= OPEN_RADIUS:
		open(p as Player)


## Raridade efetiva do conteúdo (o selado sorteia entre raro e épico).
func roll_content() -> Rarity:
	if rarity == Rarity.SEALED:
		return Rarity.EPIC if rng.randf() < SEALED_EPIC_CHANCE else Rarity.RARE
	return rarity


## Abre e entrega a recompensa. Retorna o que foi entregue.
func open(player: Player = null) -> Dictionary:
	if opened:
		return granted
	opened = true
	content = roll_content()
	var r: Dictionary = REWARDS[content]
	granted = {"content": content, "xp": 0, "heal": 0.0, "card": false, "fragments": 0}
	# XP em fragmentos de dados espalhados (o jogador coleta com o ímã)
	if GameState.is_running() and float(r["xp_frac"]) > 0.0:
		var xp := maxi(1, roundi(GameState.xp_to_next() * float(r["xp_frac"])))
		granted["xp"] = xp
		var gems := get_tree().get_first_node_in_group(XpGemField.GROUP) as XpGemField
		if gems != null:
			var pieces := 6
			for k in pieces:
				var a := TAU * k / pieces + rng.randf() * 0.4
				gems.spawn(global_position + Vector2(cos(a), sin(a) * 0.5) * rng.randf_range(40.0, 90.0),
						maxi(1, xp / pieces))
		else:
			GameState.add_xp(xp)
	if player != null and float(r["heal"]) > 0.0:
		granted["heal"] = player.health.heal(player.health.max_health * float(r["heal"]))
	if int(r["fragments"]) > 0 and GameState.run != null:
		GameState.run.chest_fragments += int(r["fragments"])
		granted["fragments"] = int(r["fragments"])
	if float(r["card_luck"]) >= 0.0:
		var screen := get_tree().get_first_node_in_group(LevelUpScreen.GROUP) as LevelUpScreen
		if screen != null:
			screen.grant_bonus("%s!" % NAMES[content].to_upper(), float(r["card_luck"]))
			granted["card"] = true
	if GameState.run != null:
		GameState.run.chests += 1
	_play_open()
	return granted


func _play_open() -> void:
	_closed.visible = false
	_open.visible = true
	_open.scale = Vector2(1.15, 0.85)
	create_tween().tween_property(_open, ^"scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_light.create_tween().tween_property(_light, ^"energy", 1.6, 0.15)
	var col := COLORS[content]
	var burst := CPUParticles2D.new()
	burst.texture = load("res://assets/effects/spark_cyan.png")
	burst.color = col * Color(1.5, 1.5, 1.5)
	burst.one_shot = true
	burst.explosiveness = 0.9
	burst.amount = 26
	burst.lifetime = 0.8
	burst.direction = Vector2(0, -1)
	burst.spread = 55.0
	burst.initial_velocity_min = 140.0
	burst.initial_velocity_max = 260.0
	burst.gravity = Vector2(0, 320)
	burst.scale_amount_min = 0.4
	burst.scale_amount_max = 0.8
	burst.position = Vector2(0, -34)
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	burst.material = mat
	burst.z_index = 2
	add_child(burst)
	burst.emitting = true
	Sfx.play(&"chest_open", global_position, -2.0)
	EventBus.chest_opened.emit(self)
	var fade := create_tween()
	fade.tween_interval(6.0)
	fade.tween_property(_light, ^"energy", 0.0, 1.0)

class_name RunEndScreen
extends CanvasLayer
## Telas de vitória e derrota (Issues #31/#39): no fim da run (`EventBus.run_ended`) pausa e mostra
## o resumo vindo de `GameState.run.summary()` — tempo, abates, elites, nível, XP, armas, melhorias
## e fragmentos (ganhos, regra de vitória/derrota, total no perfil) — com contagem animada.
## "Voltar ao HUB" (#36/#39) leva ao Núcleo Genesys; "Nova run" e "Repetir seed" descartam a run
## encerrada e recarregam a tela atual.

const UI := "res://assets/ui/"
const PANEL_SIZE := Vector2(760, 580)
## Espera antes de mostrar a derrota (animação de morte do Genynho), em segundos reais.
const DEFEAT_DELAY: float = 1.4

## Valores exibidos (iguais ao RunState; conferido em teste).
var shown: Dictionary = {}

var _root: Control
var _panel: Control
var _font: Font
var _font_body: Font
var _hub_button: Button
var _new_button: Button
var _same_button: Button


## Cria a tela na cena da run. Evidência: `--end-run=victory|defeat[@S]` encerra a run após S s (3);
## `--auto-hub=S` aperta "Voltar ao HUB" S s depois de a tela aparecer.
static func attach(parent: Node) -> RunEndScreen:
	var s := RunEndScreen.new()
	s.name = "RunEndScreen"
	parent.add_child(s)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--end-run="):   # victory|defeat[@segundos]
			var spec := a.get_slice("=", 1)
			var victory := spec.get_slice("@", 0) == "victory"
			var after := float(spec.get_slice("@", 1)) if spec.contains("@") else 3.0
			parent.get_tree().create_timer(after, false).timeout.connect(func() -> void:
				if victory:
					GameState.end_run(true)
				else:
					var p := parent.get_tree().get_first_node_in_group(&"player") as Player
					if p != null:
						p.invulnerable = false
						p.health.invulnerable = false
						p.health.take_damage(p.health.max_health * 10.0))
	return s


func _ready() -> void:
	layer = 24
	process_mode = Node.PROCESS_MODE_ALWAYS
	_font = UiFonts.manrope(800)
	_font_body = UiFonts.manrope(600)
	visible = false
	EventBus.run_ended.connect(_on_run_ended)


func _on_run_ended(victory: bool, _time: float, _kills: int) -> void:
	if GameState.run == null:
		return
	var summary := GameState.run.summary()
	if victory:
		show_summary(summary)
	else:
		get_tree().create_timer(DEFEAT_DELAY, true).timeout.connect(show_summary.bind(summary))


func show_summary(s: Dictionary) -> void:
	if not is_inside_tree():
		return
	shown = s.duplicate(true)
	shown["profile_fragments"] = int(SaveService.profile.get("fragments", 0))
	get_tree().paused = true
	visible = true
	_build(shown)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--auto-hub="):
			get_tree().create_timer(float(a.get_slice("=", 1)), true).timeout.connect(return_to_hub)


func _build(s: Dictionary) -> void:
	if _root != null:
		_root.queue_free()
	var victory: bool = s["victory"]
	var accent := Color("#FFD27A") if victory else Color("#FF5C6E")
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.07, 0.0)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	_root.create_tween().tween_property(dim, ^"color:a", 0.74, 0.4)

	var holder := Control.new()   # ponto no centro da tela; o painel anima dentro dele
	holder.set_anchors_preset(Control.PRESET_CENTER)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(holder)
	_panel = Control.new()
	_panel.size = PANEL_SIZE
	_panel.position = -PANEL_SIZE * 0.5 + Vector2(0, 40)
	_panel.modulate.a = 0.0
	holder.add_child(_panel)
	var frame := Hud._nine(load(UI + "card.png"), 26)
	frame.size = PANEL_SIZE
	frame.self_modulate = accent
	_panel.add_child(frame)
	var tw := _panel.create_tween().set_parallel()
	tw.tween_property(_panel, ^"modulate:a", 1.0, 0.35)
	tw.tween_property(_panel, ^"position:y", -PANEL_SIZE.y * 0.5, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	_text("VITÓRIA" if victory else "DERROTA", _font, 52, accent, Vector2(0, 30), true)
	_text("O Guardião caiu e o Núcleo resistiu ao Rift." if victory else "O Genynho caiu, mas o conhecimento fica.",
			_font_body, 19, Color("#AEB9CC"), Vector2(0, 98), true)
	_text("Seed  %d" % int(s["run_seed"]), _font_body, 15, Color("#46E6FF"), Vector2(0, 128), true)

	# estatísticas (contagem animada)
	var rows := [
		["Tempo", float(s["time"]), "time"], ["Abates", float(s["kills"]), "int"],
		["Elites", float(s["elites"]), "int"], ["Nível", float(s["level"]), "int"],
		["XP total", float(s["total_xp"]), "int"],
	]
	for i in rows.size():
		var x := 70.0 + (i % 3) * 215.0
		var y := 172.0 + (i / 3) * 70.0
		_text(rows[i][0], _font_body, 16, Color("#8E9BB3"), Vector2(x, y))
		var v := _text("0", _font, 30, Color("#F4F6FA"), Vector2(x, y + 20))
		_count(v, rows[i][1], rows[i][2], 0.15 + i * 0.08)

	# armas e melhorias
	_text("Armas", _font_body, 16, Color("#8E9BB3"), Vector2(70, 318))
	var wx := 70.0
	for w: Dictionary in s["weapons"]:
		_icon(w.get("icon"), Vector2(wx, 342), 52, "Nv %d" % int(w["level"]))
		wx += 66.0
	_text("Melhorias", _font_body, 16, Color("#8E9BB3"), Vector2(380, 318))
	var ux := 380.0
	if (s["upgrades"] as Dictionary).is_empty():
		_text("nenhuma", _font_body, 16, Color("#5E6B82"), Vector2(380, 352))
	for id: StringName in s["upgrades"]:
		var path := "res://data/upgrades/%s.tres" % id
		var icon: Texture2D = (load(path) as UpgradeDef).icon if ResourceLoader.exists(path) else null
		_icon(icon, Vector2(ux, 342), 44, "×%d" % int(s["upgrades"][id]))
		ux += 54.0

	# fragmentos
	var rule := "Vitória: 100%" if victory else "Derrota: %d%%" % roundi(GameState.DEFEAT_KEEP * 100.0)
	_text("Fragmentos de Núcleo", _font, 20, Color("#FFB066"), Vector2(70, 420))
	_text("%d ganhos  ·  %s" % [int(s["fragments_earned"]), rule], _font_body, 16, Color("#AEB9CC"), Vector2(70, 448))
	var frag := _text("+0", _font, 40, Color("#FFB066"), Vector2(470, 412))
	_count(frag, float(s["fragments"]), "plus", 0.6)
	_text("Total: %d" % int(s["profile_fragments"]), _font_body, 16, Color("#AEB9CC"), Vector2(470, 462))
	if s.get("boss_defeated", false):   # recompensa exclusiva do chefe (#29)
		var unlock := "  ·  Núcleo de Estabilidade +1" if (s.get("unlocks", []) as Array).has(&"stability_core") else ""
		var fresh := String(s.get("biome_unlocked", ""))
		if fresh != "":   # bioma novo liberado no portal (#49)
			var b := BiomeDef.get_def(StringName(fresh))
			unlock += "  ·  %s liberadas no portal" % b.display_name if b != null else ""
		_text("Guardião derrotado: +%d fragmentos%s" % [int(s["boss_bonus"]), unlock], _font, 15, Color("#FFD27A"),
				Vector2(70, 474))

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override(&"separation", 18)
	buttons.position = Vector2(56, PANEL_SIZE.y - 86)
	_panel.add_child(buttons)
	_hub_button = PauseMenu.make_button(_font, "Voltar ao HUB")
	_hub_button.custom_minimum_size = Vector2(236, 52)
	_hub_button.pressed.connect(return_to_hub)
	buttons.add_child(_hub_button)
	_new_button = PauseMenu.make_button(_font, "Nova run")
	_new_button.custom_minimum_size = Vector2(196, 52)
	_new_button.pressed.connect(restart.bind(false))
	buttons.add_child(_new_button)
	_same_button = PauseMenu.make_button(_font, "Repetir seed")
	_same_button.custom_minimum_size = Vector2(196, 52)
	_same_button.pressed.connect(restart.bind(true))
	buttons.add_child(_same_button)
	_hub_button.grab_focus.call_deferred()


## Volta ao Núcleo Genesys (o perfil já foi creditado e salvo em `GameState.end_run`).
func return_to_hub() -> void:
	prepare_restart(false)
	RunWorld.next_seed = 0
	var router := SceneRouter.find(get_tree())
	if router != null:
		router.go_to("hub")
	else:
		get_tree().change_scene_to_file(SceneRouter.SCREENS[&"hub"])


## Descarta a run encerrada e recarrega a tela atual (mesma seed ou nova).
func restart(same_seed: bool) -> void:
	prepare_restart(same_seed)
	var router := get_tree().root.find_child("Router", true, false) as SceneRouter
	if router != null and router.current_path != "":
		router.go_to(router.current_path)
	else:
		get_tree().reload_current_scene()


## Parte sem troca de cena: escolhe a seed da próxima run, descarta a encerrada e despausa.
func prepare_restart(same_seed: bool) -> void:
	RunWorld.next_seed = int(shown.get("run_seed", 0)) if same_seed else -1
	GameState.clear_run()
	visible = false
	get_tree().paused = false


func _exit_tree() -> void:
	if visible:
		get_tree().paused = false


func _text(t: String, font: Font, size: int, color: Color, pos: Vector2, centered: bool = false) -> Label:
	var l := Hud._label(font, t, size, color)
	l.position = pos
	if centered:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.custom_minimum_size = Vector2(PANEL_SIZE.x, 0)
	_panel.add_child(l)
	return l


func _icon(tex: Texture2D, pos: Vector2, size: float, caption: String) -> void:
	var slot := Hud._nine(load(UI + "slot.png"), 14)
	slot.position = pos
	slot.size = Vector2(size, size)
	_panel.add_child(slot)
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.position = pos + Vector2(6, 6)
	r.size = Vector2(size - 12, size - 12)
	_panel.add_child(r)
	_text(caption, _font, 13, Color("#FFB066"), pos + Vector2(4, size - 4))


func _count(label: Label, target: float, kind: String, delay: float) -> void:
	var fmt := func(v: float) -> void:
		match kind:
			"time":
				label.text = "%02d:%02d" % [int(v) / 60, int(v) % 60]
			"plus":
				label.text = "+%d" % roundi(v)
			_:
				label.text = str(roundi(v))
	fmt.call(0.0)
	var tw := label.create_tween()
	tw.tween_interval(delay)
	tw.tween_method(fmt, 0.0, target, 0.7).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)

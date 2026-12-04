class_name HubInfoPanel
extends CanvasLayer
## Painéis de consulta do HUB (#36): Registro (estatísticas do perfil e últimas runs) e
## Arsenal (armas desbloqueadas, com atributos). Pausa o HUB enquanto aberto; Esc/B ou
## "Fechar" saem. Todos os valores vêm do perfil salvo (SaveService) e dos WeaponDef.

const UI := "res://assets/ui/"
const SIZE := Vector2(820, 560)

## Linhas exibidas (para testes): rótulo -> texto.
var shown: Dictionary = {}

var _root: Control
var _panel: Control
var _font: Font
var _font_body: Font
var _close: Button


func _ready() -> void:
	layer = 26
	process_mode = Node.PROCESS_MODE_ALWAYS
	_font = UiFonts.manrope(800)
	_font_body = UiFonts.manrope(600)
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"pause")):
		get_viewport().set_input_as_handled()
		close()


func close() -> void:
	visible = false
	get_tree().paused = false


func _begin(title: String, subtitle: String, accent: Color) -> void:
	if _root != null:
		_root.queue_free()
	shown.clear()
	get_tree().paused = true
	visible = true
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.07, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	var holder := Control.new()
	holder.set_anchors_preset(Control.PRESET_CENTER)
	_root.add_child(holder)
	_panel = Control.new()
	_panel.size = SIZE
	_panel.position = -SIZE * 0.5 + Vector2(0, 24)
	_panel.modulate.a = 0.0
	holder.add_child(_panel)
	var frame := Hud._nine(load(UI + "card.png"), 26)
	frame.size = SIZE
	frame.self_modulate = accent
	_panel.add_child(frame)
	var tw := _panel.create_tween().set_parallel()
	tw.tween_property(_panel, ^"modulate:a", 1.0, 0.2)
	tw.tween_property(_panel, ^"position:y", -SIZE.y * 0.5, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_text(title, _font, 36, accent, Vector2(48, 30))
	_text(subtitle, _font_body, 16, Color("#AEB9CC"), Vector2(48, 78))
	_close = PauseMenu.make_button(_font, "Fechar")
	_close.custom_minimum_size = Vector2(200, 50)
	_close.position = Vector2(SIZE.x - 248, SIZE.y - 80)
	_close.pressed.connect(close)
	_panel.add_child(_close)
	_close.grab_focus.call_deferred()


# ----------------------------------------------------------------- Registro
func open_records() -> void:
	var p := SaveService.profile
	var st: Dictionary = p.get("stats", SaveService.new_stats())
	_begin("REGISTRO", "Memória do Núcleo: tudo o que o Genynho viveu nos Rifts.", Color("#FFB066"))
	var runs := int(st.get("runs", 0))
	var wins := int(st.get("wins", 0))
	var cells := [
		["Runs", str(runs)], ["Vitórias", "%d  (%d%%)" % [wins, roundi(100.0 * wins / maxf(1.0, runs))]],
		["Chefes", str(int(st.get("bosses", 0)))], ["Abates", str(int(st.get("kills", 0)))],
		["Elites", str(int(st.get("elites", 0)))], ["Melhor tempo", _clock(float(st.get("best_time", 0.0)))],
		["Tempo de jogo", _clock(float(st.get("play_time", 0.0)))],
		["Fragmentos", str(Wallet.balance(p))],
	]
	for i in cells.size():
		var x := 48.0 + (i % 4) * 186.0
		var y := 116.0 + (i / 4) * 70.0
		_text(cells[i][0], _font_body, 14, Color("#8E9BB3"), Vector2(x, y))
		_text(cells[i][1], _font, 24, Color("#F4F6FA"), Vector2(x, y + 18))
		shown[cells[i][0]] = cells[i][1]
	_text("Últimas runs", _font, 18, Color("#46E6FF"), Vector2(48, 266))
	var history: Array = p.get("history", [])
	if history.is_empty():
		_text("Nenhuma run registrada ainda. O Portal do Rift espera.", _font_body, 16, Color("#5E6B82"), Vector2(48, 300))
	var row := 0
	for i in range(history.size() - 1, maxi(-1, history.size() - 7), -1):
		var h: Dictionary = history[i]
		var y := 298.0 + row * 28.0
		var won := bool(h.get("victory", false))
		_text("VITÓRIA" if won else "DERROTA", _font, 15, Color("#FFD27A") if won else Color("#FF5C6E"), Vector2(48, y))
		_text("%s   ·   %d abates   ·   nível %d   ·   +%d fragmentos   ·   seed %d" % [
				_clock(float(h.get("time", 0.0))), int(h.get("kills", 0)), int(h.get("level", 1)),
				int(h.get("fragments", 0)), int(h.get("seed", 0))], _font_body, 15, Color("#D5DCE8"), Vector2(150, y))
		row += 1
	shown["history_rows"] = row


# ----------------------------------------------------------------- Arsenal
func open_arsenal() -> void:
	var p := SaveService.profile
	var unlocked: Array = (p.get("weapons", {}) as Dictionary).get("unlocked", [])
	_begin("ARSENAL", "Armas que o Núcleo consegue materializar numa run.", Color("#46E6FF"))
	var x := 48.0
	var count := 0
	for id in unlocked:
		var path := "res://data/weapons/%s.tres" % id
		if not ResourceLoader.exists(path):
			continue
		var w := load(path) as WeaponDef
		var slot := Hud._nine(load(UI + "slot.png"), 14)
		slot.position = Vector2(x, 120)
		slot.size = Vector2(230, 300)
		_panel.add_child(slot)
		var icon := TextureRect.new()
		icon.texture = w.icon
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.position = Vector2(x + 75, 138)
		icon.size = Vector2(80, 80)
		_panel.add_child(icon)
		var name := tr(w.name_key) if w.name_key != "" else String(w.id)
		var title := _text(name, _font, 20, Color("#F4F6FA"), Vector2(x, 226))
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.custom_minimum_size = Vector2(230, 0)
		var desc := _text(w.description, _font_body, 14, Color("#AEB9CC"), Vector2(x + 16, 258))
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.custom_minimum_size = Vector2(198, 0)
		desc.size = Vector2(198, 80)
		_text("Dano %d   ·   %.2f s" % [roundi(w.damage), w.cooldown], _font, 15, Color("#FFB066"), Vector2(x + 16, 382))
		shown[String(w.id)] = name
		x += 246.0
		count += 1
	shown["weapons"] = count


# ----------------------------------------------------------------- Portal: escolha do bioma (#49)
## Emitido com o id do bioma escolhido (o HUB fecha o painel e entra no Rift).
signal biome_chosen(id: StringName)

## Botões dos biomas (para testes e evidência).
var biome_buttons: Dictionary = {}


func open_portal(biomes: Array[BiomeDef]) -> void:
	_begin("PORTAL DO RIFT", "Escolha o destino. Vencer um bioma abre o próximo.", Color("#46E6FF"))
	biome_buttons.clear()
	var cleared: Array = (SaveService.profile.get("biomes", {}) as Dictionary).get("cleared", [])
	var w := (SIZE.x - 96.0 - 24.0 * (biomes.size() - 1)) / maxf(1.0, biomes.size())
	var x := 48.0
	var first: Button
	for b in biomes:
		var slot := Hud._nine(load(UI + "slot.png"), 14)
		slot.position = Vector2(x, 118)
		slot.size = Vector2(w, 316)
		slot.self_modulate = b.accent.lerp(Color.WHITE, 0.55)
		_panel.add_child(slot)
		_text(b.display_name.to_upper(), _font, 24, b.accent, Vector2(x + 20, 136))
		var won := cleared.has(String(b.id))
		_text("VENCIDO" if won else "NÃO VENCIDO", _font, 13, Color("#FFD27A") if won else Color("#8E9BB3"), Vector2(x + 20, 172))
		var desc := _text(b.description, _font_body, 15, Color("#D5DCE8"), Vector2(x + 20, 202))
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.custom_minimum_size = Vector2(w - 40, 0)
		desc.size = Vector2(w - 40, 150)
		var btn := PauseMenu.make_button(_font, "Entrar")
		btn.custom_minimum_size = Vector2(w - 40, 50)
		btn.position = Vector2(x + 20, 366)
		var id := b.id
		btn.pressed.connect(func() -> void:
			close()
			biome_chosen.emit(id))
		_panel.add_child(btn)
		biome_buttons[id] = btn
		shown[String(id)] = b.display_name
		if first == null:
			first = btn
		x += w + 24.0
	if first != null:
		first.grab_focus.call_deferred()


func _text(t: String, font: Font, size: int, color: Color, pos: Vector2) -> Label:
	var l := Hud._label(font, t, size, color)
	l.position = pos
	_panel.add_child(l)
	return l


static func _clock(sec: float) -> String:
	var s := int(sec)
	if s >= 3600:
		return "%dh%02d" % [s / 3600, (s % 3600) / 60]
	return "%02d:%02d" % [s / 60, s % 60]

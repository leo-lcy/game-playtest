extends Control
## Mid-run shop: three cards, buy with 1-3 or click, continue with ENTER.

signal buy_requested(idx: int)
signal continue_requested

const ITEMS := ["firerate", "spread", "health"]
const COSTS := [30, 50, 40]
const NAMES := ["FIRE RATE +2/s", "SPREAD SHOT", "HEALTH +2"]
const DESCS := ["Shoot faster.", "Extra angled bullets.", "Restore hull."]

var _cards: Array[PanelContainer] = []
var _gems_label: Label
var _gems := 0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var vb := VBoxContainer.new()
	vb.position = Vector2(290, 130)
	vb.size = Vector2(700, 460)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 18)
	add_child(vb)

	var title := Label.new()
	title.text = "SUPPLY CACHE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 44)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	vb.add_child(title)

	_gems_label = Label.new()
	_gems_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gems_label.add_theme_font_size_override("font_size", 24)
	_gems_label.add_theme_color_override("font_color", Color(0.4, 1.0, 0.85))
	vb.add_child(_gems_label)

	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 20)
	vb.add_child(hb)

	for i in 3:
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(210, 220)
		var cv := VBoxContainer.new()
		cv.alignment = BoxContainer.ALIGNMENT_CENTER
		cv.add_theme_constant_override("separation", 10)
		card.add_child(cv)

		var key := Label.new()
		key.text = "[%d]" % (i + 1)
		key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		key.add_theme_font_size_override("font_size", 20)
		key.add_theme_color_override("font_color", Color(0.6, 0.7, 0.85))
		cv.add_child(key)

		var name_l := Label.new()
		name_l.text = NAMES[i]
		name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_l.autowrap_mode = TextServer.AUTOWRAP_WORD
		name_l.add_theme_font_size_override("font_size", 22)
		cv.add_child(name_l)

		var desc := Label.new()
		desc.text = DESCS[i]
		desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		desc.add_theme_font_size_override("font_size", 16)
		desc.add_theme_color_override("font_color", Color(0.65, 0.7, 0.78))
		cv.add_child(desc)

		var cost := Label.new()
		cost.name = "Cost"
		cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cost.add_theme_font_size_override("font_size", 24)
		cost.add_theme_color_override("font_color", Color(0.4, 1.0, 0.85))
		cv.add_child(cost)

		card.gui_input.connect(_on_card_input.bind(i))
		hb.add_child(card)
		_cards.append(card)

	var cont := Button.new()
	cont.text = "CONTINUE (ENTER)"
	cont.custom_minimum_size = Vector2(300, 54)
	cont.add_theme_font_size_override("font_size", 24)
	cont.pressed.connect(func() -> void: continue_requested.emit())
	vb.add_child(cont)


func open(gems: int, _player: Node) -> void:
	_gems = gems
	visible = true
	_gems_label.text = "Your gems: %d" % gems
	for i in 3:
		var cost_l: Label = _cards[i].get_node("VBoxContainer/Cost") if _cards[i].has_node("VBoxContainer/Cost") else _find_cost(_cards[i])
		var afford: bool = gems >= COSTS[i]
		cost_l.text = "%d gems" % COSTS[i]
		cost_l.add_theme_color_override("font_color",
			Color(0.4, 1.0, 0.85) if afford else Color(0.6, 0.35, 0.35))
		_cards[i].modulate = Color(1, 1, 1) if afford else Color(0.6, 0.6, 0.6)


func _find_cost(card: Node) -> Label:
	for child in card.get_children():
		if child is VBoxContainer:
			for gc in child.get_children():
				if gc is Label and gc.name == "Cost":
					return gc
	return null


func _on_card_input(event: InputEvent, idx: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		buy_requested.emit(idx)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1: buy_requested.emit(0)
			KEY_2: buy_requested.emit(1)
			KEY_3: buy_requested.emit(2)
			KEY_ENTER, KEY_SPACE: continue_requested.emit()

extends Control
## Title screen: game name, high score, Start button.

signal start_requested

var _high_label: Label
var _start_btn: Button
var _bg: ColorRect
var _t := 0.0
var _gems: Array[Polygon2D] = []


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS

	_bg = ColorRect.new()
	_bg.color = Color(0.05, 0.07, 0.12)
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_bg)

	# Decorative drifting gems
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	for i in 14:
		var g := Polygon2D.new()
		var s := rng.randf_range(6.0, 14.0)
		g.polygon = PackedVector2Array([
			Vector2(0, -s), Vector2(s * 0.7, 0), Vector2(0, s), Vector2(-s * 0.7, 0)
		])
		g.color = Color(0.3, 0.9, 0.8, rng.randf_range(0.15, 0.4))
		g.position = Vector2(rng.randf_range(0, 1280), rng.randf_range(0, 720))
		add_child(g)
		_gems.append(g)

	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_CENTER)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 24)
	vb.position = Vector2(440, 180)
	vb.size = Vector2(400, 360)
	add_child(vb)

	var title := Label.new()
	title.text = "DIG DESCENT"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 72)
	title.add_theme_color_override("font_color", Color(0.4, 1.0, 0.9))
	vb.add_child(title)

	var sub := Label.new()
	sub.text = "Shoot down. Fall forever."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 22)
	sub.add_theme_color_override("font_color", Color(0.6, 0.7, 0.8))
	vb.add_child(sub)

	_high_label = Label.new()
	_high_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_high_label.add_theme_font_size_override("font_size", 26)
	_high_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	vb.add_child(_high_label)

	_start_btn = Button.new()
	_start_btn.text = "START DESCENT"
	_start_btn.custom_minimum_size = Vector2(280, 64)
	_start_btn.add_theme_font_size_override("font_size", 30)
	_start_btn.pressed.connect(_on_start)
	vb.add_child(_start_btn)

	var hint := Label.new()
	hint.text = "A/D or Arrows: steer   SPACE / Click: fire down\nLand on shop ledges to buy upgrades"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 16)
	hint.add_theme_color_override("font_color", Color(0.45, 0.5, 0.6))
	vb.add_child(hint)

	_start_btn.grab_focus()


func refresh(high_score: int) -> void:
	if _high_label:
		_high_label.text = "Best depth: %d m" % high_score


func _process(delta: float) -> void:
	_t += delta
	for i in _gems.size():
		var g := _gems[i]
		g.position.y += 20.0 * delta * (1.0 + float(i % 3) * 0.4)
		g.rotation += delta * 0.5
		if g.position.y > 740:
			g.position.y = -20


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ENTER or event.keycode == KEY_SPACE:
			_on_start()


func _on_start() -> void:
	start_requested.emit()

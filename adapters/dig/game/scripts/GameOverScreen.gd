extends Control
## Game-over screen: shows run stats and a Retry button.

signal retry_requested

var _ready_done := false
var _stats: Dictionary = {}
var _high := 0

var _stats_label: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS

	var bg := ColorRect.new()
	bg.color = Color(0.10, 0.04, 0.06)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 20)
	vb.position = Vector2(440, 150)
	vb.size = Vector2(400, 420)
	add_child(vb)

	var title := Label.new()
	title.text = "RUN TERMINATED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 56)
	title.add_theme_color_override("font_color", Color(1.0, 0.35, 0.4))
	vb.add_child(title)

	_stats_label = Label.new()
	_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stats_label.add_theme_font_size_override("font_size", 26)
	_stats_label.add_theme_color_override("font_color", Color(0.85, 0.9, 0.95))
	vb.add_child(_stats_label)

	var retry := Button.new()
	retry.text = "RETRY (ENTER)"
	retry.custom_minimum_size = Vector2(280, 60)
	retry.add_theme_font_size_override("font_size", 28)
	retry.pressed.connect(_on_retry)
	vb.add_child(retry)
	retry.grab_focus()

	_ready_done = true
	_apply()


func show_stats(stats: Dictionary, high_score: int) -> void:
	_stats = stats
	_high = high_score
	if _ready_done:
		_apply()


func _apply() -> void:
	if _stats_label == null:
		return
	var depth := int(_stats.get("depth", 0))
	var gems := int(_stats.get("gems", 0))
	var combo := int(_stats.get("max_combo", 0))
	var line := "Depth reached: %d m\nGems collected: %d\nMax combo: x%d" % [depth, gems, combo]
	if depth >= _high and depth > 0:
		line += "\n\nNEW BEST DEPTH!"
	else:
		line += "\n\nBest: %d m" % _high
	_stats_label.text = line


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ENTER or event.keycode == KEY_SPACE:
			_on_retry()


func _on_retry() -> void:
	retry_requested.emit()

extends Control

# The Last Watch — main controller / state machine.

enum State { TITLE, BRIEFING, BATTLE, RESULT }

var state: State = State.TITLE
var battle: Battle
var board: BoardView
var current_map: String = "chapel"

# UI refs
var title_root: Control
var briefing_root: Control
var battle_root: Control
var result_root: Control

var top_bar: Control
var turn_label: Label
var hp_box: HBoxContainer
var unit_card: PanelContainer
var card_name: Label
var card_stats: Label
var card_desc: Label
var end_turn_btn: Button
var log_label: Label
var hint_label: Label
var result_title: Label
var result_body: Label

# Interaction state
var selected: Unit = null
var phase: String = "idle"  # idle, move, attack
var move_tiles: Array = []
var attack_tiles: Array = []
var enemy_acting: bool = false
var enemy_queue: Array = []
var enemy_timer: float = 0.0
var scenario: String = ""

var web_bridge: JavaScriptObject
var revision := 0

func _ready() -> void:
	if OS.has_feature("web"):
		web_bridge = JavaScriptBridge.create_callback(_web_command)
		JavaScriptBridge.get_interface("window").digCommand = web_bridge
	randomize()
	_build_ui()
	_parse_args()
	_enter_title()

func _parse_args() -> void:
	var args := OS.get_cmdline_user_args()
	for i in range(args.size()):
		if args[i] == "--scenario" and i + 1 < args.size():
			scenario = args[i + 1]
	if scenario != "":
		_start_scenario(scenario)

func _start_scenario(id: String) -> void:
	match id:
		"title_flow":
			_enter_title()
		"battle", "battle_chapel":
			current_map = "chapel"
			_enter_battle()
		"battle_courtyard":
			current_map = "courtyard"
			_enter_battle()
		"battle_crypt":
			current_map = "crypt"
			_enter_battle()
		"near_victory":
			current_map = "chapel"
			_enter_battle()
			_setup_near_victory()
		"near_defeat":
			current_map = "courtyard"
			_enter_battle()
			_setup_near_defeat()
		_:
			_enter_title()

func _setup_near_victory() -> void:
	# Leave one enemy alive, weakened; players mostly healthy.
	var es := battle.enemies()
	for i in range(es.size()):
		if i > 0:
			es[i].alive = false
			es[i].hp = 0
	if es.size() > 0:
		es[0].hp = 1
		es[0].grid_pos = Vector2i(6, 3)
	battle.kills = 3
	_refresh_all()

func _setup_near_defeat() -> void:
	var ps := battle.players()
	for i in range(ps.size()):
		if i > 0:
			ps[i].alive = false
			ps[i].hp = 0
	if ps.size() > 0:
		ps[0].hp = 2
		ps[0].grid_pos = Vector2i(4, 4)
	# Keep a couple enemies near.
	var es := battle.enemies()
	for i in range(es.size()):
		if i >= 3:
			es[i].alive = false
			es[i].hp = 0
	_refresh_all()

# ---------------- UI BUILD ----------------

func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = GameData.COL_BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	_build_title()
	_build_briefing()
	_build_battle()
	_build_result()

func _mk_label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

func _mk_button(text: String, size: int = 22) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", GameData.COL_BONE)
	b.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	b.add_theme_color_override("font_pressed_color", GameData.COL_GOLD)
	var sb := StyleBoxFlat.new()
	sb.bg_color = GameData.COL_PANEL_LIGHT
	sb.border_color = GameData.COL_BONE_DIM
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	b.add_theme_stylebox_override("normal", sb)
	var hb := sb.duplicate()
	hb.bg_color = Color(0.20, 0.20, 0.24)
	hb.border_color = GameData.COL_GOLD
	b.add_theme_stylebox_override("hover", hb)
	var pb := sb.duplicate()
	pb.bg_color = GameData.COL_BLOOD_DARK
	b.add_theme_stylebox_override("pressed", pb)
	return b

func _build_title() -> void:
	title_root = Control.new()
	title_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(title_root)

	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.03, 0.04)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	title_root.add_child(bg)

	# Decorative sigil
	var sigil := Sigil.new()
	sigil.set_anchors_preset(Control.PRESET_FULL_RECT)
	sigil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_root.add_child(sigil)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_CENTER)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 14)
	vbox.position = Vector2(0, 0)
	vbox.size = Vector2(1280, 720)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_root.add_child(vbox)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 120)
	vbox.add_child(spacer)

	var t1 := _mk_label("THE LAST WATCH", 72, GameData.COL_BONE)
	t1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(t1)

	var t2 := _mk_label("S T R A T E G Y   :   S K I R M I S H", 22, GameData.COL_BLOOD)
	t2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(t2)

	var spacer2 := Control.new()
	spacer2.custom_minimum_size = Vector2(0, 40)
	vbox.add_child(spacer2)

	var btn_center := CenterContainer.new()
	vbox.add_child(btn_center)
	var btn_col := VBoxContainer.new()
	btn_col.add_theme_constant_override("separation", 12)
	btn_center.add_child(btn_col)

	var begin := _mk_button("BEGIN THE WATCH", 26)
	begin.custom_minimum_size = Vector2(320, 56)
	begin.pressed.connect(_on_begin_pressed)
	btn_col.add_child(begin)

	var quit := _mk_button("ABANDON", 20)
	quit.custom_minimum_size = Vector2(320, 44)
	quit.pressed.connect(func(): get_tree().quit())
	btn_col.add_child(quit)

	var foot := _mk_label("Three hold the line. Six come to break it.", 16, GameData.COL_BONE_DIM)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	foot.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	foot.position = Vector2(0, 660)
	foot.size = Vector2(1280, 30)
	title_root.add_child(foot)

func _build_briefing() -> void:
	briefing_root = Control.new()
	briefing_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	briefing_root.visible = false
	add_child(briefing_root)

	var bg := ColorRect.new()
	bg.color = Color(0.035, 0.035, 0.045)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	briefing_root.add_child(bg)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.position = Vector2(240, 120)
	panel.size = Vector2(800, 480)
	var sb := StyleBoxFlat.new()
	sb.bg_color = GameData.COL_PANEL
	sb.border_color = GameData.COL_BLOOD_DARK
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 40
	sb.content_margin_right = 40
	sb.content_margin_top = 30
	sb.content_margin_bottom = 30
	panel.add_theme_stylebox_override("panel", sb)
	briefing_root.add_child(panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	panel.add_child(v)

	var header := _mk_label("BRIEFING", 18, GameData.COL_BLOOD)
	v.add_child(header)
	var map_title := _mk_label("", 40, GameData.COL_BONE)
	map_title.name = "MapTitle"
	v.add_child(map_title)
	var sep := HSeparator.new()
	v.add_child(sep)
	var body := _mk_label("", 20, GameData.COL_BONE_DIM)
	body.name = "Body"
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(720, 200)
	v.add_child(body)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(spacer)

	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_END
	h.add_theme_constant_override("separation", 12)
	v.add_child(h)
	var back := _mk_button("BACK", 20)
	back.pressed.connect(_enter_title)
	h.add_child(back)
	var deploy := _mk_button("DEPLOY", 24)
	deploy.pressed.connect(_enter_battle)
	h.add_child(deploy)

func _build_battle() -> void:
	battle_root = Control.new()
	battle_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	battle_root.visible = false
	add_child(battle_root)

	board = BoardView.new()
	board.position = Vector2.ZERO
	battle_root.add_child(board)

	# Top bar
	top_bar = PanelContainer.new()
	top_bar.position = Vector2(0, 0)
	top_bar.size = Vector2(1280, 84)
	var tbs := StyleBoxFlat.new()
	tbs.bg_color = Color(0.06, 0.06, 0.08)
	tbs.border_color = GameData.COL_BLOOD_DARK
	tbs.border_width_bottom = 2
	top_bar.add_theme_stylebox_override("panel", tbs)
	battle_root.add_child(top_bar)

	var top_h := HBoxContainer.new()
	top_h.add_theme_constant_override("separation", 24)
	top_bar.add_child(top_h)

	var left_pad := Control.new()
	left_pad.custom_minimum_size = Vector2(20, 0)
	top_h.add_child(left_pad)

	turn_label = _mk_label("TURN 1 — YOUR MOVE", 24, GameData.COL_BONE)
	turn_label.custom_minimum_size = Vector2(360, 0)
	turn_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top_h.add_child(turn_label)

	hp_box = HBoxContainer.new()
	hp_box.add_theme_constant_override("separation", 18)
	hp_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hp_box.alignment = BoxContainer.ALIGNMENT_CENTER
	top_h.add_child(hp_box)

	end_turn_btn = _mk_button("END TURN", 20)
	end_turn_btn.custom_minimum_size = Vector2(160, 48)
	end_turn_btn.pressed.connect(_on_end_turn)
	top_h.add_child(end_turn_btn)

	var right_pad := Control.new()
	right_pad.custom_minimum_size = Vector2(20, 0)
	top_h.add_child(right_pad)

	# Bottom bar
	var bottom := PanelContainer.new()
	bottom.position = Vector2(0, 608)
	bottom.size = Vector2(1280, 112)
	var bbs := StyleBoxFlat.new()
	bbs.bg_color = Color(0.06, 0.06, 0.08)
	bbs.border_color = GameData.COL_BLOOD_DARK
	bbs.border_width_top = 2
	bottom.add_theme_stylebox_override("panel", bbs)
	battle_root.add_child(bottom)

	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 20)
	bottom.add_child(bh)

	var lpad := Control.new()
	lpad.custom_minimum_size = Vector2(20, 0)
	bh.add_child(lpad)

	unit_card = PanelContainer.new()
	unit_card.custom_minimum_size = Vector2(420, 92)
	var ucs := StyleBoxFlat.new()
	ucs.bg_color = GameData.COL_PANEL_LIGHT
	ucs.border_color = GameData.COL_BONE_DIM
	ucs.set_border_width_all(2)
	ucs.set_corner_radius_all(3)
	ucs.content_margin_left = 16
	ucs.content_margin_right = 16
	ucs.content_margin_top = 8
	ucs.content_margin_bottom = 8
	unit_card.add_theme_stylebox_override("panel", ucs)
	bh.add_child(unit_card)

	var card_v := VBoxContainer.new()
	card_v.add_theme_constant_override("separation", 2)
	unit_card.add_child(card_v)
	card_name = _mk_label("No unit selected", 22, GameData.COL_BONE)
	card_v.add_child(card_name)
	card_stats = _mk_label("", 16, GameData.COL_GOLD)
	card_v.add_child(card_stats)
	card_desc = _mk_label("", 14, GameData.COL_BONE_DIM)
	card_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card_desc.custom_minimum_size = Vector2(380, 0)
	card_v.add_child(card_desc)

	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	bh.add_child(mid)
	hint_label = _mk_label("", 16, GameData.COL_BONE_DIM)
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mid.add_child(hint_label)
	log_label = _mk_label("", 14, GameData.COL_BONE_DIM)
	log_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mid.add_child(log_label)

	var rpad := Control.new()
	rpad.custom_minimum_size = Vector2(20, 0)
	bh.add_child(rpad)

func _build_result() -> void:
	result_root = Control.new()
	result_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	result_root.visible = false
	add_child(result_root)

	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.02, 0.03, 0.92)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	result_root.add_child(bg)

	var panel := PanelContainer.new()
	panel.position = Vector2(340, 160)
	panel.size = Vector2(600, 400)
	var sb := StyleBoxFlat.new()
	sb.bg_color = GameData.COL_PANEL
	sb.border_color = GameData.COL_BLOOD
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 40
	sb.content_margin_right = 40
	sb.content_margin_top = 30
	sb.content_margin_bottom = 30
	panel.add_theme_stylebox_override("panel", sb)
	result_root.add_child(panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 20)
	panel.add_child(v)

	result_title = _mk_label("VICTORY", 56, GameData.COL_GOLD)
	result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(result_title)

	result_body = _mk_label("", 20, GameData.COL_BONE_DIM)
	result_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result_body.custom_minimum_size = Vector2(520, 120)
	v.add_child(result_body)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(spacer)

	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 16)
	v.add_child(h)
	var retry := _mk_button("RETRY", 22)
	retry.custom_minimum_size = Vector2(180, 52)
	retry.pressed.connect(_on_retry)
	h.add_child(retry)
	var title := _mk_button("TITLE", 22)
	title.custom_minimum_size = Vector2(180, 52)
	title.pressed.connect(_enter_title)
	h.add_child(title)

# ---------------- STATE TRANSITIONS ----------------

func _enter_title() -> void:
	state = State.TITLE
	title_root.visible = true
	briefing_root.visible = false
	battle_root.visible = false
	result_root.visible = false

func _enter_briefing() -> void:
	state = State.BRIEFING
	title_root.visible = false
	briefing_root.visible = true
	battle_root.visible = false
	result_root.visible = false
	var m: Dictionary = GameData.MAPS[current_map]
	briefing_root.get_node("PanelContainer/VBoxContainer/MapTitle").text = m["name"]
	briefing_root.get_node("PanelContainer/VBoxContainer/Body").text = m["briefing"]

func _on_begin_pressed() -> void:
	current_map = "chapel"
	_enter_briefing()

func _enter_battle() -> void:
	state = State.BATTLE
	title_root.visible = false
	briefing_root.visible = false
	battle_root.visible = true
	result_root.visible = false
	battle = Battle.new()
	battle.setup(current_map)
	board.set_battle(battle)
	selected = null
	phase = "idle"
	move_tiles.clear()
	attack_tiles.clear()
	enemy_acting = false
	enemy_queue.clear()
	_refresh_all()

func _on_retry() -> void:
	_enter_battle()

func _show_result() -> void:
	state = State.RESULT
	result_root.visible = true
	if battle.victory:
		result_title.text = "VICTORY"
		result_title.add_theme_color_override("font_color", GameData.COL_GOLD)
		result_body.text = "The Choir is broken. The Watch endures.\n\nEnemies slain: %d\nTurns taken: %d" % [battle.kills, battle.turn]
	else:
		result_title.text = "DEFEAT"
		result_title.add_theme_color_override("font_color", GameData.COL_BLOOD)
		result_body.text = "The Watch has fallen. The chapel is lost.\n\nEnemies slain: %d\nTurns survived: %d" % [battle.kills, battle.turn]

# ---------------- REFRESH ----------------

func _refresh_all() -> void:
	_refresh_top()
	_refresh_card()
	board.selected = selected
	board.move_tiles = move_tiles
	board.attack_tiles = attack_tiles
	board.queue_redraw()

func _refresh_top() -> void:
	if battle == null:
		return
	if battle.player_turn:
		turn_label.text = "TURN %d — YOUR MOVE" % battle.turn
		turn_label.add_theme_color_override("font_color", GameData.COL_BONE)
	else:
		turn_label.text = "TURN %d — ENEMY" % battle.turn
		turn_label.add_theme_color_override("font_color", GameData.COL_BLOOD)
	end_turn_btn.disabled = not battle.player_turn or enemy_acting or battle.over
	# HP pips
	for c in hp_box.get_children():
		c.queue_free()
	for u in battle.units:
		if not u.is_player:
			continue
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 2)
		var nm := _mk_label(u.display_name, 13, u.color if u.alive else Color(0.3, 0.3, 0.3))
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(nm)
		var pips := HBoxContainer.new()
		pips.alignment = BoxContainer.ALIGNMENT_CENTER
		pips.add_theme_constant_override("separation", 2)
		for i in range(u.max_hp):
			var pip := ColorRect.new()
			pip.custom_minimum_size = Vector2(10, 8)
			if u.alive and i < u.hp:
				pip.color = Color(0.55, 0.75, 0.55)
			else:
				pip.color = Color(0.18, 0.18, 0.20)
			pips.add_child(pip)
		box.add_child(pips)
		hp_box.add_child(box)

func _refresh_card() -> void:
	if selected == null or not selected.alive:
		card_name.text = "No unit selected"
		card_stats.text = ""
		card_desc.text = "Click one of your units to command it."
		return
	card_name.text = selected.display_name
	card_name.add_theme_color_override("font_color", selected.color)
	card_stats.text = "HP %d/%d   MOVE %d   RANGE %d   DMG %d" % [selected.hp, selected.max_hp, selected.move_range, selected.attack_range, selected.damage]
	var a: Dictionary = GameData.ARCHETYPES[selected.type]
	card_desc.text = a["desc"]
	if selected.has_moved and selected.has_attacked:
		card_desc.text += "  [Spent]"
	elif selected.has_moved:
		card_desc.text += "  [Moved — may attack]"
	elif selected.has_attacked:
		card_desc.text += "  [Attacked — may move]"

func _set_hint(s: String) -> void:
	hint_label.text = s

func _update_log() -> void:
	if battle == null:
		return
	log_label.text = battle.log_lines[battle.log_lines.size() - 1] if battle.log_lines.size() > 0 else ""

# ---------------- INPUT ----------------

func _unhandled_input(event: InputEvent) -> void:
	if state != State.BATTLE:
		return
	if event is InputEventMouseMotion:
		var t := board.screen_to_tile(event.position)
		if t != board.hover_tile:
			board.hover_tile = t
			board.queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if enemy_acting or battle.over:
			return
		var t := board.screen_to_tile(event.position)
		if t.x >= 0:
			_on_tile_clicked(t)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE:
			_on_space()
		elif event.keycode == KEY_ESCAPE:
			_cancel_selection()
		elif event.keycode == KEY_ENTER or event.keycode == KEY_TAB:
			_on_end_turn()

func _on_space() -> void:
	if selected == null or not selected.alive:
		return
	if phase == "attack":
		# Skip attack.
		selected.has_attacked = true
		phase = "idle"
		move_tiles.clear()
		attack_tiles.clear()
		_set_hint("Attack skipped.")
		_refresh_all()
		_check_auto_end()

func _cancel_selection() -> void:
	selected = null
	phase = "idle"
	move_tiles.clear()
	attack_tiles.clear()
	_set_hint("")
	_refresh_all()

func _on_tile_clicked(t: Vector2i) -> void:
	if not battle.player_turn:
		return
	var u := battle.unit_at(t)
	# If in attack phase and clicked an enemy in range -> attack.
	if phase == "attack" and selected != null:
		if u != null and not u.is_player and attack_tiles.has(t):
			_do_player_attack(selected, u)
			return
		# Clicking elsewhere cancels attack phase (skip).
		selected.has_attacked = true
		phase = "idle"
		move_tiles.clear()
		attack_tiles.clear()
		_refresh_all()
		_check_auto_end()
		return
	# If in move phase and clicked a move tile -> move.
	if phase == "move" and selected != null:
		if move_tiles.has(t):
			_do_player_move(selected, t)
			return
	# Select a player unit.
	if u != null and u.is_player:
		_select_unit(u)
		return
	# Clicking empty / enemy with nothing selected: deselect.
	_cancel_selection()

func _select_unit(u: Unit) -> void:
	selected = u
	move_tiles.clear()
	attack_tiles.clear()
	if u.has_moved and u.has_attacked:
		phase = "idle"
		_set_hint("%s has already acted." % u.display_name)
		_refresh_all()
		return
	if not u.has_moved:
		phase = "move"
		move_tiles = battle.reachable(u)
		_set_hint("Choose a tile to move %s." % u.display_name)
	else:
		# Already moved: go straight to attack.
		phase = "attack"
		attack_tiles = battle.attack_tiles(u, u.grid_pos)
		_set_hint("Choose a target for %s, or SPACE to skip." % u.display_name)
	_refresh_all()

func _do_player_move(u: Unit, t: Vector2i) -> void:
	u.grid_pos = t
	u.has_moved = true
	move_tiles.clear()
	# Hazard damage on entry.
	if battle.terrain_at(t) == GameData.Terrain.HAZARD:
		battle.apply_damage(u, 1)
		board.add_floater(t, "-1", GameData.COL_HAZARD)
		board.add_flash(t, GameData.COL_HAZARD)
		battle.add_log("%s is scorched by the flames." % u.display_name)
		battle.check_end()
		if battle.over:
			_refresh_all()
			_show_result()
			return
	# Now attack phase.
	phase = "attack"
	attack_tiles = battle.attack_tiles(u, u.grid_pos)
	if attack_tiles.is_empty():
		u.has_attacked = true
		phase = "idle"
		_set_hint("%s has no target in range." % u.display_name)
	else:
		_set_hint("Choose a target for %s, or SPACE to skip." % u.display_name)
	_refresh_all()
	_check_auto_end()

func _do_player_attack(u: Unit, target: Unit) -> void:
	var results := battle.resolve_attack(u, target)
	for r in results:
		var died := battle.apply_damage(r["unit"], r["dmg"])
		board.add_floater(r["unit"].grid_pos, "-%d" % r["dmg"], GameData.COL_BLOOD)
		board.add_flash(r["unit"].grid_pos, GameData.COL_BLOOD)
		if died:
			battle.add_log("%s falls." % r["unit"].display_name)
	board.shake = 0.6
	u.has_attacked = true
	phase = "idle"
	move_tiles.clear()
	attack_tiles.clear()
	battle.add_log("%s strikes %s." % [u.display_name, target.display_name])
	battle.check_end()
	_refresh_all()
	if battle.over:
		_show_result()
		return
	_check_auto_end()

func _check_auto_end() -> void:
	# If all player units have acted, hint to end turn.
	var any := false
	for u in battle.players():
		if u.can_act():
			any = true
			break
	if not any:
		_set_hint("All units have acted. End Turn (ENTER).")

# ---------------- TURN FLOW ----------------

func _on_end_turn() -> void:
	if not battle.player_turn or enemy_acting or battle.over:
		return
	selected = null
	phase = "idle"
	move_tiles.clear()
	attack_tiles.clear()
	battle.end_player_turn()
	_refresh_all()
	_set_hint("The enemy advances...")
	enemy_queue = EnemyAI.plan_turn(battle)
	enemy_acting = true
	enemy_timer = 0.35
	_refresh_top()

func _process(delta: float) -> void:
	if state != State.BATTLE or battle == null:
		return
	if enemy_acting:
		enemy_timer -= delta
		if enemy_timer <= 0.0:
			_step_enemy()

func _step_enemy() -> void:
	if enemy_queue.is_empty():
		enemy_acting = false
		if battle.over:
			_show_result()
			return
		battle.begin_player_turn()
		_refresh_all()
		_update_log()
		_set_hint("Your move.")
		return
	var act: Dictionary = enemy_queue.pop_front()
	var u: Unit = act["unit"]
	if not u.alive:
		enemy_timer = 0.05
		return
	if act["type"] == "move":
		u.grid_pos = act["to"]
		board.add_flash(act["to"], Color(0.6, 0.2, 0.2, 0.4))
		enemy_timer = 0.28
	elif act["type"] == "attack":
		var tgt: Unit = act["target"]
		for r in act["results"]:
			board.add_floater(r["unit"].grid_pos, "-%d" % r["dmg"], GameData.COL_BLOOD)
			board.add_flash(r["unit"].grid_pos, GameData.COL_BLOOD)
		board.shake = 0.7
		battle.add_log("%s strikes %s." % [u.display_name, tgt.display_name])
		enemy_timer = 0.4
	board.queue_redraw()
	_refresh_top()
	_update_log()
	if battle.over:
		enemy_queue.clear()
		enemy_acting = false
		_show_result()

func _web_command(args: Array) -> void:
	var op := str(args[0])
	if op == "start" and state != State.BATTLE:
		_enter_battle()
		revision += 1
	var options := {}
	if state == State.BATTLE and battle.player_turn and not enemy_acting and not battle.over:
		options = _public_actions()
		if op == "act" and int(args[1]) == revision and options.has(str(args[2])):
			var action: Dictionary = options[str(args[2])]
			match action.kind:
				"end": _on_end_turn()
				"move":
					_select_unit(battle.unit_at(Vector2i(action.from[0],action.from[1])))
					_on_tile_clicked(Vector2i(action.to[0],action.to[1]))
				"attack", "skip":
					_on_tile_clicked(Vector2i(action.to[0],action.to[1]))
			revision += 1
			options = _public_actions() if state == State.BATTLE and battle.player_turn and not enemy_acting else {}
	var view := {"phase":"title","turn":0,"status":""}
	if state == State.RESULT:
		view = {"phase":"end","won":battle.victory,"turn":battle.turn,"status":result_title.text}
	elif state == State.BATTLE:
		var units := []
		for u in battle.units:
			if u.alive:
				units.append({"id":u.id, "team":"player" if u.is_player else "enemy","name":u.display_name,
					"xy":_xy(u.grid_pos),"hp":u.hp,"move":u.move_range,"range":u.attack_range,
					"damage":u.damage,"moved":u.has_moved,"attacked":u.has_attacked})
		view = {"phase":"battle" if not options.is_empty() else "waiting","turn":battle.turn,
			"terrain":battle.terrain,"units":units,"status":hint_label.text}
	JavaScriptBridge.get_interface("window").digSnapshot = JSON.stringify({
		"revision":revision,"view":view,"actions":options})

func _xy(tile: Vector2i) -> Array:
	return [tile.x,tile.y]

func _public_actions() -> Dictionary:
	var options := {"end":{"kind":"end","label":"End turn"}}
	if phase == "attack" and selected != null:
		options = {"skip":{"kind":"skip","to":[-1,-1],"label":"Skip attack"}}
		for tile in attack_tiles:
			var target := battle.unit_at(tile)
			if target != null:
				options["attack_%d_%d" % [tile.x,tile.y]] = {"kind":"attack","to":_xy(tile),
					"label":"%s attacks %s at %s" % [selected.display_name,target.display_name,_xy(tile)]}
		return options
	for u in battle.living_players():
		if u.has_moved:
			continue
		for tile in battle.reachable(u):
			options["move_%d_%d_%d" % [u.id,tile.x,tile.y]] = {"kind":"move","from":_xy(u.grid_pos),"to":_xy(tile),
				"label":"Move %s at %s to %s" % [u.display_name,_xy(u.grid_pos),_xy(tile)]}
	return options

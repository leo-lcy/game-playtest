class_name BoardView
extends Node2D

# Renders the grid, terrain, units, overlays, and floating damage numbers.

var battle: Battle
var selected: Unit = null
var move_tiles: Array = []
var attack_tiles: Array = []
var hover_tile: Vector2i = Vector2i(-1, -1)
var floaters: Array = []  # {pos: Vector2, text: String, color: Color, life: float, vy: float}
var shake: float = 0.0
var flash_tiles: Array = []  # {pos, color, life}

func _ready() -> void:
	set_process(true)

func set_battle(b: Battle) -> void:
	battle = b
	queue_redraw()

func clear_overlays() -> void:
	move_tiles.clear()
	attack_tiles.clear()
	queue_redraw()

func add_floater(grid_pos: Vector2i, text: String, color: Color) -> void:
	var center := tile_center(grid_pos)
	floaters.append({"pos": center + Vector2(0, -10), "text": text, "color": color, "life": 1.0, "vy": -34.0})

func add_flash(grid_pos: Vector2i, color: Color) -> void:
	flash_tiles.append({"pos": grid_pos, "color": color, "life": 0.5})

func tile_center(p: Vector2i) -> Vector2:
	return Vector2(GameData.BOARD_X + p.x * GameData.TILE + GameData.TILE * 0.5,
		GameData.BOARD_Y + p.y * GameData.TILE + GameData.TILE * 0.5)

func tile_rect(p: Vector2i) -> Rect2:
	return Rect2(GameData.BOARD_X + p.x * GameData.TILE, GameData.BOARD_Y + p.y * GameData.TILE,
		GameData.TILE, GameData.TILE)

func screen_to_tile(pos: Vector2) -> Vector2i:
	var lx := pos.x - GameData.BOARD_X
	var ly := pos.y - GameData.BOARD_Y
	if lx < 0 or ly < 0:
		return Vector2i(-1, -1)
	var tx := int(lx / GameData.TILE)
	var ty := int(ly / GameData.TILE)
	if tx >= GameData.GRID_W or ty >= GameData.GRID_H:
		return Vector2i(-1, -1)
	return Vector2i(tx, ty)

func _process(delta: float) -> void:
	var dirty := false
	for f in floaters:
		f["life"] -= delta
		f["pos"].y += f["vy"] * delta
		f["vy"] += 40.0 * delta
		dirty = true
	floaters = floaters.filter(func(f): return f["life"] > 0.0)
	for fl in flash_tiles:
		fl["life"] -= delta
	flash_tiles = flash_tiles.filter(func(fl): return fl["life"] > 0.0)
	if shake > 0.0:
		shake = max(0.0, shake - delta * 3.0)
		dirty = true
	if dirty:
		queue_redraw()

func _draw() -> void:
	if battle == null:
		return
	var offset := Vector2.ZERO
	if shake > 0.0:
		offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake * 6.0
	draw_set_transform(offset, 0.0, Vector2.ONE)
	_draw_board()
	_draw_overlays()
	_draw_units()
	_draw_floaters()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_board() -> void:
	# Board backdrop
	var board_rect := Rect2(GameData.BOARD_X - 6, GameData.BOARD_Y - 6,
		GameData.GRID_W * GameData.TILE + 12, GameData.GRID_H * GameData.TILE + 12)
	draw_rect(board_rect, Color(0.02, 0.02, 0.03))
	draw_rect(board_rect, GameData.COL_BONE_DIM, false, 2.0)
	for y in range(GameData.GRID_H):
		for x in range(GameData.GRID_W):
			var p := Vector2i(x, y)
			var r := tile_rect(p)
			var t := battle.terrain_at(p)
			var base := Color(0.10, 0.10, 0.12)
			if (x + y) % 2 == 0:
				base = Color(0.115, 0.115, 0.135)
			match t:
				GameData.Terrain.WALL:
					base = Color(0.20, 0.19, 0.22)
				GameData.Terrain.HAZARD:
					base = Color(0.16, 0.10, 0.07)
				GameData.Terrain.COVER:
					base = Color(0.10, 0.14, 0.11)
			draw_rect(r, base)
			# grid lines
			draw_rect(r, Color(0.0, 0.0, 0.0, 0.35), false, 1.0)
			match t:
				GameData.Terrain.WALL:
					_draw_wall(r)
				GameData.Terrain.HAZARD:
					_draw_hazard(r)
				GameData.Terrain.COVER:
					_draw_cover(r)

func _draw_wall(r: Rect2) -> void:
	var inner := r.grow(-4)
	draw_rect(inner, Color(0.28, 0.27, 0.30))
	draw_rect(inner, Color(0.42, 0.40, 0.44), false, 2.0)
	# brick lines
	var y := inner.position.y + 12
	while y < inner.end.y:
		draw_line(Vector2(inner.position.x, y), Vector2(inner.end.x, y), Color(0.18, 0.17, 0.20), 1.0)
		y += 12

func _draw_hazard(r: Rect2) -> void:
	var c := r.get_center()
	# flame-ish triangles
	for i in range(3):
		var ox := (i - 1) * 14.0
		var pts := PackedVector2Array([
			c + Vector2(ox - 7, 14),
			c + Vector2(ox, -14 + abs(i - 1) * 4),
			c + Vector2(ox + 7, 14),
		])
		draw_colored_polygon(pts, Color(0.85, 0.42, 0.12, 0.85))
		draw_colored_polygon(PackedVector2Array([
			c + Vector2(ox - 3, 12),
			c + Vector2(ox, -4),
			c + Vector2(ox + 3, 12),
		]), Color(0.95, 0.75, 0.25, 0.9))

func _draw_cover(r: Rect2) -> void:
	var inner := r.grow(-10)
	draw_rect(inner, Color(0.22, 0.30, 0.24))
	draw_rect(inner, Color(0.40, 0.55, 0.42), false, 2.0)
	draw_line(inner.position, inner.end, Color(0.40, 0.55, 0.42, 0.6), 1.0)
	draw_line(Vector2(inner.end.x, inner.position.y), Vector2(inner.position.x, inner.end.y), Color(0.40, 0.55, 0.42, 0.6), 1.0)

func _draw_overlays() -> void:
	for p in move_tiles:
		var r := tile_rect(p)
		draw_rect(r.grow(-2), GameData.COL_MOVE)
		draw_rect(r.grow(-2), Color(0.5, 0.75, 1.0, 0.8), false, 1.5)
	for p in attack_tiles:
		var r := tile_rect(p)
		draw_rect(r.grow(-2), GameData.COL_ATTACK)
		draw_rect(r.grow(-2), Color(1.0, 0.4, 0.4, 0.9), false, 2.0)
	for fl in flash_tiles:
		var r := tile_rect(fl["pos"])
		var a: float = clamp(fl["life"] / 0.5, 0.0, 1.0)
		var col: Color = fl["color"]
		col.a = a * 0.7
		draw_rect(r.grow(-2), col)
	if hover_tile.x >= 0 and battle.in_bounds(hover_tile):
		var r := tile_rect(hover_tile)
		draw_rect(r.grow(-1), Color(1, 1, 1, 0.5), false, 2.0)

func _draw_units() -> void:
	for u in battle.units:
		if not u.alive:
			continue
		var c := tile_center(u.grid_pos)
		var r := Rect2(c - Vector2(24, 24), Vector2(48, 48))
		# shadow
		draw_circle(c + Vector2(0, 20), 18, Color(0, 0, 0, 0.4))
		# body
		var body: Color = u.color
		if u == selected:
			draw_rect(r.grow(4), GameData.COL_GOLD, false, 3.0)
		draw_rect(r, body.darkened(0.35))
		draw_rect(r, body, false, 2.0)
		# glyph
		var font := ThemeDB.fallback_font
		var fs := 26
		var text_size := font.get_string_size(u.glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		draw_string(font, c - Vector2(text_size.x * 0.5, -fs * 0.32), u.glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.95, 0.93, 0.85))
		# HP pips
		var pip_w: float = 8.0
		var total_w: float = u.max_hp * (pip_w + 2) - 2
		var start_x: float = c.x - total_w * 0.5
		var py := c.y + 28
		for i in range(u.max_hp):
			var pr := Rect2(start_x + i * (pip_w + 2), py, pip_w, 5)
			if i < u.hp:
				draw_rect(pr, Color(0.75, 0.25, 0.28) if not u.is_player else Color(0.55, 0.75, 0.55))
			else:
				draw_rect(pr, Color(0.2, 0.2, 0.22))
		# spent indicator
		if u.is_player and u.has_moved and u.has_attacked:
			draw_circle(c + Vector2(20, -20), 5, Color(0.3, 0.3, 0.3))

func _draw_floaters() -> void:
	var font := ThemeDB.fallback_font
	for f in floaters:
		var a: float = clamp(f["life"], 0.0, 1.0)
		var col: Color = f["color"]
		col.a = a
		var fs := 22
		var ts := font.get_string_size(f["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		draw_string(font, f["pos"] - Vector2(ts.x * 0.5, 0), f["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)

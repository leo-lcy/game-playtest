extends Node2D
## Core gameplay: endless vertical shaft, terrain, enemies, gems, shop, HUD.

signal game_over(stats: Dictionary)

const Player := preload("res://scripts/Player.gd")
const ShopPanel := preload("res://scripts/ShopPanel.gd")

# --- Shaft geometry ---
const COLS := 12
const CELL := 48
const SHAFT_W := COLS * CELL               # 576
const SHAFT_X := (1280 - SHAFT_W) / 2.0    # 352
const ROWS_AHEAD := 24                     # rows generated below camera
const ROWS_BEHIND := 6
const PX_PER_METER := 32.0
const TIER_METERS := 250

# Block types
const B_EMPTY := 0
const B_SOFT := 1
const B_HARD := 2
const B_SPIKE := 3
const B_SHOP := 4   # shop ledge block (indestructible, safe)

var player: CharacterBody2D
var cam: Camera2D
var hud: CanvasLayer
var shop_panel: Control

var rng := RandomNumberGenerator.new()
var blocks := {}            # Vector2i(col,row) -> StaticBody2D
var bullets: Array[Dictionary] = []
var enemies: Array[Dictionary] = []
var gems: Array[Dictionary] = []
var particles: Array[Dictionary] = []

var depth_px := 0.0         # camera depth in pixels (top of screen)
var max_row_gen := 0        # deepest row generated
var scroll_speed := 60.0    # px/s auto-scroll floor
var running := false
var shop_open := false
var next_shop_tier := 1

# Stats
var gem_count := 0
var combo := 0
var max_combo := 0
var run_start_depth := 0.0

# HUD nodes
var _hud_depth: Label
var _hud_gems: Label
var _hud_combo: Label
var _hud_hp: Label
var _hud_shield: Label
var _shake := 0.0
var _enemy_timer := 0.0
var _bullet_layer: Node2D
var _gem_layer: Node2D
var _enemy_layer: Node2D
var _fx_layer: Node2D
var _bg: Polygon2D
var _walls: Array[ColorRect] = []


func setup(scenario: String) -> void:
	match scenario:
		"descent":
			_init_run(777, 0.0, 3, 0)
		"shop":
			_init_run(4242, 0.0, 3, 120)
			# Force a shop platform right below and open it
			_force_shop_setup()
		"late":
			_init_run(9001, 1800.0 * PX_PER_METER, 3, 40)
		"gameover":
			_init_run(555, 900.0 * PX_PER_METER, 0, 64)
			combo = 12
			max_combo = 12
			_end_run()
		_:
			_init_run(-1, 0.0, 3, 0)


func _init_run(seed_val: int, start_depth_px: float, start_hp: int, start_gems: int) -> void:
	if seed_val >= 0:
		rng.seed = seed_val
	else:
		rng.randomize()

	# Visual layers
	_bg = Polygon2D.new()
	_bg.color = Color(0.05, 0.07, 0.12)
	_bg.polygon = PackedVector2Array([Vector2(-2000, -2000), Vector2(4000, -2000), Vector2(4000, 60000), Vector2(-2000, 60000)])
	_bg.z_index = -100
	add_child(_bg)

	_bullet_layer = Node2D.new()
	_gem_layer = Node2D.new()
	_enemy_layer = Node2D.new()
	_fx_layer = Node2D.new()
	add_child(_bullet_layer)
	add_child(_gem_layer)
	add_child(_enemy_layer)
	add_child(_fx_layer)

	# Player
	player = CharacterBody2D.new()
	player.set_script(Player)
	player.position = Vector2(640, 100)
	add_child(player)
	player.setup(self)
	player.hp = start_hp
	player.fired.connect(_on_player_fired)
	player.landed.connect(_on_player_landed)
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Player.SIZE
	shape.shape = rect
	player.add_child(shape)

	# Camera
	cam = Camera2D.new()
	cam.position = Vector2(640, 360)
	cam.enabled = true
	add_child(cam)

	# Walls (visual side borders that follow camera)
	for side in 2:
		var w := ColorRect.new()
		w.color = Color(0.12, 0.16, 0.22)
		w.size = Vector2(SHAFT_X, 720)
		w.position = Vector2(0 if side == 0 else 1280 - SHAFT_X, 0)
		w.z_index = 50
		cam.add_child(w)
		w.position.x = -640.0 if side == 0 else 1280.0 - 640.0 - SHAFT_X
		w.position.y = -360
		_walls.append(w)

	# HUD
	_build_hud()

	# Shop panel
	shop_panel = Control.new()
	shop_panel.set_script(ShopPanel)
	var shop_layer := CanvasLayer.new()
	shop_layer.layer = 20
	add_child(shop_layer)
	shop_layer.add_child(shop_panel)
	shop_panel.visible = false
	shop_panel.buy_requested.connect(_on_shop_buy)
	shop_panel.continue_requested.connect(_on_shop_continue)

	# Starting depth
	depth_px = start_depth_px
	run_start_depth = start_depth_px
	gem_count = start_gems
	max_row_gen = int(depth_px / CELL) - ROWS_BEHIND
	if max_row_gen < 0:
		max_row_gen = 0
	# Pre-generate rows around start
	_ensure_rows()
	# Place player at a safe spot above generated terrain
	player.position = Vector2(640, depth_px + 120)
	cam.position.y = depth_px + 360

	scroll_speed = _scroll_for_tier(_tier())
	running = true
	_update_hud()


func _tier() -> int:
	return int(depth_m() / TIER_METERS)


func depth_m() -> float:
	return maxf(0.0, (depth_px) / PX_PER_METER)


func _scroll_for_tier(t: int) -> float:
	return 60.0 + float(t) * 22.0


func _ensure_rows() -> void:
	var need := int((depth_px + 720 + ROWS_AHEAD * CELL) / CELL)
	while max_row_gen <= need:
		_gen_row(max_row_gen)
		max_row_gen += 1
	# Cull rows far above
	var cull_before := int((depth_px - ROWS_BEHIND * CELL) / CELL)
	var to_del: Array = []
	for k in blocks.keys():
		if k.y < cull_before:
			to_del.append(k)
	for k in to_del:
		blocks[k].queue_free()
		blocks.erase(k)


func _gen_row(row: int) -> void:
	if row < 3:
		return  # open sky at the surface
	var t := _tier_for_row(row)
	# Shop platform every 3rd tier boundary
	var tier_row := int((float(next_shop_tier) * TIER_METERS * PX_PER_METER) / CELL)
	if row == tier_row:
		_gen_shop_row(row)
		next_shop_tier += 2
		return

	var density := clampf(0.28 + float(t) * 0.045, 0.28, 0.62)
	# Guarantee a survivable gap: pick 2-3 guaranteed empty columns
	var gap_col := rng.randi_range(0, COLS - 1)
	var gap2 := clampi(gap_col + (1 if rng.randf() < 0.5 else -1), 0, COLS - 1)
	for c in COLS:
		if c == gap_col or c == gap2:
			continue
		if rng.randf() < density:
			var roll := rng.randf()
			var bt := B_SOFT
			if roll < 0.12 + float(t) * 0.01:
				bt = B_SPIKE
			elif roll < 0.38:
				bt = B_HARD
			_spawn_block(c, row, bt)


func _tier_for_row(row: int) -> int:
	return int((float(row) * CELL / PX_PER_METER) / TIER_METERS)


func _gen_shop_row(row: int) -> void:
	# Wide safe ledge across most of the shaft
	for c in range(1, COLS - 1):
		_spawn_block(c, row, B_SHOP)


func _spawn_block(c: int, row: int, bt: int) -> void:
	var body := StaticBody2D.new()
	body.position = Vector2(SHAFT_X + c * CELL + CELL / 2.0, row * CELL + CELL / 2.0)
	var cs := CollisionShape2D.new()
	var r := RectangleShape2D.new()
	r.size = Vector2(CELL, CELL)
	cs.shape = r
	body.add_child(cs)
	body.set_meta("type", bt)
	body.set_meta("hp", 1 if bt == B_SOFT else (3 if bt == B_HARD else 9999))
	body.set_meta("key", Vector2i(c, row))
	if bt == B_SPIKE:
		body.set_meta("hazard", true)
		# Spikes damage but don't block: shrink collision to lower half
		r.size = Vector2(CELL, 14)
		cs.position = Vector2(0, CELL / 2.0 - 7)
	var vis := Polygon2D.new()
	vis.polygon = PackedVector2Array([
		Vector2(-CELL / 2, -CELL / 2), Vector2(CELL / 2, -CELL / 2),
		Vector2(CELL / 2, CELL / 2), Vector2(-CELL / 2, CELL / 2)
	])
	match bt:
		B_SOFT: vis.color = Color(0.35, 0.5, 0.35)
		B_HARD: vis.color = Color(0.4, 0.42, 0.5)
		B_SPIKE: vis.color = Color(0.5, 0.2, 0.25)
		B_SHOP: vis.color = Color(0.25, 0.45, 0.55)
	body.add_child(vis)
	if bt == B_SPIKE:
		var spikes := Polygon2D.new()
		var pts := PackedVector2Array()
		for i in 4:
			var x0 := -CELL / 2.0 + i * (CELL / 4.0)
			pts.append(Vector2(x0, CELL / 2.0))
			pts.append(Vector2(x0 + CELL / 8.0, -CELL / 2.0 + 8))
			pts.append(Vector2(x0 + CELL / 4.0, CELL / 2.0))
		spikes.polygon = pts
		spikes.color = Color(0.95, 0.3, 0.35)
		body.add_child(spikes)
	if bt == B_SHOP:
		var sign := Polygon2D.new()
		sign.polygon = PackedVector2Array([Vector2(-10, -CELL / 2 - 14), Vector2(10, -CELL / 2 - 14), Vector2(10, -CELL / 2), Vector2(-10, -CELL / 2)])
		sign.color = Color(1.0, 0.85, 0.3)
		body.add_child(sign)
	add_child(body)
	blocks[Vector2i(c, row)] = body


# ---------------------------------------------------------------- process ---

func _physics_process(delta: float) -> void:
	if not running:
		return
	if shop_open:
		# World frozen while shopping; player rests on ledge.
		return

	# Auto-scroll floor: camera never moves up, minimum downward speed
	scroll_speed = _scroll_for_tier(_tier())
	var target_y := player.position.y - 120.0
	var cam_floor := cam.position.y + scroll_speed * delta
	cam.position.y = maxf(cam_floor, lerpf(cam.position.y, target_y, 8.0 * delta))
	depth_px = maxf(depth_px, cam.position.y - 360.0)

	_ensure_rows()
	_update_bullets(delta)
	_update_enemies(delta)
	_update_gems(delta)
	_update_particles(delta)
	_spawn_enemies(delta)

	# Crushed against top of screen.
	# Push the diver well back into view and grant a mercy window so the
	# auto-scroll can't chain-crush a player who is hovering or catching
	# their breath on a ledge (both intended mechanics).
	if player.alive and player.position.y < depth_px + 10:
		if hurt_player(1, "crush"):
			player.position.y = depth_px + 220.0
			player.velocity.y = maxf(player.velocity.y, 260.0)
			player.grant_invulnerability(1.6)

	# Screen shake
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta * 3.0)
		cam.offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake * 10.0
	else:
		cam.offset = Vector2.ZERO

	_update_hud()
	queue_redraw()


func _on_player_fired(dir: Vector2) -> void:
	var b := {
		"pos": player.position + Vector2(0, 24),
		"vel": dir * 900.0,
		"life": 0.9,
	}
	bullets.append(b)
	_spawn_muzzle()


func _update_bullets(delta: float) -> void:
	var dead: Array[int] = []
	for i in bullets.size():
		var b = bullets[i]
		b.pos += b.vel * delta
		b.life -= delta
		bullets[i] = b
		if b.life <= 0.0:
			dead.append(i)
			continue
		# Hit blocks
		var cell := Vector2i(int((b.pos.x - SHAFT_X) / CELL), int(b.pos.y / CELL))
		if blocks.has(cell):
			var blk = blocks[cell]
			var bt: int = blk.get_meta("type")
			if bt != B_SHOP:
				var hp: int = blk.get_meta("hp") - 1
				blk.set_meta("hp", hp)
				_spawn_hit_fx(b.pos)
				if hp <= 0:
					_destroy_block(cell, blk, bt)
				dead.append(i)
				continue
		# Hit enemies
		for j in enemies.size():
			var e = enemies[j]
			if e.hp > 0 and b.pos.distance_to(e.pos) < 20.0:
				e.hp -= 1
				enemies[j] = e
				_spawn_hit_fx(b.pos)
				if e.hp <= 0:
					_kill_enemy(j)
				dead.append(i)
				break
	for i in range(dead.size() - 1, -1, -1):
		bullets.remove_at(dead[i])


func _destroy_block(cell: Vector2i, blk: StaticBody2D, bt: int) -> void:
	blocks.erase(cell)
	blk.queue_free()
	_spawn_break_fx(blk.position, bt)
	if bt == B_SOFT and rng.randf() < 0.6:
		_spawn_gem(blk.position)
	if bt == B_HARD:
		_add_combo()
		if rng.randf() < 0.8:
			_spawn_gem(blk.position)


func _spawn_enemies(delta: float) -> void:
	var t := _tier()
	_enemy_timer -= delta
	if _enemy_timer <= 0.0:
		_enemy_timer = clampf(3.0 - float(t) * 0.3, 0.9, 3.0)
		if enemies.size() < 3 + t:
			var x := rng.randf_range(SHAFT_X + 40, SHAFT_X + SHAFT_W - 40)
			var y := cam.position.y + 420
			var dir := 1.0 if rng.randf() < 0.5 else -1.0
			enemies.append({
				"pos": Vector2(x, y),
				"vel": Vector2(dir * (60.0 + float(t) * 12.0), 0),
				"hp": 2,
			})


func _update_enemies(delta: float) -> void:
	var dead: Array[int] = []
	for i in enemies.size():
		var e = enemies[i]
		e.pos += e.vel * delta
		if e.pos.x < SHAFT_X + 20 or e.pos.x > SHAFT_X + SHAFT_W - 20:
			e.vel.x = -e.vel.x
		enemies[i] = e
		# Off screen above -> remove
		if e.pos.y < depth_px - 60:
			dead.append(i)
			continue
		# Touch player
		if player.alive and e.pos.distance_to(player.position) < 30.0:
			if hurt_player(1, "enemy"):
				dead.append(i)
	for i in range(dead.size() - 1, -1, -1):
		enemies.remove_at(dead[i])


func _kill_enemy(idx: int) -> void:
	var e = enemies[idx]
	_spawn_break_fx(e.pos, -1)
	_spawn_gem(e.pos)
	enemies.remove_at(idx)
	_add_combo()


func _add_combo() -> void:
	combo += 1
	max_combo = maxi(max_combo, combo)


func _on_player_landed() -> void:
	combo = 0
	# Check if landed on a shop ledge
	var below := Vector2i(int((player.position.x - SHAFT_X) / CELL), int((player.position.y + 24) / CELL))
	if blocks.has(below) and blocks[below].get_meta("type") == B_SHOP:
		_open_shop()


func hurt_player(amount: int, _source: String) -> bool:
	if not player.alive:
		return false
	var applied: bool = player.take_damage(amount)
	if applied:
		_shake = 1.0
		_spawn_hit_fx(player.position)
		if not player.alive:
			_end_run()
	return applied


func _end_run() -> void:
	running = false
	var stats := {
		"depth": int(depth_m()),
		"gems": gem_count,
		"max_combo": max_combo,
	}
	# Let the explosion frame render, then transition
	await get_tree().create_timer(0.6).timeout
	game_over.emit(stats)


# ------------------------------------------------------------------- gems ---

func _spawn_gem(pos: Vector2) -> void:
	gems.append({"pos": pos, "vel": Vector2(rng.randf_range(-40, 40), -120), "t": 0.0})


func _update_gems(delta: float) -> void:
	var dead: Array[int] = []
	for i in gems.size():
		var g = gems[i]
		g.t += delta
		g.vel.y += 500.0 * delta
		# Magnet toward player when close
		var d: Vector2 = player.position - g.pos
		if d.length() < 110:
			g.vel = d.normalized() * 320.0
		g.pos += g.vel * delta
		gems[i] = g
		if d.length() < 24:
			var mult := 1.0 + 0.25 * float(combo)
			gem_count += int(round(1.0 * mult))
			_spawn_gem_pop(g.pos)
			dead.append(i)
		elif g.pos.y > cam.position.y + 500:
			dead.append(i)
	for i in range(dead.size() - 1, -1, -1):
		gems.remove_at(dead[i])


# ------------------------------------------------------------------- shop ---

func _force_shop_setup() -> void:
	# Clear a pocket and place a shop ledge directly under the player
	var row := int((player.position.y + 200) / CELL)
	for r in range(row - 4, row + 3):
		for c in COLS:
			var k := Vector2i(c, r)
			if blocks.has(k):
				blocks[k].queue_free()
				blocks.erase(k)
	_gen_shop_row(row)
	_open_shop()


func _open_shop() -> void:
	shop_open = true
	shop_panel.open(gem_count, player)


func _on_shop_continue() -> void:
	shop_open = false
	shop_panel.visible = false
	# Nudge player off the ledge so descent resumes cleanly
	player.velocity = Vector2(0, 60)


func _on_shop_buy(idx: int) -> void:
	var cost: int = ShopPanel.COSTS[idx]
	if gem_count < cost:
		return
	match ShopPanel.ITEMS[idx]:
		"firerate":
			player.fire_rate += 2.0
		"spread":
			player.spread += 1
		"health":
			player.hp = mini(player.hp + 2, player.max_hp)
		"shield":
			player.shield = true
	gem_count -= cost
	shop_panel.open(gem_count, player)  # refresh affordability
	_update_hud()


# --------------------------------------------------------------------- fx ---

func _spawn_muzzle() -> void:
	particles.append({"pos": player.position + Vector2(0, 26), "vel": Vector2(0, 120), "life": 0.12, "col": Color(1, 0.9, 0.4), "size": 6.0})


func _spawn_hit_fx(pos: Vector2) -> void:
	for i in 4:
		particles.append({"pos": pos, "vel": Vector2(rng.randf_range(-90, 90), rng.randf_range(-90, 90)), "life": 0.25, "col": Color(1, 0.8, 0.3), "size": 4.0})


func _spawn_break_fx(pos: Vector2, bt: int) -> void:
	var col := Color(0.5, 0.7, 0.5)
	if bt == B_HARD: col = Color(0.6, 0.62, 0.7)
	if bt == -1: col = Color(1.0, 0.4, 0.5)
	for i in 8:
		particles.append({"pos": pos, "vel": Vector2(rng.randf_range(-140, 140), rng.randf_range(-160, 60)), "life": 0.4, "col": col, "size": 5.0})


func _spawn_gem_pop(pos: Vector2) -> void:
	particles.append({"pos": pos, "vel": Vector2(0, -60), "life": 0.3, "col": Color(0.4, 1.0, 0.85), "size": 8.0})


func _update_particles(delta: float) -> void:
	var dead: Array[int] = []
	for i in particles.size():
		var p = particles[i]
		p.life -= delta
		p.pos += p.vel * delta
		particles[i] = p
		if p.life <= 0.0:
			dead.append(i)
	for i in range(dead.size() - 1, -1, -1):
		particles.remove_at(dead[i])


# -------------------------------------------------------------------- HUD ---

func _build_hud() -> void:
	hud = CanvasLayer.new()
	hud.layer = 10
	add_child(hud)

	var mk := func(text: String, pos: Vector2, size: int, col: Color) -> Label:
		var l := Label.new()
		l.text = text
		l.position = pos
		l.add_theme_font_size_override("font_size", size)
		l.add_theme_color_override("font_color", col)
		hud.add_child(l)
		return l

	_hud_depth = mk.call("0 m", Vector2(24, 16), 34, Color(0.9, 0.95, 1.0))
	_hud_gems = mk.call("Gems: 0", Vector2(24, 58), 26, Color(0.4, 1.0, 0.85))
	_hud_combo = mk.call("", Vector2(24, 92), 26, Color(1.0, 0.85, 0.3))
	_hud_hp = mk.call("HP: 3", Vector2(1120, 16), 30, Color(1.0, 0.45, 0.5))
	_hud_shield = mk.call("", Vector2(1120, 54), 22, Color(0.4, 0.8, 1.0))


func _update_hud() -> void:
	_hud_depth.text = "%d m" % int(depth_m())
	_hud_gems.text = "Gems: %d" % gem_count
	_hud_combo.text = ("Combo x%d" % combo) if combo > 1 else ""
	_hud_hp.text = "HP: %d" % maxi(player.hp, 0)
	_hud_shield.text = "SHIELD" if player.shield else ""


# ------------------------------------------------------------------ draw ---

func _draw() -> void:
	# Bullets
	for b in bullets:
		draw_circle(b.pos, 4, Color(1.0, 0.9, 0.4))
	# Enemies: red drifters with eyes
	for e in enemies:
		draw_circle(e.pos, 14, Color(0.9, 0.3, 0.4))
		draw_circle(e.pos + Vector2(-5, -3), 3, Color.WHITE)
		draw_circle(e.pos + Vector2(5, -3), 3, Color.WHITE)
	# Gems: teal diamonds
	for g in gems:
		var s := 7.0 + sin(g.t * 8.0) * 1.5
		draw_colored_polygon(PackedVector2Array([
			g.pos + Vector2(0, -s), g.pos + Vector2(s * 0.7, 0),
			g.pos + Vector2(0, s), g.pos + Vector2(-s * 0.7, 0)
		]), Color(0.35, 1.0, 0.85))
	# Particles
	for p in particles:
		draw_circle(p.pos, p.size * clampf(p.life * 4.0, 0.2, 1.0), p.col)

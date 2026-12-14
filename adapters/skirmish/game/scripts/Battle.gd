class_name Battle
extends RefCounted

# Pure logic model for a battle. No rendering here.

var map_id: String = "chapel"
var map_name: String = ""
var terrain: Array = []  # Array of Array of int (Terrain)
var units: Array = []    # Array of Unit
var turn: int = 1
var player_turn: bool = true
var over: bool = false
var victory: bool = false
var kills: int = 0
var log_lines: Array = []

var _next_id: int = 0

func setup(id: String) -> void:
	map_id = id
	var m: Dictionary = GameData.MAPS[id]
	map_name = m["name"]
	terrain.clear()
	for row in m["terrain"]:
		var r: Array = []
		for i in range(row.length()):
			r.append(GameData.terrain_from_char(row[i]))
		terrain.append(r)
	units.clear()
	_next_id = 0
	for p in m["players"]:
		var u := Unit.create(p["type"], Vector2i(p["x"], p["y"]), true, _next_id)
		_next_id += 1
		units.append(u)
	for e in m["enemies"]:
		var u := Unit.create(e["type"], Vector2i(e["x"], e["y"]), false, _next_id)
		_next_id += 1
		units.append(u)
	turn = 1
	player_turn = true
	over = false
	victory = false
	kills = 0
	log_lines.clear()
	add_log("The Watch holds. Turn 1.")

func add_log(s: String) -> void:
	log_lines.append(s)
	if log_lines.size() > 6:
		log_lines.pop_front()

func in_bounds(p: Vector2i) -> bool:
	return p.x >= 0 and p.y >= 0 and p.x < GameData.GRID_W and p.y < GameData.GRID_H

func terrain_at(p: Vector2i) -> int:
	if not in_bounds(p):
		return GameData.Terrain.WALL
	return terrain[p.y][p.x]

func is_walkable(p: Vector2i) -> bool:
	return in_bounds(p) and terrain_at(p) != GameData.Terrain.WALL

func unit_at(p: Vector2i) -> Unit:
	for u in units:
		if u.alive and u.grid_pos == p:
			return u
	return null

func players() -> Array:
	return units.filter(func(u): return u.is_player and u.alive)

func enemies() -> Array:
	return units.filter(func(u): return not u.is_player and u.alive)

func living_players() -> Array:
	return players()

func living_enemies() -> Array:
	return enemies()

# BFS reachable tiles for a unit (ignores occupied tiles as destinations).
func reachable(u: Unit) -> Array:
	var result: Array = []
	if not u.alive:
		return result
	var visited := {}
	var frontier: Array = [u.grid_pos]
	visited[u.grid_pos] = 0
	var dirs := [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]
	while not frontier.is_empty():
		var cur: Vector2i = frontier.pop_front()
		var d: int = visited[cur]
		if d >= u.move_range:
			continue
		for dir in dirs:
			var nxt: Vector2i = cur + dir
			if visited.has(nxt):
				continue
			if not is_walkable(nxt):
				continue
			var occ := unit_at(nxt)
			if occ != null:
				continue
			visited[nxt] = d + 1
			frontier.append(nxt)
	for p in visited.keys():
		if p != u.grid_pos:
			result.append(p)
	return result

# BFS path from start to goal (goal must be walkable & unoccupied or the unit's own tile).
func find_path(start: Vector2i, goal: Vector2i, ignore_units: bool = false) -> Array:
	if start == goal:
		return [start]
	var prev := {}
	var visited := {start: true}
	var frontier: Array = [start]
	var dirs := [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]
	while not frontier.is_empty():
		var cur: Vector2i = frontier.pop_front()
		if cur == goal:
			break
		for dir in dirs:
			var nxt: Vector2i = cur + dir
			if visited.has(nxt):
				continue
			if not is_walkable(nxt):
				continue
			if not ignore_units and nxt != goal and unit_at(nxt) != null:
				continue
			visited[nxt] = true
			prev[nxt] = cur
			frontier.append(nxt)
	if not prev.has(goal) and start != goal:
		return []
	var path: Array = [goal]
	var c: Vector2i = goal
	while c != start:
		c = prev[c]
		path.push_front(c)
	return path

func manhattan(a: Vector2i, b: Vector2i) -> int:
	return abs(a.x - b.x) + abs(a.y - b.y)

func has_los(a: Vector2i, b: Vector2i) -> bool:
	# Bresenham-ish line check for walls.
	var x0: int = a.x
	var y0: int = a.y
	var x1: int = b.x
	var y1: int = b.y
	var dx: int = abs(x1 - x0)
	var dy: int = abs(y1 - y0)
	var sx: int = 1 if x0 < x1 else -1
	var sy: int = 1 if y0 < y1 else -1
	var err: int = dx - dy
	var cx: int = x0
	var cy: int = y0
	while true:
		if Vector2i(cx, cy) != a and Vector2i(cx, cy) != b:
			if terrain_at(Vector2i(cx, cy)) == GameData.Terrain.WALL:
				return false
		if cx == x1 and cy == y1:
			break
		var e2: int = 2 * err
		if e2 > -dy:
			err -= dy
			cx += sx
		if e2 < dx:
			err += dx
			cy += sy
	return true

func can_attack_from(u: Unit, from: Vector2i, target: Unit) -> bool:
	if not target.alive or target.is_player == u.is_player:
		return false
	var d := manhattan(from, target.grid_pos)
	if d < 1 or d > u.attack_range:
		return false
	if u.attack_range > 1 and not has_los(from, target.grid_pos):
		return false
	return true

func attack_tiles(u: Unit, from: Vector2i) -> Array:
	var tiles: Array = []
	for t in units:
		if t.alive and t.is_player != u.is_player:
			if can_attack_from(u, from, t):
				tiles.append(t.grid_pos)
	return tiles

# Returns list of {unit, dmg} affected by an attack from attacker at from onto target.
func resolve_attack(attacker: Unit, target: Unit) -> Array:
	var results: Array = []
	var dmg := attacker.damage
	if terrain_at(target.grid_pos) == GameData.Terrain.COVER:
		dmg = int(ceil(dmg / 2.0))
	results.append({"unit": target, "dmg": dmg})
	if attacker.splash:
		for u in units:
			if u.alive and u != target and u.is_player != attacker.is_player:
				if manhattan(u.grid_pos, target.grid_pos) == 1:
					var sd := int(ceil(attacker.damage / 2.0))
					if terrain_at(u.grid_pos) == GameData.Terrain.COVER:
						sd = int(ceil(sd / 2.0))
					results.append({"unit": u, "dmg": sd})
	return results

func apply_damage(u: Unit, dmg: int) -> bool:
	if not u.alive:
		return false
	u.hp -= dmg
	if u.hp <= 0:
		u.hp = 0
		u.alive = false
		if not u.is_player:
			kills += 1
		return true
	return false

func check_end() -> void:
	if over:
		return
	if living_enemies().is_empty():
		over = true
		victory = true
	elif living_players().is_empty():
		over = true
		victory = false

func end_player_turn() -> void:
	if over:
		return
	player_turn = false
	for u in units:
		if u.alive and not u.is_player:
			u.reset_turn()

func begin_player_turn() -> void:
	turn += 1
	player_turn = true
	for u in units:
		if u.alive and u.is_player:
			u.reset_turn()
	add_log("Turn %d — the Watch acts." % turn)

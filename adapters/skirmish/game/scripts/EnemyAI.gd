class_name EnemyAI
extends RefCounted

# Deterministic enemy AI. Returns a list of action dictionaries for the view to animate.
# Each action: {type:"move", unit, from, to} or {type:"attack", unit, target, results}

static func plan_turn(battle: Battle) -> Array:
	var actions: Array = []
	var enemy_list := battle.enemies()
	# Fixed order by spawn id.
	enemy_list.sort_custom(func(a, b): return a.id < b.id)
	for e in enemy_list:
		if not e.alive:
			continue
		if battle.over:
			break
		# 1) If a player is already in range, attack the lowest-HP one.
		var in_range := _targets_in_range(battle, e, e.grid_pos)
		if not in_range.is_empty():
			var tgt := _lowest_hp(in_range)
			actions.append(_make_attack(battle, e, tgt))
			continue
		# 2) Otherwise move toward nearest player, then attack if possible.
		var best: Variant = _best_move(battle, e)
		if best != null:
			var from: Vector2i = e.grid_pos
			e.grid_pos = best["pos"]
			actions.append({"type": "move", "unit": e, "from": from, "to": best["pos"]})
			var after := _targets_in_range(battle, e, e.grid_pos)
			if not after.is_empty():
				var tgt2 := _lowest_hp(after)
				actions.append(_make_attack(battle, e, tgt2))
		if battle.over:
			break
	return actions

static func _targets_in_range(battle: Battle, e: Unit, from: Vector2i) -> Array:
	var out: Array = []
	for p in battle.players():
		if battle.can_attack_from(e, from, p):
			out.append(p)
	return out

static func _lowest_hp(list: Array) -> Unit:
	var best: Unit = list[0]
	for u in list:
		if u.hp < best.hp or (u.hp == best.hp and u.id < best.id):
			best = u
	return best

static func _make_attack(battle: Battle, e: Unit, tgt: Unit) -> Dictionary:
	var results := battle.resolve_attack(e, tgt)
	for r in results:
		battle.apply_damage(r["unit"], r["dmg"])
	battle.check_end()
	return {"type": "attack", "unit": e, "target": tgt, "results": results}

# Choose the reachable tile that minimizes distance to nearest player,
# preferring tiles from which an attack is possible, then lower hazard risk.
static func _best_move(battle: Battle, e: Unit) -> Variant:
	var reach: Array = battle.reachable(e)
	var candidates: Array = [e.grid_pos]
	candidates.append_array(reach)
	var players: Array = battle.players()
	if players.is_empty():
		return null
	var best_pos: Vector2i = e.grid_pos
	var best_score: int = 999999
	for pos in candidates:
		var nearest: int = 999
		for p in players:
			var d: int = battle.manhattan(pos, p.grid_pos)
			if d < nearest:
				nearest = d
		var score: int = nearest * 10
		# Bonus if we can attack from here.
		var can_hit := false
		for p in players:
			if battle.can_attack_from(e, pos, p):
				can_hit = true
				break
		if can_hit:
			score -= 100
		# Avoid hazards unless it helps.
		if battle.terrain_at(pos) == GameData.Terrain.HAZARD:
			score += 5
		# Prefer not to stand on the same tile (already excluded).
		if score < best_score:
			best_score = score
			best_pos = pos
	if best_pos == e.grid_pos:
		return null
	return {"pos": best_pos}

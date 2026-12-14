class_name Unit
extends RefCounted

var id: int = 0
var type: String = "cultist"
var is_player: bool = false
var hp: int = 3
var max_hp: int = 3
var move_range: int = 3
var attack_range: int = 1
var damage: int = 2
var grid_pos: Vector2i = Vector2i.ZERO
var has_moved: bool = false
var has_attacked: bool = false
var alive: bool = true
var display_name: String = ""
var color: Color = Color.WHITE
var glyph: String = "?"
var splash: bool = false

static func create(archetype: String, pos: Vector2i, player: bool, uid: int) -> Unit:
	var u := Unit.new()
	var a: Dictionary = GameData.ARCHETYPES[archetype]
	u.id = uid
	u.type = archetype
	u.is_player = player
	u.max_hp = a["hp"]
	u.hp = a["hp"]
	u.move_range = a["move"]
	u.attack_range = a["range"]
	u.damage = a["dmg"]
	u.grid_pos = pos
	u.display_name = a["name"]
	u.color = a["color"]
	u.glyph = a["glyph"]
	u.splash = archetype == "pyromancer"
	return u

func can_act() -> bool:
	return alive and (not has_moved or not has_attacked)

func reset_turn() -> void:
	has_moved = false
	has_attacked = false

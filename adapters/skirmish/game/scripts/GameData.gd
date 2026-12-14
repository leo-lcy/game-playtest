class_name GameData
extends RefCounted

# ---- Palette ----
const COL_BG := Color(0.043, 0.043, 0.055)
const COL_PANEL := Color(0.086, 0.086, 0.106)
const COL_PANEL_LIGHT := Color(0.13, 0.13, 0.16)
const COL_BONE := Color(0.85, 0.82, 0.72)
const COL_BONE_DIM := Color(0.55, 0.53, 0.47)
const COL_BLOOD := Color(0.72, 0.20, 0.23)
const COL_BLOOD_DARK := Color(0.42, 0.11, 0.13)
const COL_GOLD := Color(0.78, 0.66, 0.36)
const COL_STEEL := Color(0.42, 0.50, 0.58)
const COL_MOVE := Color(0.30, 0.55, 0.85, 0.42)
const COL_ATTACK := Color(0.85, 0.22, 0.24, 0.45)
const COL_HAZARD := Color(0.85, 0.48, 0.12, 0.55)
const COL_COVER := Color(0.35, 0.62, 0.42, 0.55)

const TILE := 64
const GRID_W := 12
const GRID_H := 8
const BOARD_X := 256
const BOARD_Y := 96

# ---- Terrain ----
enum Terrain { FLOOR, WALL, HAZARD, COVER }

# ---- Unit archetypes ----
const ARCHETYPES := {
	"warden": {
		"name": "Warden", "hp": 6, "move": 3, "range": 1, "dmg": 3,
		"color": Color(0.55, 0.62, 0.72), "glyph": "W",
		"desc": "Shield of the Watch. Heavy, close, unyielding.",
	},
	"ranger": {
		"name": "Ranger", "hp": 4, "move": 4, "range": 3, "dmg": 2,
		"color": Color(0.45, 0.68, 0.45), "glyph": "R",
		"desc": "Long sight, swift feet. Strikes before they close.",
	},
	"pyromancer": {
		"name": "Pyromancer", "hp": 3, "move": 2, "range": 2, "dmg": 4,
		"color": Color(0.85, 0.45, 0.20), "glyph": "P",
		"desc": "Frail, but fire splashes to adjacent foes.",
	},
	"cultist": {
		"name": "Cultist", "hp": 3, "move": 3, "range": 1, "dmg": 2,
		"color": Color(0.62, 0.22, 0.26), "glyph": "C",
		"desc": "Fanatic of the Hollow Choir.",
	},
}

# ---- Maps ----
# Terrain rows are strings: '.' floor, '#' wall, '~' hazard, '=' cover
const MAPS := {
	"chapel": {
		"name": "The Ruined Chapel",
		"briefing": "The Hollow Choir has breached the nave. Hold the chokepoint at the altar and cut them down before they reach the reliquary. Four of them. Three of us. The stone will do the rest.",
		"terrain": [
			"............",
			"..#......#..",
			"..#......#..",
			".....##.....",
			".....##.....",
			"..#......#..",
			"..#......#..",
			"............",
		],
		"players": [
			{"type": "warden", "x": 1, "y": 3},
			{"type": "ranger", "x": 1, "y": 4},
			{"type": "pyromancer", "x": 0, "y": 3},
		],
		"enemies": [
			{"type": "cultist", "x": 10, "y": 2},
			{"type": "cultist", "x": 10, "y": 5},
			{"type": "cultist", "x": 11, "y": 3},
			{"type": "cultist", "x": 11, "y": 4},
		],
	},
	"courtyard": {
		"name": "The Ashen Courtyard",
		"briefing": "Open ground. No walls to hide behind, only the burning braziers and the old well. Six cultists fan out across the yard. Do not let them surround you — the fire does not care whose side you are on.",
		"terrain": [
			"............",
			"..~......~..",
			"............",
			"....====....",
			"....====....",
			"............",
			"..~......~..",
			"............",
		],
		"players": [
			{"type": "warden", "x": 1, "y": 3},
			{"type": "ranger", "x": 1, "y": 4},
			{"type": "pyromancer", "x": 0, "y": 4},
		],
		"enemies": [
			{"type": "cultist", "x": 10, "y": 1},
			{"type": "cultist", "x": 10, "y": 6},
			{"type": "cultist", "x": 11, "y": 2},
			{"type": "cultist", "x": 11, "y": 5},
			{"type": "cultist", "x": 9, "y": 3},
			{"type": "cultist", "x": 9, "y": 4},
		],
	},
	"crypt": {
		"name": "The Sunken Crypt",
		"briefing": "Narrow corridors and broken sarcophagi. The dead do not rest here, and the Choir has come to wake them. Use the cover of the tombs — the Ranger's arrows will win this fight, if she lives long enough to loose them.",
		"terrain": [
			"............",
			"..##....##..",
			"..##....##..",
			"....==......",
			"......==....",
			"..##....##..",
			"..##....##..",
			"............",
		],
		"players": [
			{"type": "warden", "x": 1, "y": 3},
			{"type": "ranger", "x": 1, "y": 4},
			{"type": "pyromancer", "x": 0, "y": 3},
		],
		"enemies": [
			{"type": "cultist", "x": 10, "y": 2},
			{"type": "cultist", "x": 10, "y": 5},
			{"type": "cultist", "x": 11, "y": 3},
			{"type": "cultist", "x": 11, "y": 4},
			{"type": "cultist", "x": 9, "y": 1},
			{"type": "cultist", "x": 9, "y": 6},
		],
	},
}

const MAP_ORDER := ["chapel", "courtyard", "crypt"]

static func terrain_from_char(c: String) -> int:
	match c:
		"#": return Terrain.WALL
		"~": return Terrain.HAZARD
		"=": return Terrain.COVER
		_: return Terrain.FLOOR

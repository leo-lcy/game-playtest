extends Node
## SceneManager: owns Title / Game / GameOver screens.
## Supports --scenario <id> to skip menus and jump into a deterministic state.

const TitleScreen := preload("res://scripts/TitleScreen.gd")
const Game := preload("res://scripts/Game.gd")
const GameOverScreen := preload("res://scripts/GameOverScreen.gd")

var current: Node = null
var high_score: int = 0

const SAVE_PATH := "user://dig_descent_save.cfg"


var jev_bridge: JavaScriptObject
var final_stats := {}

func _ready() -> void:
	if OS.has_feature("web"):
		process_mode = Node.PROCESS_MODE_ALWAYS
		get_tree().paused = true
		set_physics_process(true)
	else:
		set_physics_process(false)
	if OS.has_feature("web"):
		jev_bridge = JavaScriptBridge.create_callback(_jev_command)
		JavaScriptBridge.get_interface("window").submissionCommand = jev_bridge
	_load_high_score()
	var scenario := _get_scenario_arg()
	if scenario == "":
		show_title()
	else:
		start_game(scenario)


func _get_scenario_arg() -> String:
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == "--scenario" and i + 1 < args.size():
			return args[i + 1]
	return ""


func _load_high_score() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		high_score = int(cfg.get_value("scores", "high_score", 0))


func save_high_score(score: int) -> void:
	if score > high_score:
		high_score = score
		var cfg := ConfigFile.new()
		cfg.set_value("scores", "high_score", high_score)
		cfg.save(SAVE_PATH)


func _swap(node: Node) -> void:
	if current != null:
		remove_child(current)
		current.queue_free()
	current = node
	node.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(node)


func show_title() -> void:
	var t := Control.new()
	t.set_script(TitleScreen)
	t.start_requested.connect(_on_title_start)
	_swap(t)
	t.refresh(high_score)


func _on_title_start() -> void:
	start_game("")


func start_game(scenario: String) -> void:
	var g := Node2D.new()
	g.set_script(Game)
	g.game_over.connect(_on_game_over)
	_swap(g)
	g.setup(scenario)


func _on_game_over(stats: Dictionary) -> void:
	final_stats = stats.duplicate()
	save_high_score(int(stats.get("depth", 0)))
	var o := Control.new()
	o.set_script(GameOverScreen)
	o.retry_requested.connect(_on_retry)
	_swap(o)
	o.show_stats(stats, high_score)


func _on_retry() -> void:
	show_title()

func _jev_command(args: Array) -> void:
	var phase := "menu"
	if current.get_script() == Game:
		phase = "shop" if current.shop_open else "descent"
	if phase == "menu" and args[0] == "start":
		start_game("")
		phase = "descent"
	for action in ["move_left", "move_right", "fire"]:
		if args[0] == "release":
			Input.action_release(action)
		elif args[0] == "act" and phase == "descent":
			if str(args[1]).split(",").has(action):
				Input.action_press(action)
			else:
				Input.action_release(action)
	if args[0] == "advance" and phase == "descent" and get_tree().paused:
		ticks = 2
		get_tree().paused = false
	var snapshot := {"phase": phase, "paused": get_tree().paused}
	if current.get_script() == GameOverScreen:
		snapshot["hp"] = 0
		snapshot["depth"] = final_stats.get("depth", 0)
		snapshot["gems"] = final_stats.get("gems", 0)
	if phase == "descent":
		snapshot["depth"] = int(current.depth_m())
		snapshot["hp"] = current.player.hp
		snapshot["gems"] = current.gem_count
		snapshot["x"] = current.player.position.x
		snapshot["firing"] = Input.is_action_pressed("fire")
	JavaScriptBridge.get_interface("window").submissionSnapshot = JSON.stringify(snapshot)

# The root stays active so it can count physics ticks while gameplay is paused.
var ticks := 0

func _physics_process(_delta: float) -> void:
	if ticks > 0:
		ticks -= 1
	elif not get_tree().paused:
		get_tree().paused = true

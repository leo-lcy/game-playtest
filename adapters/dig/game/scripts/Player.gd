extends CharacterBody2D
## The diver: falls continuously, steers with A/D, fires downward with
## SPACE / mouse click. Downward shots give upward recoil (the "jump").

signal fired(dir: Vector2)
signal landed

const GRAVITY := 900.0
const TERMINAL_FALL := 520.0
const AIR_SPEED := 220.0
const RECOIL := 140.0
const SIZE := Vector2(22, 30)

var fire_rate := 8.0        # shots per second
var spread := 0             # extra angled bullets per side
var hp := 3
var max_hp := 5
var shield := false
var alive := true
var on_ground := false

var _fire_cooldown := 0.0
var _invuln := 0.0
var _game: Node2D


func setup(game: Node2D) -> void:
	_game = game


func _physics_process(delta: float) -> void:
	if not alive:
		return

	_fire_cooldown = maxf(0.0, _fire_cooldown - delta)
	_invuln = maxf(0.0, _invuln - delta)

	# Horizontal air control
	var dir := Input.get_axis("move_left", "move_right")
	velocity.x = move_toward(velocity.x, dir * AIR_SPEED, 1400.0 * delta)

	# Gravity with terminal velocity
	velocity.y = minf(velocity.y + GRAVITY * delta, TERMINAL_FALL)

	# Fire input
	if Input.is_action_pressed("fire"):
		try_fire()

	var was_air := not on_ground
	var collided := move_and_slide()
	on_ground = is_on_floor()
	if on_ground and was_air:
		landed.emit()
	if collided:
		_check_touch_damage()

	# Fell handled by game (depth), crushed at top handled by game.


func try_fire() -> void:
	if _fire_cooldown > 0.0 or not alive:
		return
	_fire_cooldown = 1.0 / fire_rate
	# Recoil: upward impulse, never reverses into upward flight beyond slight hop
	velocity.y = maxf(velocity.y - RECOIL, -60.0)
	fired.emit(Vector2.DOWN)
	# Extra spread shots (angled slightly outward)
	for i in spread:
		var a := 0.22 * float(i + 1)
		fired.emit(Vector2(-sin(a), cos(a)).normalized())
		fired.emit(Vector2(sin(a), cos(a)).normalized())


func take_damage(amount: int) -> bool:
	## Returns true if damage was actually applied.
	if _invuln > 0.0 or not alive:
		return false
	if shield:
		shield = false
		_invuln = 1.0
		return true
	hp -= amount
	_invuln = 1.0
	if hp <= 0:
		alive = false
	return true


func _check_touch_damage() -> void:
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var col := c.get_collider()
		if col != null and col.has_meta("hazard") and col.get_meta("hazard"):
			_game.hurt_player(1, "spike")


func grant_invulnerability(duration: float) -> void:
	_invuln = maxf(_invuln, duration)


func is_invulnerable() -> bool:
	return _invuln > 0.0


func _draw() -> void:
	# Body: diver with helmet
	var flash := _invuln > 0.0 and int(_invuln * 12.0) % 2 == 0
	var body_col := Color(0.95, 0.55, 0.2) if not flash else Color(1, 1, 1, 0.6)
	# suit
	draw_rect(Rect2(-SIZE.x / 2, -SIZE.y / 2 + 8, SIZE.x, SIZE.y - 8), body_col)
	# helmet
	draw_circle(Vector2(0, -SIZE.y / 2 + 8), 9, Color(0.85, 0.9, 0.95) if not flash else Color(1, 1, 1, 0.6))
	# visor
	draw_circle(Vector2(0, -SIZE.y / 2 + 9), 5, Color(0.2, 0.9, 1.0))
	# gun barrel pointing down
	draw_rect(Rect2(-3, SIZE.y / 2 - 2, 6, 10), Color(0.3, 0.32, 0.38))
	# shield ring
	if shield:
		draw_arc(Vector2.ZERO, 24, 0, TAU, 24, Color(0.4, 0.8, 1.0, 0.8), 2.5)

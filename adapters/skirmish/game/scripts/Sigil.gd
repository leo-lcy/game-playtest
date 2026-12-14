class_name Sigil
extends Control

# Decorative background sigil for the title screen.

var t: float = 0.0

func _ready() -> void:
	set_process(true)

func _process(delta: float) -> void:
	t += delta
	queue_redraw()

func _draw() -> void:
	var c := Vector2(640, 360)
	var pulse := 0.5 + 0.5 * sin(t * 0.8)
	# Outer rings
	for i in range(3):
		var r := 260.0 + i * 40.0
		var a := 0.05 + 0.03 * pulse
		draw_arc(c, r, 0, TAU, 96, Color(0.72, 0.20, 0.23, a), 2.0)
	# Rotating spokes
	var n := 8
	for i in range(n):
		var ang := t * 0.15 + i * TAU / n
		var p1 := c + Vector2(cos(ang), sin(ang)) * 120
		var p2 := c + Vector2(cos(ang), sin(ang)) * 300
		draw_line(p1, p2, Color(0.72, 0.20, 0.23, 0.06), 1.5)
	# Central diamond
	var s := 90.0
	var pts := PackedVector2Array([
		c + Vector2(0, -s), c + Vector2(s, 0), c + Vector2(0, s), c + Vector2(-s, 0)
	])
	draw_colored_polygon(pts, Color(0.10, 0.10, 0.13, 0.6))
	draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), Color(0.72, 0.20, 0.23, 0.25), 2.0)
	# Cross
	draw_line(c + Vector2(0, -70), c + Vector2(0, 70), Color(0.78, 0.66, 0.36, 0.18), 3.0)
	draw_line(c + Vector2(-50, -20), c + Vector2(50, -20), Color(0.78, 0.66, 0.36, 0.18), 3.0)

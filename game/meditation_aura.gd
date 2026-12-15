extends Node2D

enum Style { ORBITS, RISING_SPIRAL }

const STAGE_COLORS := [
	[Color("e8edf2"), Color("fff9ed")],
	[Color("5ed786"), Color("a7f078")],
	[Color("f5ba42"), Color("ffdd8a")],
	[Color("9371ff"), Color("e6cdff")],
	[Color("55e4f2"), Color("fff3bc")],
]
const TRAIL_STEPS := 16

var back
var rear := false
var phase := 0.0
var style := Style.ORBITS
var stream_colors: Array = STAGE_COLORS[0]

static func colors_for_realm(realm: int) -> Array:
	return STAGE_COLORS[clampi(realm, 0, STAGE_COLORS.size() - 1)]

func animate(active: bool, time: float, sprite_scale: Vector2, variant: int, realm: int) -> void:
	var colors := colors_for_realm(realm)
	set_frame(active, time, sprite_scale, variant, colors)
	if back != null:
		back.set_frame(active, time, sprite_scale, variant, colors)

func set_frame(active: bool, time: float, sprite_scale: Vector2, variant: int, colors: Array) -> void:
	visible = active
	if not active:
		return
	scale = Vector2.ONE / sprite_scale
	phase = time
	style = variant
	stream_colors = colors
	queue_redraw()

func _draw() -> void:
	if style == Style.RISING_SPIRAL:
		draw_spirals()
	else:
		draw_orbits()

func draw_orbits() -> void:
	for index in 2:
		var color: Color = stream_colors[index]
		var direction := 1.0 if index == 0 else -1.0
		var heading := phase * direction * (2.35 - index * 0.50) + index * PI
		var radius := 0.94 - index * 0.24
		var center := Vector2(0, -0.29 - index * 0.29)
		for step in TRAIL_STEPS:
			var age := float(step) / TRAIL_STEPS
			var a := heading - direction * age * 2.45
			var b := a - direction * 2.45 / TRAIL_STEPS
			if (sin((a + b) * 0.5) < 0.0) != rear:
				continue
			var start := center + Vector2(cos(a) * radius, sin(a) * 0.24)
			var finish := center + Vector2(cos(b) * radius, sin(b) * 0.24)
			draw_stream(start, finish, color, pow(1.0 - age, 1.6))
		if (sin(heading) < 0.0) == rear:
			draw_spark(center + Vector2(cos(heading) * radius, sin(heading) * 0.24), color, 1.0)

func draw_spirals() -> void:
	for index in 2:
		var color: Color = stream_colors[index]
		var height := fposmod(phase * 0.46 + index * 0.5, 1.0)
		var turn := phase * 1.45 + index * PI
		for step in TRAIL_STEPS:
			var age := float(step) / TRAIL_STEPS
			var a := height - age * 0.53
			var b := a - 0.53 / TRAIL_STEPS
			if b < 0.0 or (sin(turn + (a + b) * 0.5 * TAU * 1.45) < 0.0) != rear:
				continue
			var fade := smoothstep(0.0, 0.16, a) * (1.0 - smoothstep(0.78, 1.0, a))
			draw_stream(spiral_point(a, turn), spiral_point(b, turn), color, (1.0 - age) * fade)
		if (sin(turn + height * TAU * 1.45) < 0.0) == rear:
			var fade := smoothstep(0.0, 0.16, height) * (1.0 - smoothstep(0.78, 1.0, height))
			draw_spark(spiral_point(height, turn), color, fade)

func spiral_point(height: float, turn: float) -> Vector2:
	var angle := turn + height * TAU * 1.45
	var radius := lerpf(1.03, 0.51, height)
	return Vector2(cos(angle) * radius, -0.13 - height * 1.42 + sin(angle) * radius * 0.21)

func draw_stream(from: Vector2, to: Vector2, color: Color, strength: float) -> void:
	draw_line(from, to, Color(color, strength * 0.22), 0.13, true)
	draw_line(from, to, Color(color.lightened(0.35), strength * 0.94), 0.039 + strength * 0.024, true)

func draw_spark(point: Vector2, color: Color, strength: float) -> void:
	draw_circle(point, 0.105, Color(color, strength * 0.24), true, -1.0, true)
	draw_circle(point, 0.047, Color(color.lightened(0.66), strength), true, -1.0, true)

extends Node2D

const Town = preload("res://region17_town.gd")
const FOUNDATION := Color("55544b")
const TIMBER := Color("645142")
const PLANK := Color("917557")
const RIDGE := Color("405056")
const HEIGHT := 1.55

var start: Vector2
var finish: Vector2
var gate_width := 0.0
var gate := false

func _init(from: Vector2, to: Vector2, origin: Vector2, opening := false) -> void:
	gate = opening
	if gate:
		position = from + Vector2(0, 0.5) - origin
		gate_width = to.x - from.x
	else:
		var anchor := Vector2((from.x + to.x) * 0.5, maxf(from.y, to.y) + Town.WALL_THICKNESS * 0.5)
		position = anchor - origin
		start = from - anchor
		finish = to - anchor

func _draw() -> void:
	if gate:
		draw_gate()
		return
	var travel := finish - start
	var direction := travel.normalized()
	var side := direction.orthogonal() * (Town.WALL_THICKNESS * 0.5)
	if side.y < 0.0:
		side = -side
	var rise := Vector2(0.0, -HEIGHT)
	var a := start - direction * 0.05
	var b := finish + direction * 0.05
	var front_a := a + side
	var front_b := b + side
	if absf(travel.x) > 0.02:
		quad(front_a, front_b, front_b + rise, front_a + rise, PLANK)
		quad(front_a, front_b, front_b + Vector2(0, -0.34), front_a + Vector2(0, -0.34), FOUNDATION)
		var planks := maxi(1, roundi(travel.length() / 0.48))
		for index in planks + 1:
			var joint := front_a.lerp(front_b, float(index) / planks)
			draw_line(joint + Vector2(0, -0.32), joint + rise, TIMBER, 0.065)
	if absf(travel.y) > 0.02:
		var south := b if travel.y > 0 else a
		quad(south - side, south + side, south + side + rise, south - side + rise, TIMBER)
	quad(a + side + rise, b + side + rise, b - side + rise, a - side + rise, RIDGE)
	draw_line(front_a + rise, front_b + rise, RIDGE.darkened(0.27), 0.095)
	draw_line(a + rise, b + rise, RIDGE.lightened(0.32), 0.09, true)

func quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([a, b, c, d]), color)

func draw_gate() -> void:
	for x in [-0.38, gate_width]:
		draw_rect(Rect2(x - 0.12, -3.50, 0.62, 3.50), FOUNDATION)
		draw_rect(Rect2(x, -3.50, 0.38, 3.14), TIMBER.darkened(0.18))
	draw_rect(Rect2(-0.49, -3.75, gate_width + 0.98, 0.45), TIMBER)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-0.92, -3.69), Vector2(-0.42, -4.06), Vector2(0.22, -4.94),
		Vector2(gate_width - 0.22, -4.94), Vector2(gate_width + 0.42, -4.06),
		Vector2(gate_width + 0.92, -3.69),
	]), RIDGE)
	draw_line(Vector2(0.22, -4.94), Vector2(gate_width - 0.22, -4.94), RIDGE.lightened(0.28), 0.15)
	for x in range(1, int(gate_width) + 1):
		draw_line(Vector2(x - 0.4, -4.84), Vector2(x - 0.55, -3.75), RIDGE.darkened(0.21), 0.08)
	draw_rect(Rect2(gate_width * 0.5 - 0.77, -3.71, 1.54, 0.47), TIMBER.darkened(0.36))
	draw_line(Vector2(gate_width * 0.5 - 0.41, -3.48), Vector2(gate_width * 0.5 + 0.41, -3.48), Color("c6a066"), 0.11)

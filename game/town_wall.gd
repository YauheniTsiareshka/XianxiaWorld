extends Node2D

const FOUNDATION := Color("55544b")
const TIMBER := Color("645142")
const PLANK := Color("917557")
const RIDGE := Color("405056")

var span: Vector2
var gate := false

func _init(bounds: Rect2, origin: Vector2, opening := false) -> void:
	span = bounds.size
	position = Vector2(bounds.position.x, bounds.end.y) - origin
	gate = opening

func _draw() -> void:
	if gate:
		draw_gate()
		return
	var height := 1.55
	draw_rect(Rect2(0, -span.y - height, span.x, span.y + height), FOUNDATION)
	draw_rect(Rect2(0, -span.y - height, span.x, height), TIMBER)
	if span.x > span.y:
		for i in ceili(span.x / 0.48):
			var x := i * 0.48
			var width := minf(0.39, span.x - x)
			var shade := PLANK.lightened(float((i * 13) % 7) * 0.023)
			draw_rect(Rect2(x, -span.y - 1.36, width, 1.30), shade)
		draw_rect(Rect2(0, -span.y - height, span.x, 0.24), RIDGE)
		draw_line(Vector2(0, -span.y - 0.19), Vector2(span.x, -span.y - 0.19), TIMBER.darkened(0.20), 0.16)
		for i in ceili(span.x / 0.95):
			var x := i * 0.95
			var shade := FOUNDATION.lightened(0.06 + float((i * 7) % 5) * 0.022)
			draw_rect(Rect2(x + 0.04, -0.65, minf(0.86, span.x - x - 0.04), 0.56), shade)
	else:
		draw_rect(Rect2(0, -span.y - height, 0.25, span.y + height), RIDGE)
		draw_rect(Rect2(span.x - 0.18, -span.y - height, 0.18, span.y + height), TIMBER.darkened(0.20))

func draw_gate() -> void:
	for x in [-0.38, span.x]:
		draw_rect(Rect2(x - 0.12, -3.50, 0.62, 3.50), FOUNDATION)
		draw_rect(Rect2(x, -3.50, 0.38, 3.14), TIMBER.darkened(0.18))
	draw_rect(Rect2(-0.49, -3.75, span.x + 0.98, 0.45), TIMBER)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-0.92, -3.69), Vector2(-0.42, -4.06), Vector2(0.22, -4.94),
		Vector2(span.x - 0.22, -4.94), Vector2(span.x + 0.42, -4.06),
		Vector2(span.x + 0.92, -3.69),
	]), RIDGE)
	draw_line(Vector2(0.22, -4.94), Vector2(span.x - 0.22, -4.94), RIDGE.lightened(0.28), 0.15)
	for x in range(1, int(span.x) + 1):
		draw_line(Vector2(x - 0.4, -4.84), Vector2(x - 0.55, -3.75), RIDGE.darkened(0.21), 0.08)
	draw_rect(Rect2(span.x * 0.5 - 0.77, -3.71, 1.54, 0.47), TIMBER.darkened(0.36))
	draw_line(Vector2(span.x * 0.5 - 0.41, -3.48), Vector2(span.x * 0.5 + 0.41, -3.48), Color("c6a066"), 0.11)

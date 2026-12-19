extends RefCounted

const Art = preload("res://raster_art.gd")
const SHEET := "res://art/mine-entrance.png"
const WIDTH := 7.5
const ANCHOR := Vector2(0.5, 0.81)
static var layers: Array[AtlasTexture] = []

# All three layers share one canvas. The interaction point stays on the threshold.
static func draw(canvas: CanvasItem, at: Vector2, ore: Color, available: bool, scale := 1.0) -> void:
	if layers.is_empty():
		layers = Art.grid_frames(SHEET, 3, 1, false)
	if layers.size() != 3:
		return
	var size := layers[0].get_size() * (WIDTH * scale / layers[0].get_width())
	var rect := Rect2(at - size * ANCHOR, size)
	canvas.draw_texture_rect(layers[0], rect, false)
	if available:
		canvas.draw_texture_rect(layers[1], rect, false)
		# Preserve the bright glints on the ore without tinting timber or stone.
		var highlight := ore.lightened(0.09) * 1.32
		highlight.a = 1.0
		canvas.draw_texture_rect(layers[2], rect, false, highlight)

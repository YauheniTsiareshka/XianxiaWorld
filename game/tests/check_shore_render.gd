extends SceneTree

const Scene = preload("res://main.tscn")
const Tiles = preload("res://terrain_tiles.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if DisplayServer.get_name() == "headless":
		fail("The shoreline pixel check requires an active renderer.")
		return
	root.size = Vector2i(1040, 790)
	var view := Scene.instantiate()
	view.persistence_enabled = false
	view.show_title_menu = false
	root.add_child(view)
	await process_frame
	var detail = view.terrain_view
	view.set_physics_process(false)
	detail.set_physics_process(false)
	var daylight_time: float = detail.simulation.elapsed
	var center: Vector2 = detail.center
	var scale: float = detail.display_tile()
	var worst_row := 0
	# Align repeated atlas boundaries to pixel centers on both sides of the starting view.
	for offset in [-0.5, 0.0, 0.5]:
		detail.center = center + Vector2(0, offset / scale)
		detail.rebuild()
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		worst_row = maxi(worst_row, count_row_artifacts(image, detail))
	if worst_row > 4:
		fail("A repeating shoreline row contained %d isolated color spikes." % worst_row)
		return
	# This point lies on the outer shoal half a meter below the tile's top edge.
	detail.center = Vector2(24657.0, 85683.5)
	detail.rebuild()
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var middle: Vector2i = Vector2i(detail.area.get_rect().get_center())
	var radius := roundi(scale * 0.4)
	var left := image.get_pixel(middle.x - radius, middle.y)
	var right := image.get_pixel(middle.x + radius, middle.y)
	var largest_step := 0.0
	var previous := left
	for x in range(middle.x - radius + 1, middle.x + radius + 1):
		var pixel := image.get_pixel(x, middle.y)
		largest_step = maxf(largest_step, rgb_distance(previous, pixel))
		previous = pixel
	if rgb_distance(left, right) < 0.2 or largest_step > 0.22:
		fail("The outer shoal must blend distinct water colors; largest pixel step: %.3f." % largest_step)
		return
	detail.simulation.elapsed = 22.0 * detail.simulation.SECONDS_PER_DAY / 24.0
	detail.rebuild()
	await RenderingServer.frame_post_draw
	var night := root.get_texture().get_image()
	var tint: Color = detail.area.modulate
	for x in range(middle.x - radius, middle.x + radius + 1):
		var daylight := image.get_pixel(x, middle.y)
		if rgb_distance(night.get_pixel(x, middle.y), daylight * tint) > 0.025:
			fail("The transition shader and the surrounding tiles must receive the same night tint.")
			return
	detail.simulation.elapsed = daylight_time
	detail.center = Vector2(24735.5, 85302.5)
	detail.scenery.hide()
	detail.features.hide()
	detail.rebuild()
	await RenderingServer.frame_post_draw
	var stream := root.get_texture().get_image()
	var bank_offset := roundi(scale * 7.0)
	var stream_color := stream.get_pixelv(middle)
	var left_bank := stream.get_pixel(middle.x - bank_offset, middle.y)
	var right_bank := stream.get_pixel(middle.x + bank_offset, middle.y)
	if rgb_distance(stream_color, left_bank) < 0.16 or rgb_distance(stream_color, right_bank) < 0.16:
		fail("The river must render a distinct water channel between two banks.")
		return
	var stream_step := 0.0
	# Sample across integer tile edges, where an unblended water-to-bank jump would appear.
	for world_x in range(ceilf(detail.center.x - 7.0), ceilf(detail.center.x + 7.0)):
		var x := middle.x + roundi((world_x - detail.center.x) * scale)
		var left_pixel := stream.get_pixel(x - 1, middle.y)
		var right_pixel := stream.get_pixel(x, middle.y)
		stream_step = maxf(stream_step, rgb_distance(left_pixel, right_pixel))
	if stream_step > 0.20:
		fail("River bank transitions must blend between tiles; largest seam color step: %.3f." % stream_step)
		return
	print("PASS: coast atlas seams, night tint, shoal and river bank gradients; max pixel steps %.3f / %.3f" % [largest_step, stream_step])
	quit()

func count_row_artifacts(image: Image, detail: Control) -> int:
	var scale: float = detail.display_tile()
	var area: Rect2 = detail.area.get_rect()
	var top: float = detail.center.y - area.size.y / (2.0 * scale)
	var period := float(Tiles.TEXTURE_PERIOD)
	var world_y := ceilf(top / period) * period
	var worst_row := 0
	while world_y < top + area.size.y / scale:
		var y := roundi(area.position.y + (world_y - top) * scale - 0.5)
		var outliers := 0
		for x in range(int(area.position.x + 2), int(area.end.x - 2)):
			var above := image.get_pixel(x, y - 1)
			var below := image.get_pixel(x, y + 1)
			var middle := image.get_pixel(x, y)
			if rgb_distance(above, below) < 0.11 and rgb_distance(above.lerp(below, 0.5), middle) > 0.20:
				outliers += 1
		worst_row = maxi(worst_row, outliers)
		world_y += period
	return worst_row

func rgb_distance(a: Color, b: Color) -> float:
	return Vector3(a.r, a.g, a.b).distance_to(Vector3(b.r, b.g, b.b))

func fail(message: String) -> void:
	printerr("FAIL: ", message)
	quit(1)

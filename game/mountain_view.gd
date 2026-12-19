extends Node2D

const Sites = preload("res://mountain_sites.gd")
const Art = preload("res://raster_art.gd")
const Water = preload("res://mountain_water.gdshader")
const Light = preload("res://light_prop.gd")
const ANCHOR := Vector2(24600, 85000)
static var frames: Array[AtlasTexture] = []
var outside := Node2D.new()
var room := Sprite2D.new()
var plants: Array[Node2D] = []
var cave := -1

static func sprite(index: int) -> AtlasTexture:
	if frames.is_empty():
		var sheet := Art.read_png("res://art/mountain-sites.png")
		if sheet == null:
			return null
		frames = Art.cut_sheet(sheet, 2, [0, 650, sheet.get_height()])
	return frames[index] if index < frames.size() else null

func place(parent: Node2D, index: int, point: Vector2, width: float) -> Sprite2D:
	var prop := Sprite2D.new()
	prop.texture = sprite(index)
	prop.position = point
	prop.light_mask = Light.WORLD_LIGHT_MASK
	if prop.texture != null:
		prop.scale = Vector2.ONE * (width / prop.texture.get_width())
		prop.offset.y = -0.5 * prop.texture.get_height()
	parent.add_child(prop)
	return prop

func _ready() -> void:
	add_child(outside)
	for i in Sites.DOORS.size():
		var entrance := place(outside, 0, Sites.DOORS[i] - ANCHOR + Vector2.DOWN * 0.55, 6.8)
		entrance.flip_h = i == 1
		var tint := Color("e9eddf") if i == 0 else Color("c6d9e7")
		entrance.modulate = tint
		if i >= Sites.FALLS.size():
			continue
		var falls := place(outside, 1, Sites.FALLS[i] - ANCHOR + Vector2.DOWN * 0.6, 4.5)
		falls.modulate = tint
		var frame := falls.texture as AtlasTexture
		if frame != null:
			var water := ShaderMaterial.new()
			water.shader = Water
			var size := frame.atlas.get_size()
			var rect := Rect2(frame.region.position / size, frame.region.size / size)
			water.set_shader_parameter("frame", Vector4(rect.position.x, rect.position.y, rect.size.x, rect.size.y))
			falls.material = water
	room.hide()
	add_child(room)
	for i in Sites.SPOTS.size():
		var plant := Node2D.new()
		plant.position = Sites.SPOTS[i] - ANCHOR
		plant.draw.connect(draw_plant_shadow.bind(plant))
		add_child(plant)
		place(plant, 2 + Sites.KINDS[i], Vector2.ZERO, 1.25)
		plants.append(plant)

func draw_plant_shadow(plant: Node2D) -> void:
	plant.draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.4))
	plant.draw_circle(Vector2.ZERO, 0.4, Color("17212452"))
	plant.draw_circle(Vector2.ZERO, 0.24, Color("1524224f"))

func sync(inside: int, ready_on: PackedInt32Array, day: int) -> void:
	if inside != cave:
		cave = inside
		outside.visible = cave < 0
		room.visible = cave >= 0
		if cave >= 0:
			if room.texture == null:
				var art := Art.grid_frames("res://art/mountain-grotto.png", 1, 1, false)
				if not art.is_empty():
					room.texture = art[0]
					room.scale = Vector2.ONE * (24.0 / room.texture.get_width())
			room.position = Sites.CENTERS[cave] - ANCHOR
			room.flip_h = cave == 1
			room.modulate = Color("b0d7ff") if cave == 1 else Color.WHITE
		queue_redraw()
	for i in plants.size():
		plants[i].visible = ready_on[i] <= day and Sites.cave_at(Sites.SPOTS[i]) == cave

func _draw() -> void:
	if cave >= 0:
		draw_rect(Rect2(room.position - Vector2.ONE * 1000, Vector2.ONE * 2000), Color("040812"))
		return
	for point: Vector2 in Sites.DOORS + Sites.FALLS:
		var width := 3.2 if point in Sites.DOORS else 2.2
		draw_set_transform(point - ANCHOR - Vector2(0, 0.2), 0.0, Vector2(width, 0.92))
		draw_circle(Vector2.ZERO, 1.0, Color("20252245"))
		draw_circle(Vector2.ZERO, 0.86, Color("20252256"))

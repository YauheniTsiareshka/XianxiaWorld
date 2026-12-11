extends Node2D

const RasterArt = preload("res://raster_art.gd")
const Wildlife = preload("res://region_wildlife.gd")
const LightProp = preload("res://light_prop.gd")
const SPECIES := Wildlife.SPECIES
const PIXELS_PER_METER := {"wolf": 59.0, "bear": 52.0, "fox": 66.0}
const DIRECTIONS := ["south", "east", "north"]
const FRAMES_PER_ACTION := 4
const ACTIONS := 3
const FEET_Y := 112.0
const ATTACK_DURATION := 0.48

var frames := {}
var sprites: Dictionary[int, Sprite2D] = {}
var wildlife: Wildlife
var origin := Vector2.ZERO

func _ready() -> void:
	name = "WildlifeSprites"
	y_sort_enabled = true
	for kind: String in SPECIES:
		var facing_frames := []
		for direction: String in DIRECTIONS:
			var path := "res://art/%s-%s.png" % [kind, direction]
			var sheet := RasterArt.grid_frames(path, FRAMES_PER_ACTION, ACTIONS, false)
			if sheet.size() != FRAMES_PER_ACTION * ACTIONS:
				break
			facing_frames.append(sheet)
		if facing_frames.size() == DIRECTIONS.size():
			frames[kind] = facing_frames

func sync_visible(markers: Array[Dictionary], population: Wildlife, scenery_origin: Vector2) -> void:
	wildlife = population
	origin = scenery_origin
	var present := {}
	for marker in markers:
		if not frames.has(marker.type):
			continue
		var id: int = marker.id
		present[id] = true
		if not sprites.has(id):
			var sprite := Sprite2D.new()
			sprite.light_mask = LightProp.WORLD_LIGHT_MASK
			var first: AtlasTexture = frames[marker.type][0][0]
			sprite.centered = false
			sprite.offset = Vector2(-first.get_width() * 0.5, -FEET_Y)
			sprite.scale = Vector2.ONE / PIXELS_PER_METER[marker.type]
			sprites[id] = sprite
			add_child(sprite)
	for id: int in sprites.keys():
		if not present.has(id):
			sprites[id].queue_free()
			sprites.erase(id)
	refresh()

func _process(_delta: float) -> void:
	refresh()

func refresh(preview_time := -1.0) -> void:
	if wildlife == null or sprites.is_empty():
		return
	var clock := wildlife.animation_time() if preview_time < 0.0 else preview_time
	for id in sprites:
		var sprite := sprites[id]
		var beast := wildlife.visible_beast(id)
		sprite.visible = beast != null
		if not sprite.visible:
			continue
		sprite.position = wildlife.display_point(beast) - origin
		var attack_age := clock - beast.attack_started_at
		var attacking := attack_age < ATTACK_DURATION
		var facing := beast.attack_facing if attacking else beast.facing
		var side := absf(facing.x) > absf(facing.y)
		var direction := 1 if side else (2 if facing.y < 0.0 else 0)
		sprite.flip_h = side and facing.x < 0.0
		var tint := Color("ffd1c2") if beast.berserk else Color.WHITE
		var recoil := clampf(1.0 - (clock - beast.hurt_at) / 0.24, 0.0, 1.0)
		sprite.modulate = tint.lerp(Color("ffab98"), recoil * 0.75)
		var pose := frame_index(clock, id, beast.kind, beast.point != beast.previous, attack_age)
		var texture: AtlasTexture = frames[beast.kind][direction][pose]
		if sprite.texture != texture:
			sprite.texture = texture

static func frame_index(clock: float, id: int, kind: String, moving: bool, attack_age: float) -> int:
	if attack_age < ATTACK_DURATION:
		return 2 * FRAMES_PER_ACTION + clampi(floori(attack_age * FRAMES_PER_ACTION / ATTACK_DURATION), 0, FRAMES_PER_ACTION - 1)
	if moving:
		var rate := 8.0 if kind == "bear" else 11.0
		return FRAMES_PER_ACTION + posmod(floori(clock * rate + id * 1.37), FRAMES_PER_ACTION)
	return posmod(floori(clock * 2.8 + id * 1.37), FRAMES_PER_ACTION)

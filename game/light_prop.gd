extends Node2D

const WORLD_LIGHT_MASK := 2

static var falloff_texture: GradientTexture2D

var sprite := Sprite2D.new()
var light := PointLight2D.new()

func _init(art: AtlasTexture, height: float, light_offset: Vector2, radius: float, tint: Color) -> void:
	sprite.texture = art
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.light_mask = WORLD_LIGHT_MASK
	sprite.offset.y = -art.get_height() * 0.5
	sprite.scale = Vector2.ONE * (height / art.get_height())
	add_child(sprite)

	light.position = light_offset
	light.texture = radial_falloff()
	light.texture_scale = radius * 2.0 / float(light.texture.get_width())
	light.color = tint
	light.range_item_cull_mask = WORLD_LIGHT_MASK
	light.enabled = false
	add_child(light)

func set_light_energy(energy: float) -> void:
	light.energy = energy
	light.enabled = energy > 0.001

static func radial_falloff() -> GradientTexture2D:
	if falloff_texture == null:
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 0.3, 0.65, 1.0])
		gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.74), Color(1, 1, 1, 0.23), Color(1, 1, 1, 0)])
		falloff_texture = GradientTexture2D.new()
		falloff_texture.gradient = gradient
		falloff_texture.fill = GradientTexture2D.FILL_RADIAL
		falloff_texture.fill_from = Vector2(0.5, 0.5)
		falloff_texture.fill_to = Vector2(1.0, 0.5)
	return falloff_texture

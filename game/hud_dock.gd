extends PanelContainer

const RasterArt = preload("res://raster_art.gd")
const ICONS := "res://art/hud-dock.png"

var attributes := Button.new()
var backpack := Button.new()
var abilities := Button.new()
var meditation := Button.new()
var world_log := Button.new()

func _ready() -> void:
	name = "HudDock"
	add_theme_stylebox_override("panel", dock_face())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	add_child(row)
	var icons := RasterArt.horizontal_frames(ICONS, 3)
	var buttons := [attributes, backpack, abilities, meditation, world_log]
	var captions := ["Характеристики · C", "Рюкзак · B", "Умения · K", "Медитация · M", "Журнал мира и знакомые · J"]
	var fallback := ["C", "B", "✧", "M", "≡"]
	var icon_indices := [0, 1, -1, 2, -1]
	for index in buttons.size():
		var button: Button = buttons[index]
		button.name = ["Attributes", "Backpack", "Abilities", "Meditation", "WorldLog"][index]
		button.tooltip_text = captions[index]
		button.focus_mode = Control.FOCUS_NONE
		button.toggle_mode = true
		button.custom_minimum_size = Vector2(38, 38)
		button.add_theme_constant_override("icon_max_width", 26)
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.expand_icon = true
		var icon_index: int = icon_indices[index]
		if icon_index >= 0 and icon_index < icons.size():
			button.icon = icons[icon_index]
		else:
			button.text = fallback[index]
		button.add_theme_stylebox_override("normal", button_face(Color("1d343a"), Color("344b4d")))
		button.add_theme_stylebox_override("hover", button_face(Color("304c50"), Color("ae9670")))
		button.add_theme_stylebox_override("pressed", button_face(Color("284a43"), Color("91bfa2")))
		row.add_child(button)

static func dock_face() -> StyleBoxFlat:
	var background := StyleBoxFlat.new()
	background.bg_color = Color("142429ef")
	background.border_color = Color("ad946c")
	background.set_border_width_all(1)
	background.set_corner_radius_all(5)
	background.set_content_margin_all(5)
	return background

func fit(bounds: Rect2) -> void:
	size = get_combined_minimum_size()
	position = bounds.end - size - Vector2(10, 10)

static func button_face(fill: Color, rim: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = rim
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	style.set_content_margin_all(5)
	return style

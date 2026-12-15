extends "res://floating_panel.gd"

const Cultivation = preload("res://cultivation_state.gd")
const HudStyle = preload("res://hud_dock.gd")

var portrait := TextureRect.new()
var stage := Label.new()
var wound := Label.new()
var health_value := Label.new()
var qi_value := Label.new()
var health_bar := ProgressBar.new()
var qi_bar := ProgressBar.new()

func _init(preferences: WindowLayout) -> void:
	super(&"hero_status", "Странник", 216, Vector2.ZERO, preferences)

func _ready() -> void:
	super._ready()
	name = "HeroStatus"
	var frame := HudStyle.dock_face()
	frame.set_content_margin_all(8)
	frame.bg_color = Color("142429f5")
	add_theme_stylebox_override("panel", frame)
	header.tooltip_text = "Перетащи портрет или имя, чтобы переместить панель"
	header.add_theme_constant_override("separation", 9)
	header.get_child(1).hide()
	var identity := VBoxContainer.new()
	identity.mouse_filter = Control.MOUSE_FILTER_IGNORE
	identity.alignment = BoxContainer.ALIGNMENT_CENTER
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity.add_theme_constant_override("separation", 0)
	header.remove_child(title_label)
	identity.add_child(title_label)
	title_label.add_theme_font_size_override("font_size", 17)
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_theme_font_size_override("font_size", 12)
	stage.add_theme_color_override("font_color", Color("a9bfba"))
	identity.add_child(stage)
	var rim := PanelContainer.new()
	rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rim.add_theme_stylebox_override("panel", HudStyle.button_face(Color("284145"), Color("6f7f6d")))
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.custom_minimum_size = Vector2(36, 36)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rim.add_child(portrait)
	header.add_child(rim)
	header.move_child(rim, 0)
	header.add_child(identity)
	body.get_parent().get_child(1).hide()
	body.add_theme_constant_override("separation", 3)
	add_meter("Здоровье", health_value, health_bar, Color("d76c60"))
	add_meter("Ци", qi_value, qi_bar, Color("62c8df"))
	wound.add_theme_font_size_override("font_size", 12)
	wound.add_theme_color_override("font_color", Color("ffb48a"))
	wound.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wound.hide()
	body.add_child(wound)

func default_position() -> Vector2:
	return workspace.position + Vector2(12, 12)

func bring_to_front() -> void:
	pass

func set_portrait(frame: AtlasTexture) -> void:
	var face := AtlasTexture.new()
	face.atlas = frame.atlas
	var bounds := frame.region
	face.region = Rect2(bounds.position + Vector2(bounds.size.x * 0.09, 0), bounds.size * Vector2(0.82, 0.39))
	face.filter_clip = true
	portrait.texture = face

func add_meter(caption: String, value: Label, bar: ProgressBar, tint: Color) -> void:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(row)
	var label := Label.new()
	label.text = caption
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for item: Label in [label, value]:
		item.mouse_filter = Control.MOUSE_FILTER_IGNORE
		item.add_theme_font_size_override("font_size", 12)
		item.add_theme_color_override("font_color", tint.lightened(0.46))
		row.add_child(item)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.show_percentage = false
	bar.custom_minimum_size.y = 6
	bar.add_theme_stylebox_override("background", meter_style(Color("273a3d")))
	bar.add_theme_stylebox_override("fill", meter_style(tint))
	body.add_child(bar)

func meter_style(tint: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = tint
	style.set_corner_radius_all(2)
	return style

func refresh(hero: Cultivation) -> void:
	wound.visible = hero.injured
	if hero.injured:
		wound.text = hero.injury.description().replace(" · ", "\n")
	stage.text = hero.title() if hero.active_manual >= 0 else "Без техники"
	health_bar.max_value = hero.max_hp()
	health_bar.value = hero.hp
	health_value.text = "%.0f / %.0f" % [hero.hp, hero.max_hp()]
	qi_bar.max_value = hero.max_qi()
	qi_bar.value = hero.qi
	qi_value.text = "%.0f / %.0f" % [hero.qi, hero.max_qi()]

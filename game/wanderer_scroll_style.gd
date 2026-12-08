extends RefCounted

const Cultivation = preload("res://cultivation_state.gd")

const PAPER := Color("f0e2c6")
const BINDING := Color("e6d5b3")
const INSET := Color("f7ead1")
const INK := Color("372b20")
const MUTED := Color("6b5540")
const RULE := Color("b69a70")
const JADE := Color("466650")
const TINTS := [Color("638a70"), Color("618797"), Color("af8050")]

static func box(fill: Color, rim: Color, padding: float = 0.0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = rim
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	style.set_content_margin_all(padding)
	return style

static func make_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 14
	theme.set_color("font_color", "Label", INK)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		theme.set_color(state, "Button", INK)
	theme.set_color("font_disabled_color", "Button", MUTED)
	theme.set_stylebox("normal", "Button", box(INSET, RULE, 7))
	theme.set_stylebox("hover", "Button", box(Color("e6e2c6"), JADE, 7))
	theme.set_stylebox("pressed", "Button", box(Color("d8ddbd"), JADE, 7))
	theme.set_stylebox("hover_pressed", "Button", box(Color("d8ddbd"), JADE, 7))
	theme.set_stylebox("disabled", "Button", box(BINDING, RULE, 7))
	var focus := box(Color.TRANSPARENT, JADE, 7)
	focus.set_border_width_all(2)
	theme.set_stylebox("focus", "Button", focus)
	theme.set_stylebox("separator", "HSeparator", box(RULE, RULE))
	style_tooltip(theme)
	return theme

static func style_tooltip(theme: Theme) -> void:
	theme.set_stylebox("panel", "TooltipPanel", box(Color("182b29"), Color("a18b64"), 8))
	theme.set_color("font_color", "TooltipLabel", Color("f0e2c6"))
	theme.set_font_size("font_size", "TooltipLabel", 14)

static func item_icon(book: bool, tint: Color) -> ImageTexture:
	var image := Image.create_empty(22, 24, false, Image.FORMAT_RGBA8)
	var outline := tint.darkened(0.65)
	if book:
		image.fill_rect(Rect2i(5, 2, 14, 21), outline)
		image.fill_rect(Rect2i(6, 3, 12, 19), Color("e7d5a5"))
		image.fill_rect(Rect2i(4, 1, 13, 19), outline)
		image.fill_rect(Rect2i(6, 2, 10, 17), tint)
		image.fill_rect(Rect2i(7, 3, 1, 15), tint.lightened(0.35))
		image.fill_rect(Rect2i(10, 8, 4, 5), Color("dfbf77"))
		image.set_pixel(11, 9, Color("f9e5a6"))
	else:
		image.fill_rect(Rect2i(8, 2, 6, 6), Color("634529"))
		image.fill_rect(Rect2i(8, 2, 5, 3), Color("d3ae6b"))
		image.fill_rect(Rect2i(7, 7, 8, 15), outline)
		image.fill_rect(Rect2i(4, 10, 14, 10), outline)
		image.fill_rect(Rect2i(6, 9, 10, 12), tint)
		image.fill_rect(Rect2i(5, 11, 12, 8), tint)
		image.fill_rect(Rect2i(7, 11, 2, 4), tint.lightened(0.62))
		image.fill_rect(Rect2i(7, 19, 8, 2), tint.darkened(0.26))
	return ImageTexture.create_from_image(image)

static func ability_icon(kind: int, tint: Color) -> ImageTexture:
	var image := Image.create_empty(22, 24, false, Image.FORMAT_RGBA8)
	var outline := tint.darkened(0.45)
	match kind:
		0:
			for line in 11:
				image.fill_rect(Rect2i(16 - line, 4 + line, 3, 3), outline)
				image.set_pixel(17 - line, 4 + line, tint.lightened(0.35))
			image.fill_rect(Rect2i(4, 14, 8, 2), outline)
			image.fill_rect(Rect2i(4, 17, 4, 3), tint)
		1:
			image.fill_rect(Rect2i(5, 5, 12, 12), outline)
			image.fill_rect(Rect2i(7, 17, 8, 2), outline)
			image.fill_rect(Rect2i(9, 19, 4, 2), outline)
			image.fill_rect(Rect2i(7, 7, 8, 9), tint)
			image.fill_rect(Rect2i(9, 16, 4, 2), tint)
			image.fill_rect(Rect2i(10, 8, 2, 6), tint.lightened(0.45))
		_:
			image.fill_rect(Rect2i(7, 5, 8, 9), outline)
			image.fill_rect(Rect2i(9, 7, 4, 5), Color.TRANSPARENT)
			image.fill_rect(Rect2i(5, 11, 12, 9), outline)
			image.fill_rect(Rect2i(7, 12, 8, 7), tint)
			image.fill_rect(Rect2i(10, 14, 2, 3), outline)
	return ImageTexture.create_from_image(image)

static func drag_ability(source: Control, id: int, icon: Texture2D) -> Dictionary:
	var preview := TextureRect.new()
	preview.texture = icon
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.size = Vector2(36, 36)
	source.set_drag_preview(preview)
	return {"ability_id": id}

static func ability_parameters(hero: Cultivation, id: int) -> String:
	var cost := "Ци %.1f · подготовка %.2f с" % [hero.ability_cost(id), hero.ability_prepare_time(id)]
	if Cultivation.ability_kind(id) == Cultivation.AbilityType.ATTACK:
		return cost + "\nДальность %.1f м · +%.0f к удару" % [hero.ability_range(id), hero.ability_power(id)]
	return cost + "\n+%.0f к поглощению · %.1f с" % [hero.ability_power(id), hero.ability_duration(id)]

static func ability_tooltip(hero: Cultivation, id: int) -> String:
	var manual: Dictionary = Cultivation.MANUALS[Cultivation.ability_manual(id)]
	var kind := Cultivation.ability_kind(id)
	var ability: Dictionary = Cultivation.ability_definition(id)
	var tooltip := "%s\n%s · %s\n%s" % [ability.name, Cultivation.ABILITY_TYPES[kind], manual.name, ability.description]
	var mastery := hero.ability_mastery(id)
	if mastery == 0:
		return tooltip + "\nОткроется при освоении %d" % Cultivation.ABILITY_UNLOCK_LEVELS[kind]
	return tooltip + "\n\nМастерство · уровень %d\n%s" % [mastery, ability_parameters(hero, id)]

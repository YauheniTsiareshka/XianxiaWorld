extends RefCounted

const Cultivation = preload("res://cultivation_state.gd")
const HeroAbilities = preload("res://hero_abilities.gd")
const BeastLoot = preload("res://beast_loot.gd")
const RasterArt = preload("res://raster_art.gd")

const PAPER := Color("f0e2c6")
const BINDING := Color("e6d5b3")
const INSET := Color("f7ead1")
const INK := Color("372b20")
const MUTED := Color("6b5540")
const RULE := Color("b69a70")
const JADE := Color("466650")
const TINTS := [Color("638a70"), Color("618797"), Color("408c87"), Color("d7713b"), Color("758dad"), Color("568445"), Color("408062"), Color("ad663d"), Color("7151ae"), Color("c32b4c"), Color("a45a29"), Color("445b98"), Color("1daaca"), Color("a13fb9"), Color("b88639"), Color("ba4926"), Color("3986b2"), Color("9b6929"), Color("528536"), Color("395ecb"), Color("18866d")]
const BRANCH_ICONS := "res://art/core-manuals.png"
const WATER_ICONS := "res://art/quiet-water-icons.png"
const QUIET_WATER := 2
const LOCKED := -1
const HIDE_PIXELS := [
	"............", ".01......10.", ".032....230.", "..03211230..",
	"...0333330..", "...0322330..", "..03322330..", ".0323344330.",
	".0323443320.", "..01332310..", "....0000....", "............",
]
const FANG_PIXELS := [
	"............", ".....1000...", "....023330..", "...0244430..",
	"..0244320...", "..0343210...", "..034320....", "..03420.....",
	"..0320......", "..020.......", "...0........", "............",
]
const CORE_PIXELS := [
	"............", "......1.....", "....1001....", "...023320...",
	"..02344420..", "..02433420..", "..02434320..", "..02343220..",
	"...022210...", "....1001....", "............", "............",
]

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

static func beast_material_icon(item: int) -> ImageTexture:
	var pixels := HIDE_PIXELS
	var shade := Color("77838a")
	match item:
		BeastLoot.Item.WOLF_FANG:
			pixels = FANG_PIXELS
			shade = Color("c1c4b8")
		BeastLoot.Item.BEAR_HIDE:
			shade = Color("8c5a3b")
		BeastLoot.Item.BEAR_FANG:
			pixels = FANG_PIXELS
			shade = Color("b18c5a")
		BeastLoot.Item.FOX_HIDE:
			shade = Color("cc7441")
		BeastLoot.Item.FOX_FANG:
			pixels = FANG_PIXELS
			shade = Color("d3ae87")
		BeastLoot.Item.CORE:
			pixels = CORE_PIXELS
			shade = Color("a65abd")
	var palette := [shade.darkened(0.66), shade.darkened(0.34), shade, shade.lightened(0.32), shade.lightened(0.67)]
	var art := Image.create_empty(24, 24, false, Image.FORMAT_RGBA8)
	for y in pixels.size():
		for x in pixels[y].length():
			var pixel: String = pixels[y][x]
			if pixel != ".":
				art.fill_rect(Rect2i(x * 2, y * 2, 2, 2), palette[int(pixel)])
	return ImageTexture.create_from_image(art)

static func branch_icon(manual: int, column: int) -> Texture2D:
	var frames := RasterArt.grid_frames(BRANCH_ICONS, 5, 3)
	var index := Cultivation.BRANCHES.find(manual) * 5 + column
	return frames[index] if index < frames.size() else null

static func cauldron_icon(tint: Color) -> Texture2D:
	var image := Image.create_empty(22, 24, false, Image.FORMAT_RGBA8)
	var rim := tint.darkened(0.52)
	image.fill_rect(Rect2i(4, 10, 14, 9), rim)
	image.fill_rect(Rect2i(2, 8, 18, 3), rim)
	image.fill_rect(Rect2i(5, 11, 12, 6), tint)
	for x in [5, 14]:
		image.fill_rect(Rect2i(x, 18, 3, 3), rim)
	for x in [7, 11, 15]:
		image.fill_rect(Rect2i(x - 1, 3 if x == 11 else 5, 2, 3), Color("ca7737"))
	image.fill_rect(Rect2i(9, 12, 4, 4), Color("ffdb82"))
	return ImageTexture.create_from_image(image)

static func ore_icon(tint: Color) -> Texture2D:
	var image := Image.create(22,22,false,Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	for y in range(3,20):
		var x := maxi(2,9-y)
		var right := mini(19,11+y)
		if y > 16:
			x += y-16
			right -= y-16
		image.fill_rect(Rect2i(x,y,right-x+1,1),Color("322f36"))
		if y > 3 and y < 19:
			image.fill_rect(Rect2i(x+1,y,right-x-1,1),Color("625e64") if y < 12 else Color("48454e"))
	for p: Vector2i in [Vector2i(9,5),Vector2i(5,9),Vector2i(13,10),Vector2i(9,14)]:
		image.fill_rect(Rect2i(p,Vector2i(4,4)),tint.darkened(0.35))
		image.fill_rect(Rect2i(p,Vector2i(3,3)),tint)
		image.set_pixelv(p,tint.lightened(0.6))
	return ImageTexture.create_from_image(image)

static func forge_icon(tint: Color) -> Texture2D:
	var image := Image.create(22,22,false,Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	var edge := Color("382f33")
	image.fill_rect(Rect2i(1,9,20,4),edge)
	image.fill_rect(Rect2i(3,10,16,2),tint)
	image.fill_rect(Rect2i(7,13,8,5),tint)
	image.fill_rect(Rect2i(4,17,14,3),edge)
	for i in 4:
		image.fill_rect(Rect2i(10-i,1+i,1+2*i,1),tint)
		image.fill_rect(Rect2i(10-i,7-i,1+2*i,1),tint)
	image.fill_rect(Rect2i(9,3,3,3),Color("ffdc81"))
	return ImageTexture.create_from_image(image)

const LakeIcons = preload("res://lake_icons.gd")

static func manual_icon(manual: int) -> Texture2D:
	if manual in Cultivation.SOUL_BOOKS:return preload("res://yin_panel.gd").seal_icon(5+manual-Cultivation.UNBOUND)
	if manual==Cultivation.YIN:return preload("res://yin_panel.gd").seal_icon(4)
	if manual in Cultivation.LAKE_BOOKS:
		return LakeIcons.icon(manual-Cultivation.BOGATYR,0)
	if manual == Cultivation.PACT or manual in Cultivation.NORTHERN:
		var sigil := Image.create_empty(22,24,false,Image.FORMAT_RGBA8)
		for y in range(-10,11):
			for x in range(-10,11):
				var r := Vector2(x,y)
				var mark := absf(sin(r.angle()*3.0))*r.length()<1.1 or absf(r.length()-6)<1
				if manual == Cultivation.PACT:
					var pad := Vector2(absf(r.x),r.y)
					mark = pad.distance_to(Vector2(0,3)) <= 4 or pad.distance_to(Vector2(2,-4)) <= 1.8 or pad.distance_to(Vector2(6,-1)) <= 1.8
				if manual==Cultivation.ECLIPSE:
					mark = (r-Vector2(4,-2)).length()>7
				if r.length()<=10:
					sigil.set_pixel(x+11,y+12,TINTS[manual].lightened(0.56) if mark else TINTS[manual].darkened(0.55))
		return ImageTexture.create_from_image(sigil)
	if manual in Cultivation.FORGE_BOOKS:
		return forge_icon(TINTS[manual])
	if manual in Cultivation.ALCHEMY_BOOKS:
		return cauldron_icon(TINTS[manual])
	if manual in Cultivation.BRANCHES:
		return branch_icon(manual, 0)
	if manual == QUIET_WATER:
		var emblem := atlas_icon(0)
		if emblem != null:
			return emblem
	return item_icon(true, TINTS[manual])

static func technique_ability_icon(id: int) -> Texture2D:
	var manual := Cultivation.ability_manual(id)
	var kind := Cultivation.ability_kind(id)
	if manual in Cultivation.LAKE_BOOKS:
		return LakeIcons.icon(manual-Cultivation.BOGATYR,kind+1)
	if manual in Cultivation.BRANCHES:
		return branch_icon(manual, kind + 1)
	if manual == QUIET_WATER:
		var water := atlas_icon(kind + 1)
		if water != null:
			return water
	elif manual == 1 and kind == Cultivation.AbilityType.MOVEMENT:
		var ice := atlas_icon(5)
		if ice != null:
			return ice
	return ability_icon(kind, TINTS[manual])

static func atlas_icon(index: int) -> Texture2D:
	var frames := RasterArt.grid_frames(WATER_ICONS, 3, 2)
	return frames[index] if index < frames.size() else null

static func ability_icon(kind: int, tint: Color) -> ImageTexture:
	var image := Image.create_empty(22, 24, false, Image.FORMAT_RGBA8)
	var outline := tint.darkened(0.45)
	match kind:
		Cultivation.AbilityType.AREA:
			for center: Vector2i in [Vector2i(11, 6), Vector2i(5, 15), Vector2i(16, 16)]:
				image.fill_rect(Rect2i(center - Vector2i(1, 4), Vector2i(3, 9)), outline)
				image.fill_rect(Rect2i(center - Vector2i(3, 1), Vector2i(7, 3)), outline)
				image.fill_rect(Rect2i(center - Vector2i(0, 3), Vector2i(1, 7)), Color("ecd9ff"))
				image.set_pixelv(center, Color("fff1a4"))
		Cultivation.AbilityType.ATTACK:
			for line in 11:
				image.fill_rect(Rect2i(16 - line, 4 + line, 3, 3), outline)
				image.set_pixel(17 - line, 4 + line, tint.lightened(0.35))
			image.fill_rect(Rect2i(4, 14, 8, 2), outline)
			image.fill_rect(Rect2i(4, 17, 4, 3), tint)
		Cultivation.AbilityType.DEFENCE:
			image.fill_rect(Rect2i(5, 5, 12, 12), outline)
			image.fill_rect(Rect2i(7, 17, 8, 2), outline)
			image.fill_rect(Rect2i(9, 19, 4, 2), outline)
			image.fill_rect(Rect2i(7, 7, 8, 9), tint)
			image.fill_rect(Rect2i(9, 16, 4, 2), tint)
			image.fill_rect(Rect2i(10, 8, 2, 6), tint.lightened(0.45))
		Cultivation.AbilityType.MOVEMENT:
			for line in 7:
				var x := 5 + absi(line - 3)
				image.fill_rect(Rect2i(x, 8 + line, 4, 2), outline)
				image.fill_rect(Rect2i(x + 6, 8 + line, 4, 2), tint)
		Cultivation.AbilityType.ESCAPE:
			image.fill_rect(Rect2i(5, 6, 11, 13), outline)
			image.fill_rect(Rect2i(7, 8, 7, 11), tint)
			image.fill_rect(Rect2i(9, 10, 3, 9), Color.TRANSPARENT)
			image.fill_rect(Rect2i(12, 14, 7, 2), tint.lightened(0.35))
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

static func ability_parameters(hero: Cultivation, id: int, combat: HeroAbilities = null) -> String:
	var kind := Cultivation.ability_kind(id)
	var rows := PackedStringArray()
	if Cultivation.is_active_ability(id):
		var cost := hero.ability_cost(id) if combat == null else combat.cast_cost(hero, id)
		rows.append("Ци %.1f · подготовка %.2f с" % [cost, hero.ability_prepare_time(id)])
	match kind:
		Cultivation.AbilityType.AREA, Cultivation.AbilityType.RITUAL:
			var effect := "+%.0f к удару"
			if Cultivation.ability_manual(id) == Cultivation.OAK:
				effect = "+%.0f к поглощению"
			elif Cultivation.ability_manual(id) == Cultivation.VELES:
				effect = "до %.0f ци/с с цели" if kind == Cultivation.AbilityType.RITUAL else "+%.0f к удару духа"
			rows.append("Радиус %.1f м · " % hero.ability_range(id) + effect % hero.ability_power(id))
		Cultivation.AbilityType.ATTACK:
			rows.append("Дальность %.1f м · +%.0f к удару" % [hero.ability_range(id), hero.ability_power(id)])
			if combat != null and combat.empowered(id):
				rows.append("Под покровом · −%d%% ци" % Cultivation.WAVE_DISCOUNT if id == HeroAbilities.QI_WAVE else "Ответный удар · +%d урона" % Cultivation.COUNTER_DAMAGE)
		Cultivation.AbilityType.DEFENCE:
			if id == Cultivation.ICE_GUARD:
				rows.append("Один удар · −%.0f урона · %.2f с" % [hero.ability_power(id), hero.ability_duration(id)])
			else:
				rows.append("+%.0f к поглощению · %.1f с" % [hero.ability_power(id), hero.ability_duration(id)])
		Cultivation.AbilityType.MOVEMENT:
			rows.append("Дальность %.1f м" % hero.ability_range(id))
			rows.append("Телепорт от курсора." if Cultivation.aims_away_from_cursor(id) else "Телепорт к курсору.")
		Cultivation.AbilityType.ESCAPE:
			if hero.ability_range(id) > 0:
				rows.append("Дальность %.1f м" % hero.ability_range(id))
	var cooldown := hero.ability_cooldown(id)
	if cooldown > 0.0:
		rows.append("Перезарядка %.1f с" % cooldown)
	return "\n".join(rows)

static func ability_tooltip(hero: Cultivation, id: int, combat: HeroAbilities = null) -> String:
	var manual: Dictionary = Cultivation.MANUALS[Cultivation.ability_manual(id)]
	var kind := Cultivation.ability_kind(id)
	var ability: Dictionary = Cultivation.ability_definition(id)
	var tooltip := "%s\n%s · %s\n%s" % [
		ability.name, Cultivation.ABILITY_TYPES[kind], manual.name, wrap_description(ability.description),
	]
	if not hero.knows_ability(id):
		return tooltip + "\nОткроется при освоении %d" % Cultivation.unlock_at(id)
	if Cultivation.is_active_ability(id):
		tooltip += "\n\nМастерство · уровень %d" % hero.ability_mastery(id)
	var parameters := ability_parameters(hero, id, combat)
	if not parameters.is_empty():
		tooltip += "\n" + parameters
	return tooltip

static func wrap_description(description: String) -> String:
	var lines := PackedStringArray()
	var line := ""
	for word in description.split(" ", false):
		if line.length() + 1 + word.length() > 56 and not line.is_empty():
			lines.append(line)
			line = ""
		line += word if line.is_empty() else " " + word
	lines.append(line)
	return "\n".join(lines)

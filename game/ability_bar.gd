extends PanelContainer

signal slot_pressed(ability_id: int, from_key: bool)

const Cultivation = preload("res://cultivation_state.gd")
const HeroAbilities = preload("res://hero_abilities.gd")
const Simulation = preload("res://world_simulation.gd")
const DockStyle = preload("res://hud_dock.gd")
const AbilityStyle = preload("res://wanderer_scroll_style.gd")
const EMPTY_TOOLTIP := "Открыть умения\nПеретащи активное умение из Свитка в эту ячейку."

var simulation: Simulation
var slots: Array[Button] = []
var cooldowns: Array[Label] = []
var ready_face := DockStyle.button_face(Color("29504d"), Color("f5d894"))
var icons: Array[Texture2D] = []
var slot_face := DockStyle.button_face(Color("142729"), Color("465c54"))
var cast_face := DockStyle.button_face(Color("284a43"), Color("a6cba8"))

func _ready() -> void:
	name = "AbilityBar"
	mouse_force_pass_scroll_events = false
	theme = Theme.new()
	AbilityStyle.style_tooltip(theme)
	add_theme_stylebox_override("panel", DockStyle.dock_face())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	add_child(row)
	for id in Cultivation.ABILITY_LAYOUT.size():
		icons.append(AbilityStyle.technique_ability_icon(id))
	var hover := DockStyle.button_face(Color("304c50"), Color("ae9670"))
	for index in simulation.abilities.slotted.size():
		var slot := Button.new()
		slot.name = "Slot%d" % index
		slot.custom_minimum_size = Vector2(50, 50)
		slot.add_theme_font_size_override("font_size", 22)
		slot.add_theme_constant_override("icon_max_width", 36)
		slot.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		slot.expand_icon = true
		slot.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		slot.add_theme_stylebox_override("hover", hover)
		slot.add_theme_stylebox_override("pressed", cast_face)
		slot.pressed.connect(press_slot.bind(index))
		slot.gui_input.connect(clear_on_right_click.bind(index))
		slot.set_drag_forwarding(drag_slot.bind(index), accepts_ability, drop_ability.bind(index))
		slots.append(slot)
		row.add_child(slot)
		var timer := Label.new()
		timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		timer.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		timer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		timer.add_theme_font_size_override("font_size", 18)
		timer.add_theme_color_override("font_outline_color", Color("10222a"))
		timer.add_theme_constant_override("outline_size", 4)
		slot.add_child(timer)
		timer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		cooldowns.append(timer)
		var number := Label.new()
		number.text = str(index + 1)
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		number.mouse_filter = Control.MOUSE_FILTER_IGNORE
		number.add_theme_font_size_override("font_size", 15)
		number.add_theme_color_override("font_color", Color("fff3cd"))
		number.add_theme_color_override("font_outline_color", Color("10222a"))
		number.add_theme_constant_override("outline_size", 4)
		slot.add_child(number)
		number.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		number.offset_left = -16.0
		number.offset_right = -3.0
		number.offset_top = -21.0
		number.offset_bottom = -2.0
	refresh()

func fit(bounds: Rect2, dock_left: float) -> void:
	var left := bounds.position.x + 10.0
	var available := dock_left - left - 8.0
	var side := clampf(floorf((available - 30.0) / slots.size()), 38, 50)
	if slots[0].custom_minimum_size.x != side:
		for slot in slots:
			slot.custom_minimum_size = Vector2.ONE * side
			slot.add_theme_constant_override("icon_max_width", int(side) - 14)
	size = get_combined_minimum_size()
	var right := maxf(left, dock_left - size.x - 8.0)
	position = Vector2(clampf(bounds.get_center().x - size.x * 0.5, left, right), bounds.end.y - size.y - 10.0)
	if size.x > available:
		position.y -= 56

func refresh() -> void:
	var hero := simulation.hero
	var available := simulation.has_training_target()
	for index in slots.size():
		var slot := slots[index]
		var id := slotted_ability(index)
		var filled := id >= 0
		slot.icon = icons[id] if filled else null
		slot.text = "" if filled else "+"
		var face := cast_face if filled and id == simulation.abilities.casting else slot_face
		if filled and simulation.abilities.empowered(id):
			face = ready_face
		var left := simulation.abilities.cooldown_remaining(id)
		cooldowns[index].visible = left > 0.0
		if left > 0.0:
			cooldowns[index].text = str(ceili(left))
		slot.self_modulate = Color("7a8c94") if left > 0.0 else Color.WHITE
		if slot.get_theme_stylebox("normal") != face:
			slot.add_theme_stylebox_override("normal", face)
		var tooltip := EMPTY_TOOLTIP
		if filled:
			tooltip = AbilityStyle.ability_tooltip(hero, id, simulation.abilities)
			var reason := simulation.abilities.cast_requirement(hero, id, simulation.hero_point, available)
			if not reason.is_empty():
				tooltip += "\n\n" + reason
			if HeroAbilities.requires_aim(id):
				var shortcut := "выпустить к курсору"
				if Cultivation.ability_kind(id) == Cultivation.AbilityType.MOVEMENT:
					shortcut = "телепорт от курсора" if Cultivation.aims_away_from_cursor(id) else "телепорт к курсору"
				tooltip += "\n\n%d — %s · клик — прицелиться\nПравый клик — убрать" % [index + 1, shortcut]
			else:
				tooltip += "\n\nКлик или %d — применить · правый клик — убрать" % (index + 1)
		if slot.tooltip_text != tooltip:
			slot.tooltip_text = tooltip

func activate_key(key: Key) -> bool:
	var index := key - KEY_1
	if key >= KEY_KP_1:
		index = key - KEY_KP_1
	if index < 0 or index >= slots.size():
		return false
	var id := slotted_ability(index)
	if id >= 0 and not get_viewport().gui_is_dragging():
		slot_pressed.emit(id, true)
	return true

func press_slot(index: int) -> void:
	slot_pressed.emit(slotted_ability(index), false)

func clear_on_right_click(event: InputEvent, index: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		simulation.abilities.clear_slot(index)
		slots[index].accept_event()
		refresh()

func drag_slot(_position: Vector2, index: int) -> Variant:
	var id := slotted_ability(index)
	if id < 0:
		return null
	return AbilityStyle.drag_ability(slots[index], id, icons[id])

func accepts_ability(_position: Vector2, data: Variant) -> bool:
	if not data is Dictionary:
		return false
	var id: Variant = data.get("ability_id")
	return id is int and simulation.hero.knows_ability(id) and Cultivation.is_active_ability(id)

func drop_ability(at_position: Vector2, data: Variant, index: int) -> void:
	if accepts_ability(at_position, data):
		simulation.abilities.assign_slot(simulation.hero, index, data.ability_id)
		refresh()

func slotted_ability(index: int) -> int:
	var id := simulation.abilities.slotted[index]
	return id if simulation.hero.knows_ability(id) and Cultivation.is_active_ability(id) else -1

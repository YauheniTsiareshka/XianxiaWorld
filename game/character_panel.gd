extends Control

signal windows_changed

const Simulation = preload("res://world_simulation.gd")
const Cultivation = preload("res://cultivation_state.gd")
const FloatingPanel = preload("res://floating_panel.gd")
const WindowLayout = preload("res://window_layout.gd")
const INK := Color("eef1e6")
const MUTED := Color("b9c9c4")

var simulation: Simulation
var layout_preferences: WindowLayout
var windows: Array[FloatingPanel] = []
var stats := Label.new()
var practice := Label.new()
var manuals := OptionButton.new()
var progress := ProgressBar.new()
var meditation := Button.new()
var notices: Array[Label] = []
var empty_bag := Label.new()
var scroll_buttons: Array[Button] = []
var pill_buttons: Array[Button] = []
var offer_manuals: Array[Button] = []
var offer_pill := Button.new()
var treatment := Button.new()
var vendor: VBoxContainer
var available_mask := -1

func _ready() -> void:
	name = "CultivationPanel"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var attributes := add_window(&"attributes", "Характеристики", 396, Vector2(-396, -268))
	for label: Label in [stats, practice, empty_bag]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_color_override("font_color", INK)
	attributes.add_child(stats)
	manuals.focus_mode = Control.FOCUS_NONE
	manuals.item_selected.connect(select_manual)
	attributes.add_child(manuals)
	attributes.add_child(practice)
	progress.show_percentage = false
	progress.custom_minimum_size.y = 7
	attributes.add_child(progress)
	configure_button(meditation, "Медитация · M", toggle_meditation, attributes)
	add_notice(attributes)
	var bag := add_window(&"backpack", "Рюкзак", 284, Vector2(-704, -230))
	empty_bag.text = "Рюкзак пуст."
	bag.add_child(empty_bag)
	for index in range(1, Cultivation.MANUALS.size()):
		var button := Button.new()
		configure_button(button, "", study.bind(index), bag)
		scroll_buttons.append(button)
	for index in Cultivation.PILLS.size():
		var button := Button.new()
		configure_button(button, "", use_pill, bag)
		pill_buttons.append(button)
	add_notice(bag)
	vendor = add_window(&"supplies", "Лавка Ло Вэнь", 352, Vector2(-352, -228))
	for index in range(1, Cultivation.MANUALS.size()):
		var button := Button.new()
		configure_button(button, "Взять мануал «%s»" % Cultivation.MANUALS[index].name, take_manual.bind(index), vendor)
		offer_manuals.append(button)
	configure_button(offer_pill, "", take_pill, vendor)
	configure_button(treatment, "Попросить вылечить травму", heal, vendor)
	add_notice(vendor)

func add_window(id: StringName, title: String, width: float, offset: Vector2) -> VBoxContainer:
	var window := FloatingPanel.new(id, title, width, offset, layout_preferences)
	window.name = id
	add_child(window)
	windows.append(window)
	window.visibility_changed.connect(windows_changed.emit)
	return window.body

func add_notice(page: VBoxContainer) -> void:
	var notice := Label.new()
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notice.add_theme_color_override("font_color", MUTED)
	notice.hide()
	page.add_child(notice)
	notices.append(notice)

func configure_button(button: Button, caption: String, action: Callable, parent: Control) -> void:
	button.text = caption
	button.focus_mode = Control.FOCUS_NONE
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.pressed.connect(action)
	parent.add_child(button)

func open(index: int) -> void:
	windows[index].open()
	refresh()

func is_open(index: int) -> bool:
	return windows[index].visible

func any_open() -> bool:
	for window in windows:
		if window.visible:
			return true
	return false

func close_all() -> void:
	for window in windows:
		window.hide()

func close_top() -> void:
	for index in range(get_child_count() - 1, -1, -1):
		var window := get_child(index) as FloatingPanel
		if window.visible:
			window.hide()
			return

func fit(bounds: Rect2) -> void:
	for window in windows:
		window.set_workspace(bounds)

func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	for index in range(get_child_count() - 1, -1, -1):
		var window := get_child(index) as FloatingPanel
		if window.visible and window.get_global_rect().has_point(event.position):
			window.bring_to_front()
			return

func refresh() -> void:
	if not any_open() or simulation == null:
		return
	var hero := simulation.hero
	stats.text = "%s\nХП %.0f / %.0f     Ци %.0f / %.0f\nАтака %.0f     Поглощение %.0f     Талант %.2f" % [
		hero.title(), hero.hp, hero.max_hp(), hero.qi, hero.max_qi(), hero.attack(), hero.absorption(), hero.talent,
	]
	var mask := 0
	for index in hero.manual_levels.size():
		if hero.manual_levels[index] > 0:
			mask |= 1 << index
	if mask != available_mask:
		available_mask = mask
		manuals.clear()
		for index in hero.manual_levels.size():
			if hero.manual_levels[index] > 0:
				manuals.add_item(Cultivation.MANUALS[index].name, index)
	manuals.select(manuals.get_item_index(hero.active_manual))
	var mastery: int = hero.manual_levels[hero.active_manual]
	var knowledge: float = hero.manual_progress[hero.active_manual]
	var threshold: float = hero.knowledge_target()
	if hero.level() == 10 and hero.realm() < 2 and mastery >= hero.rank:
		practice.text = "Мануал · уровень %d     Прорыв %.0f / 100" % [mastery, hero.breakthrough]
		if hero.can_break_through():
			practice.text += "\nПилюля в рюкзаке · шанс %.0f%%" % (hero.chance() * 100.0)
		elif hero.ready_for_pill():
			practice.text += "\nЗа пилюлей можно обратиться к Ло Вэнь."
		progress.value = hero.breakthrough
	elif mastery >= Cultivation.MANUALS[hero.active_manual].ceiling:
		practice.text = "Мануал · уровень %d · предел" % mastery
		if hero.rank < 30:
			practice.text += "\nДля дальнейшего роста выбери мануал следующей стадии."
		progress.value = 100.0
	else:
		practice.text = "Мануал · уровень %d     Познание %.1f / %.0f" % [mastery, knowledge, threshold]
		progress.value = knowledge / threshold * 100.0
	meditation.text = "Остановить медитацию · M" if simulation.hero_meditating else "Медитация · M"
	for notice in notices:
		notice.text = simulation.hero_notice
		notice.visible = not notice.text.is_empty()

	var has_items := false
	for index in scroll_buttons.size():
		var quantity: int = simulation.scrolls[index + 1]
		var button := scroll_buttons[index]
		button.visible = quantity > 0
		button.text = "Мануал «%s» ×%d · изучить" % [Cultivation.MANUALS[index + 1].name, quantity]
		has_items = has_items or button.visible
	for index in pill_buttons.size():
		var quantity: int = hero.pills[index]
		var button := pill_buttons[index]
		button.visible = quantity > 0
		button.disabled = not (hero.realm() == index and hero.can_break_through())
		button.text = "%s ×%d · применить" % [Cultivation.PILLS[index], quantity]
		has_items = has_items or button.visible
	empty_bag.visible = not has_items

	for index in offer_manuals.size():
		offer_manuals[index].disabled = simulation.scrolls[index + 1] > 0 or hero.manual_levels[index + 1] > 0
	offer_pill.visible = hero.realm() < Cultivation.PILLS.size()
	if offer_pill.visible:
		offer_pill.text = "Взять «%s»" % Cultivation.PILLS[hero.realm()]
		offer_pill.disabled = not hero.ready_for_pill() or hero.pills[hero.realm()] > 0
	treatment.visible = hero.injured

func select_manual(index: int) -> void:
	simulation.hero.select_manual(manuals.get_item_id(index))
	refresh()

func toggle_meditation() -> void:
	simulation.toggle_hero_meditation()
	refresh()

func study(index: int) -> void:
	simulation.study_scroll(index)
	refresh()

func use_pill() -> void:
	simulation.break_through()
	refresh()

func take_manual(index: int) -> void:
	simulation.give_manual(index)
	refresh()

func take_pill() -> void:
	simulation.give_pill()
	refresh()

func heal() -> void:
	simulation.heal_hero()
	refresh()

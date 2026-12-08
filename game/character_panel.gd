extends Control

signal windows_changed

const Simulation = preload("res://world_simulation.gd")
const Cultivation = preload("res://cultivation_state.gd")
const FloatingPanel = preload("res://floating_panel.gd")
const WindowLayout = preload("res://window_layout.gd")
const Scroll = preload("res://wanderer_scroll.gd")
const ScrollStyle = preload("res://wanderer_scroll_style.gd")

var simulation: Simulation
var layout_preferences: WindowLayout
var journal: FloatingPanel
var supplies: FloatingPanel
var scroll := Scroll.new()
var offer_manuals: Array[Button] = []
var offer_pill := Button.new()
var treatment := Button.new()
var vendor_notice := Label.new()

func _ready() -> void:
	name = "CultivationPanel"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	journal = add_window(&"wanderer_scroll", "Свиток странника", Scroll.WIDTH, Vector2.ZERO)
	journal.center_in_workspace = true
	journal.mouse_force_pass_scroll_events = false
	journal.theme = ScrollStyle.make_theme()
	var cover := ScrollStyle.box(ScrollStyle.PAPER, Color("795c3e"), 10)
	cover.set_border_width_all(3)
	cover.shadow_color = Color("22180eb3")
	cover.shadow_size = 12
	journal.add_theme_stylebox_override("panel", cover)
	journal.title_label.add_theme_color_override("font_color", ScrollStyle.INK)
	journal.title_label.add_theme_font_size_override("font_size", 22)
	scroll.simulation = simulation
	journal.body.add_child(scroll)
	journal.title_label.add_theme_font_override("font", scroll.serif)
	scroll.page_changed.connect(windows_changed.emit)

	supplies = add_window(&"supplies", "Лавка Ло Вэнь", 352, Vector2(-352, -228))
	for index in range(1, Cultivation.MANUALS.size()):
		var button := Button.new()
		configure_offer(button, "Взять мануал «%s»" % Cultivation.MANUALS[index].name, take_manual.bind(index))
		offer_manuals.append(button)
	configure_offer(offer_pill, "", take_pill)
	configure_offer(treatment, "Попросить вылечить травму", heal)
	vendor_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vendor_notice.add_theme_color_override("font_color", Color("b9c9c4"))
	supplies.body.add_child(vendor_notice)

func add_window(id: StringName, title: String, width: float, offset: Vector2) -> FloatingPanel:
	var window := FloatingPanel.new(id, title, width, offset, layout_preferences)
	window.name = id
	add_child(window)
	window.visibility_changed.connect(windows_changed.emit)
	return window

func configure_offer(button: Button, caption: String, action: Callable) -> void:
	button.text = caption
	button.focus_mode = Control.FOCUS_NONE
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.pressed.connect(action)
	supplies.body.add_child(button)

func open_page(page: int) -> void:
	scroll.show_page(page)
	journal.open()

func is_page_open(page: int) -> bool:
	return journal.visible and scroll.current_page == page

func any_open() -> bool:
	return journal.visible or supplies.visible

func close_all() -> void:
	journal.hide()
	supplies.hide()

func close_top() -> void:
	for index in range(get_child_count() - 1, -1, -1):
		var window := get_child(index) as FloatingPanel
		if window.visible:
			window.hide()
			return

func fit(bounds: Rect2) -> void:
	scroll.fit(bounds)
	journal.set_workspace(bounds)
	supplies.set_workspace(bounds)

func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	for index in range(get_child_count() - 1, -1, -1):
		var window := get_child(index) as FloatingPanel
		if window.visible and window.get_global_rect().has_point(event.position):
			window.bring_to_front()
			return

func refresh() -> void:
	if simulation == null:
		return
	if journal.visible:
		scroll.refresh()
	if not supplies.visible:
		return
	var hero := simulation.hero
	for index in offer_manuals.size():
		offer_manuals[index].disabled = simulation.scrolls[index + 1] > 0 or hero.manual_levels[index + 1] > 0
	offer_pill.visible = hero.realm() < Cultivation.PILLS.size()
	if offer_pill.visible:
		offer_pill.text = "Взять «%s»" % Cultivation.PILLS[hero.realm()]
		offer_pill.disabled = not hero.ready_for_pill() or hero.pills[hero.realm()] > 0
	treatment.visible = hero.injured
	vendor_notice.text = simulation.hero_notice
	vendor_notice.visible = not vendor_notice.text.is_empty()

func take_manual(index: int) -> void:
	simulation.give_manual(index)
	refresh()

func take_pill() -> void:
	simulation.give_pill()
	refresh()

func heal() -> void:
	simulation.heal_hero()
	refresh()

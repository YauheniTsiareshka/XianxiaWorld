extends Control

signal windows_changed

const Simulation = preload("res://world_simulation.gd")
const Market = preload("res://region_market.gd")
const BeastLoot = preload("res://beast_loot.gd")
const TownResident = preload("res://town_resident.gd")
const FloatingPanel = preload("res://floating_panel.gd")
const WindowLayout = preload("res://window_layout.gd")
const Scroll = preload("res://wanderer_scroll.gd")
const ScrollStyle = preload("res://wanderer_scroll_style.gd")

var simulation: Simulation
var layout_preferences: WindowLayout
var journal: FloatingPanel
var supplies: FloatingPanel
var trading_post: FloatingPanel
var world_log: FloatingPanel
var event_text := RichTextLabel.new()
var log_revision := -1
var scroll := Scroll.new()
var market_city := -1
var market_balance := Label.new()
var market_scroll := ScrollContainer.new()
var market_rows := VBoxContainer.new()
var market_goods := VBoxContainer.new()
var offer_buttons: Dictionary = {}
var offer_labels: Dictionary = {}
var job_details := Label.new()
var job_button := Button.new()
var lotus_job_button := Button.new()
var delivery_button := Button.new()
var treatment := Button.new()
var vendor_notice := Label.new()
var core_recipe := Label.new()
var core_pill_button := Button.new()
var trading_keeper: TownResident
var trade_balance := Label.new()
var trade_notice := Label.new()
var trade_feedback := ""
var trade_buttons: Dictionary[int, Button] = {}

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

	supplies = add_window(&"supplies", "Лавка алхимика", 365, Vector2(-365, -405))
	market_balance.add_theme_color_override("font_color", Color("e4cda2"))
	supplies.body.add_child(market_balance)
	market_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	market_scroll.mouse_force_pass_scroll_events = false
	supplies.body.add_child(market_scroll)
	market_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	market_rows.add_theme_constant_override("separation", 6)
	market_scroll.add_child(market_rows)
	market_goods.add_theme_constant_override("separation", 5)
	market_rows.add_child(market_goods)
	market_rows.add_child(HSeparator.new())
	core_recipe.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	market_rows.add_child(core_recipe)
	configure_offer(core_pill_button, "Заказать Пилюлю ядра", commission_core_pill, market_rows)
	job_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	job_details.add_theme_font_size_override("font_size", 13)
	market_rows.add_child(job_details)
	configure_offer(job_button, "Взять заказ", accept_herb_job.bind(Market.Job.COMMON), market_rows)
	configure_offer(lotus_job_button, "Взять заказ на лотос", accept_herb_job.bind(Market.Job.LOTUS), market_rows)
	configure_offer(delivery_button, "Сдать травы", deliver_herbs, market_rows)
	configure_offer(treatment, "Попросить вылечить травму", heal, market_rows)
	vendor_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vendor_notice.add_theme_color_override("font_color", Color("b9c9c4"))
	supplies.body.add_child(vendor_notice)

	trading_post = add_window(&"trading_post", "Торговый пост", 340, Vector2(-356, -278))
	trading_post.body.add_child(trade_balance)
	for item in Market.HUNT_PRICES:
		var button := Button.new()
		configure_offer(button, "", sell_hunt_material.bind(item), trading_post.body)
		trade_buttons[item] = button
	trade_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	trading_post.body.add_child(trade_notice)

	world_log = add_window(&"world_log", "Журнал мира", 460, Vector2(-460, -356))
	world_log.mouse_force_pass_scroll_events = false
	event_text.mouse_force_pass_scroll_events = false
	event_text.selection_enabled = true
	event_text.add_theme_constant_override("line_separation", 4)
	world_log.body.add_child(event_text)

func add_window(id: StringName, title: String, width: float, offset: Vector2) -> FloatingPanel:
	var window := FloatingPanel.new(id, title, width, offset, layout_preferences)
	window.name = id
	add_child(window)
	window.visibility_changed.connect(windows_changed.emit)
	return window

func configure_offer(button: Button, caption: String, action: Callable, parent: Control) -> void:
	button.text = caption
	button.focus_mode = Control.FOCUS_NONE
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.pressed.connect(action)
	parent.add_child(button)

func open_market(city: int) -> void:
	if simulation == null or not Market.valid_city(city) or not simulation.at_market(city):
		return
	if market_city != city:
		market_city = city
		rebuild_offers()
	market_scroll.scroll_vertical = 0
	trading_post.hide()
	supplies.open()
	refresh()

func open_trading_post(keeper: TownResident) -> void:
	if simulation == null or not simulation.at_trading_post(keeper):
		return
	trading_keeper = keeper
	trading_post.title_label.text = "Торговый двор" if keeper.home_city == 1 else "Торговый пост"
	supplies.hide()
	trade_feedback = ""
	trading_post.open()
	refresh_trading_post()

func rebuild_offers() -> void:
	for row in market_goods.get_children():
		market_goods.remove_child(row)
		row.queue_free()
	offer_buttons.clear()
	offer_labels.clear()
	for offer in simulation.market.offers(market_city):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 7)
		market_goods.add_child(row)
		var label := Label.new()
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(label)
		var button := Button.new()
		button.name = offer.id
		configure_offer(button, "Купить · %d" % offer.price, purchase.bind(offer.id), row)
		button.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		offer_buttons[offer.id] = button
		offer_labels[offer.id] = label

func open_page(page: int) -> void:
	scroll.show_page(page)
	journal.open()

func is_page_open(page: int) -> bool:
	return journal.visible and scroll.current_page == page

func any_open() -> bool:
	return journal.visible or supplies.visible or trading_post.visible or world_log.visible

func close_all() -> void:
	journal.hide()
	supplies.hide()
	trading_post.hide()
	world_log.hide()

func toggle_world_log() -> void:
	if world_log.visible:
		world_log.hide()
	else:
		world_log.open()
		refresh_world_log()

func refresh_world_log() -> void:
	if not world_log.visible or log_revision == simulation.world_events_revision:
		return
	log_revision = simulation.world_events_revision
	var events := simulation.world_events.duplicate()
	events.reverse()
	event_text.text = "\n\n".join(events) if not events.is_empty() else "Здесь будут появляться события этого мира."
	event_text.scroll_to_line(0)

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
	trading_post.set_workspace(bounds)
	event_text.custom_minimum_size.y = clampf(bounds.size.y - 65.0, 56.0, 292.0)
	world_log.set_workspace(bounds)
	fit_market()

func fit_market() -> void:
	var available := maxf(76.0, supplies.workspace.size.y - 143.0)
	market_scroll.custom_minimum_size.y = minf(market_rows.get_combined_minimum_size().y, available)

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
	refresh_world_log()
	if trading_post.visible:
		refresh_trading_post()
	if not supplies.visible or market_city < 0:
		return
	var hero := simulation.hero
	var available := simulation.at_market(market_city)
	market_balance.text = "Твоё серебро · %d" % simulation.silver
	for offer in simulation.market.offers(market_city):
		var label: Label = offer_labels[offer.id]
		var button: Button = offer_buttons[offer.id]
		var owned: bool = offer.kind == &"manual" and (simulation.scrolls[offer.index] > 0 or hero.manual_levels[offer.index] > 0)
		label.text = "Мануал «%s»" % offer.name if offer.kind == &"manual" else offer.name
		if offer.stock >= 0:
			label.text += "\nВ наличии · %d" % offer.stock
		button.disabled = not available or owned or not simulation.market.can_buy(market_city, offer.id, simulation.silver)
		button.tooltip_text = "Уже есть" if owned else ""
		if offer.kind == &"medicine":
			var resource := "ци" if Market.is_qi_medicine(offer.index) else "здоровья"
			button.tooltip_text = "Восстанавливает до %.0f %s" % [Market.MEDICINE_AMOUNTS[offer.index], resource]
	refresh_core_recipe(available)
	refresh_herb_job(available)
	treatment.visible = market_city == 0 and hero.injured
	treatment.disabled = not available
	if available:
		vendor_notice.text = simulation.hero_notice
	else:
		vendor_notice.text = "Подойди к алхимику." if simulation.has_alchemist(market_city) else "Алхимик сейчас недоступен."
	vendor_notice.visible = not vendor_notice.text.is_empty()
	fit_market()

func refresh_trading_post() -> void:
	var available := simulation.at_trading_post(trading_keeper)
	trade_balance.text = "Твоё серебро · %d" % simulation.silver
	for item in trade_buttons:
		var button := trade_buttons[item]
		var count := simulation.beast_materials[item]
		button.text = "%s ×%d · Продать за %d" % [BeastLoot.NAMES[item], count, Market.HUNT_PRICES[item]]
		button.disabled = not available or count <= 0
	trade_notice.text = trade_feedback if available else "Подойди к смотрителю торгового поста."
	trade_notice.visible = not trade_notice.text.is_empty()

func sell_hunt_material(item: int) -> void:
	if simulation.sell_hunt_material(trading_keeper, item):
		trade_feedback = simulation.hero_notice
	refresh()

func refresh_core_recipe(available: bool) -> void:
	var here := market_city == Market.CORE_PILL_CITY
	core_recipe.visible = here
	core_pill_button.visible = here
	if not here:
		return
	var core_count := simulation.beast_materials[BeastLoot.Item.CORE]
	var lotus_count := simulation.herbs[Market.CORE_LOTUS]
	var shop_lotus := simulation.market.herb_stock[market_city][Market.CORE_LOTUS]
	core_recipe.text = "Ядро зверя ×1 · у тебя %d\nЗвёздный лотос ×1 · у тебя %d, в лавке %d" % [core_count, lotus_count, shop_lotus]
	core_pill_button.disabled = not available or core_count <= 0 or lotus_count + shop_lotus <= 0

func commission_core_pill() -> void:
	simulation.commission_core_pill(market_city)
	refresh()

func refresh_herb_job(available: bool) -> void:
	var assigned := simulation.herb_contract == market_city
	var lines := PackedStringArray()
	var active := simulation.market.active_job(market_city, simulation.herb_contract_kind) if assigned else {}
	delivery_button.visible = available and not active.is_empty()
	job_button.hide()
	lotus_job_button.hide()
	if assigned and not active.is_empty():
		lines.append("%s · %d серебра" % [active.name, active.reward])
		for index in active.requirements.size():
			if active.requirements[index] > 0:
				lines.append("%s · %d/%d" % [Market.HERB_NAMES[index], simulation.herbs[index], active.requirements[index]])
		delivery_button.disabled = not Market.has_herbs(simulation.herbs, active.requirements)
	elif simulation.herb_contract >= 0:
		job_details.text = "У тебя уже есть заказ из другой лавки."
		return
	else:
		for kind in simulation.market.job_kinds(market_city):
			var offer := simulation.market.job(market_city, kind)
			var button := job_button if kind == Market.Job.COMMON else lotus_job_button
			button.visible = available and (market_city == Market.CORE_PILL_CITY or not offer.is_empty())
			button.disabled = offer.is_empty()
			if offer.is_empty():
				button.text = "%s · заказ закрыт" % Market.JOBS[kind].name
				continue
			button.text = "%s · %d серебра" % [offer.name, offer.reward]
			var herbs := PackedStringArray()
			for index in offer.requirements.size():
				if offer.requirements[index] > 0:
					herbs.append("%s ×%d" % [Market.HERB_NAMES[index], offer.requirements[index]])
			lines.append(", ".join(herbs))
	job_details.text = "Сейчас заказов на травы нет." if lines.is_empty() else "\n".join(lines)

func purchase(id: StringName) -> void:
	simulation.market_buy(market_city, id)
	refresh()

func accept_herb_job(kind: int) -> void:
	simulation.market_job(market_city, kind)
	refresh()

func deliver_herbs() -> void:
	simulation.market_deliver(market_city)
	refresh()

func heal() -> void:
	simulation.heal_hero()
	refresh()

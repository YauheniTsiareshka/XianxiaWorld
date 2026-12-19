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
const UNIT_WIDTH := 72
const BATCH_WIDTH := 84

var simulation: Simulation
var layout_preferences: WindowLayout
var journal: FloatingPanel
var supplies: FloatingPanel
var trading_post: FloatingPanel
var world_log: FloatingPanel
var event_text := RichTextLabel.new()
var contacts := Button.new()
var summary_tab := Button.new()
var log_revision := -1
var scroll := Scroll.new()
var market_city := -1
var market_balance := Label.new()
var market_scroll := ScrollContainer.new()
var market_rows := VBoxContainer.new()
var market_goods := VBoxContainer.new()
var goods_tab := Button.new()
var herb_tab := Button.new()
var herb_list := VBoxContainer.new()
var herb_rows: Array[Dictionary] = []
var pill_rows: Array[Dictionary] = []
var herb_feedback := ""
var sell_import := Button.new()
const Alchemy = preload("res://alchemy.gd")
var alchemy_buttons := {}
var offer_buttons: Dictionary = {}
var offer_labels: Dictionary = {}
var job_details := Label.new()
var job_button := Button.new()
var lotus_job_button := Button.new()
var root_job_button := Button.new()
var mint_job_button := Button.new()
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
var forge_books: Dictionary[int, Button] = {}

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
	var market_tabs := HBoxContainer.new()
	supplies.body.add_child(market_tabs)
	var market_group := ButtonGroup.new()
	for button: Button in [goods_tab, herb_tab]:
		button.toggle_mode = true
		button.button_group = market_group
		button.focus_mode = Control.FOCUS_NONE
		button.add_theme_color_override("font_pressed_color", Color("f4d396"))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		market_tabs.add_child(button)
	goods_tab.text = "Товары и заказы"
	herb_tab.text = "Продать травы и пилюли"
	goods_tab.button_pressed = true
	herb_tab.toggled.connect(show_herb_trade)
	market_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	market_scroll.mouse_force_pass_scroll_events = false
	supplies.body.add_child(market_scroll)
	market_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	market_rows.add_theme_constant_override("separation", 6)
	var pages := VBoxContainer.new()
	pages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	market_scroll.add_child(pages)
	pages.add_child(market_rows)
	pages.add_child(herb_list)
	build_herb_trade()
	herb_list.minimum_size_changed.connect(fit_market)
	market_goods.add_theme_constant_override("separation", 5)
	market_rows.add_child(market_goods)
	configure_offer(sell_import, "", sell_healing_pill, market_rows)
	market_rows.add_child(HSeparator.new())
	core_recipe.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	market_rows.add_child(core_recipe)
	configure_offer(core_pill_button, "Заказать Пилюлю ядра", commission_core_pill, market_rows)
	job_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	job_details.add_theme_font_size_override("font_size", 13)
	market_rows.add_child(job_details)
	configure_offer(job_button, "Взять заказ на кроволист", accept_herb_job.bind(Market.Job.LEAF), market_rows)
	configure_offer(lotus_job_button, "Взять заказ на лотос", accept_herb_job.bind(Market.Job.LOTUS), market_rows)
	configure_offer(root_job_button, "Взять заказ на корень", accept_herb_job.bind(Market.Job.ROOT), market_rows)
	configure_offer(mint_job_button, "Взять заказ на мяту", accept_herb_job.bind(Market.Job.MOON_MINT), market_rows)
	configure_offer(delivery_button, "Сдать травы", deliver_herbs, market_rows)
	configure_offer(treatment, "Попросить вылечить травму", heal, market_rows)
	vendor_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vendor_notice.add_theme_font_size_override("font_size", 14)
	vendor_notice.add_theme_color_override("font_color", Color("b9c9c4"))
	supplies.body.add_child(vendor_notice)

	trading_post = add_window(&"trading_post", "Торговый пост", 340, Vector2(-356, -278))
	trading_post.body.add_child(trade_balance)
	configure_offer(Button.new(),"Кузница · витрина, заказ и руда",open_ore_market,trading_post.body)
	for item in Market.HUNT_PRICES:
		var button := Button.new()
		configure_offer(button, "", sell_hunt_material.bind(item), trading_post.body)
		trade_buttons[item] = button
	for book in Simulation.Cultivation.FORGE_BOOKS:
		var button := Button.new()
		configure_offer(button,"",buy_forge_book.bind(book),trading_post.body)
		forge_books[book] = button
	trade_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	trading_post.body.add_child(trade_notice)

	world_log = add_window(&"world_log", "Журнал мира", 460, Vector2(-460, -356))
	world_log.mouse_force_pass_scroll_events = false
	var tabs := HBoxContainer.new()
	var group := ButtonGroup.new()
	world_log.body.add_child(tabs)
	var events := Button.new()
	events.text = "События"
	contacts.text = "Знакомые"
	summary_tab.text = "Сводка"
	for button: Button in [events, contacts, summary_tab]:
		button.toggle_mode = true
		button.add_theme_color_override("font_pressed_color", Color("f4d396"))
		button.button_group = group
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.add_child(button)
	events.button_pressed = true
	group.pressed.connect(func(_button: BaseButton) -> void:
		log_revision = -1
		refresh_world_log()
	)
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

func build_herb_trade() -> void:
	herb_list.hide()
	herb_list.add_theme_constant_override("separation", 4)
	var header := HBoxContainer.new()
	herb_list.add_child(header)
	var headings := ["Растение", "За 1 шт.", "За партию"]
	for column in headings.size():
		var label := Label.new()
		label.text = headings[column]
		label.add_theme_font_size_override("font_size", 13)
		label.add_theme_color_override("font_color", Color("e4cda2"))
		if column == 0:
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		else:
			label.custom_minimum_size.x = UNIT_WIDTH if column == 1 else BATCH_WIDTH
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		header.add_child(label)
	for kind in Market.TRADE_HERBS.size():
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		herb_list.add_child(HSeparator.new())
		herb_list.add_child(row)
		var icon := TextureRect.new()
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(30, 34)
		icon.texture = Scroll.HerbArt.herb_frame(kind) if kind < Market.HERB_NAMES.size() else Scroll.MountainView.sprite(kind - Market.HERB_NAMES.size() + 2)
		row.add_child(icon)
		var description := VBoxContainer.new()
		description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		description.add_theme_constant_override("separation", 0)
		row.add_child(description)
		var title := Label.new()
		title.text = Market.TRADE_HERBS[kind]
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		title.add_theme_font_size_override("font_size", 14)
		description.add_child(title)
		var amounts := Label.new()
		amounts.add_theme_font_size_override("font_size", 12)
		amounts.add_theme_color_override("font_color", Color("b9c9c4"))
		amounts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		description.add_child(amounts)
		var single := Button.new()
		var batch := Button.new()
		for button: Button in [single, batch]:
			button.custom_minimum_size = Vector2(UNIT_WIDTH if button == single else BATCH_WIDTH, 32)
			button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			button.add_theme_font_size_override("font_size", 13)
			configure_offer(button, "", sell_plant.bind(kind, button == batch), row)
		herb_rows.append({"label": amounts, "single": single, "batch": batch})

	herb_list.add_child(HSeparator.new())
	var caption := Label.new()
	caption.text = "Скупка пилюль · по одной"
	caption.add_theme_color_override("font_color", Color("e4cda2"))
	herb_list.add_child(caption)
	for id in Alchemy.RECIPES.size():
		if Market.pill_item(id) < 0:
			continue
		var row := HBoxContainer.new()
		herb_list.add_child(row)
		var title := Label.new()
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		title.add_theme_font_size_override("font_size", 14)
		row.add_child(title)
		var button := Button.new()
		button.custom_minimum_size = Vector2(BATCH_WIDTH, 32)
		configure_offer(button, "", sell_one_pill.bind(id), row)
		pill_rows.append({"row":row,"label":title,"button":button,"price":0})

func sell_one_pill(id: int) -> void:
	simulation.sell_pill(market_city, id, pill_rows[id].price)
	herb_feedback = simulation.hero_notice
	refresh()

func show_herb_trade(selling: bool) -> void:
	market_scroll.scroll_vertical = 0
	market_rows.visible = not selling
	herb_list.visible = selling
	refresh()

func refresh_herb_trade(available: bool) -> void:
	var market := simulation.market
	market_balance.text = "Серебро   ·   у тебя %d   ·   в лавке %d" % [simulation.silver, market.funds[market_city]]
	for id in pill_rows.size():
		var sale := pill_rows[id]
		var item := Market.pill_item(id)
		# Imported remedies have their own delivery contract on the goods tab.
		sale.row.visible = item in Market.CITY_ITEMS[market_city] and (id != 0 or market_city == 0)
		if not sale.row.visible:
			continue
		var owned := simulation.pill_owned(id)
		var bid := market.pill_bid(market_city, id)
		sale.price = bid
		sale.label.text = "%s · у тебя %d · в лавке %d" % [Alchemy.TITLES[id], owned, market.stock[market_city][item]]
		sale.button.text = "+%d" % bid if bid > 0 else "—"
		sale.button.tooltip_text = "Продать одну пилюлю" if bid > 0 else "Запас полон или в лавке мало серебра"
		sale.button.disabled = not available or bid == 0 or owned == 0 or simulation.hero.breaking_through()
	for kind in herb_rows.size():
		var row := herb_rows[kind]
		var owned := simulation.herb_amount(kind)
		var quote := market.herb_quote(market_city, kind, owned)
		row.quote = quote
		row.label.text = "У тебя %d · в лавке %d/%d" % [owned, quote.held, Market.HERB_LIMIT]
		row.single.text = "+%d" % quote.unit
		row.single.disabled = not available or quote.count < 1
		row.single.tooltip_text = "Продать одну штуку за %d серебра" % quote.unit
		row.batch.disabled = not available or quote.count < 2
		row.batch.text = "×%d  +%d" % [quote.count, quote.total] if quote.count > 1 else "—"
		row.batch.tooltip_text = "Продать %d шт. за %d серебра" % [quote.count, quote.total] if quote.count > 1 else ""
		if owned == 0:
			row.single.tooltip_text = "Нет в рюкзаке"
		elif quote.count == 0 and quote.held + market.reserved_herbs(market_city, kind) >= Market.HERB_LIMIT:
			row.single.tooltip_text = "Все места заняты или отведены под заказы."
			row.batch.text = "Нет места"
		elif quote.count == 0:
			row.single.tooltip_text = "В лавке не хватает серебра"
			row.batch.text = "Нет денег"
		elif quote.count < owned:
			row.batch.tooltip_text = "Лавка готова купить %d шт. · +%d" % [quote.count, quote.total]

func sell_plant(kind: int, batch: bool) -> void:
	var quote: Dictionary = herb_rows[kind].quote
	simulation.sell_herbs(market_city, kind, quote.count if batch else 1, quote.total if batch else quote.unit)
	herb_feedback = simulation.hero_notice
	refresh()

func open_market(city: int) -> void:
	if simulation == null or not Market.valid_city(city) or not simulation.at_market(city):
		return
	if market_city != city:
		market_city = city
		rebuild_offers()
	herb_feedback = ""
	goods_tab.button_pressed = true
	market_scroll.scroll_vertical = 0
	trading_post.hide()
	supplies.open()
	refresh()

func open_trading_post(keeper: TownResident) -> void:
	if simulation == null or not simulation.at_trading_post(keeper):
		return
	trading_keeper = keeper
	trading_post.title_label.text = "Торговый двор" if keeper.home_city > 0 else "Торговый пост"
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
	alchemy_buttons.clear()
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
	var title := Label.new()
	title.text = "Алхимические мануалы и рецепты"
	market_goods.add_child(title)
	for id in Alchemy.stock(market_city):
		var button := Button.new()
		configure_offer(button, "", buy_alchemy.bind(id), market_goods)
		alchemy_buttons[id] = button

func buy_alchemy(id: int) -> void:
	simulation.buy_alchemy(market_city, id)
	refresh()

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
		if simulation.news.unread:
			summary_tab.button_pressed = true
		world_log.open()
		log_revision = -1
		refresh_world_log()

func refresh_world_log() -> void:
	if not world_log.visible or log_revision == simulation.world_events_revision:
		return
	log_revision = simulation.world_events_revision
	event_text.bbcode_enabled = summary_tab.button_pressed
	if summary_tab.button_pressed:
		simulation.news.unread = false
		var summary := simulation.news.summary
		if summary.is_empty():
			summary = "Здесь появятся итоги медитации или пропуска времени."
		else:
			summary = format_summary(summary)
		if event_text.text != summary:
			event_text.text = summary
			event_text.scroll_to_line(0)
		return
	if contacts.button_pressed:
		refresh_contacts()
		return
	var events := simulation.world_events.duplicate()
	events.reverse()
	event_text.text = "\n\n".join(events) if not events.is_empty() else "Здесь будут появляться события этого мира."
	event_text.scroll_to_line(0)

func format_summary(summary: String) -> String:
	var sections := summary.replace("[", "[lb]").split("\n\n")
	for index in sections.size():
		var section := sections[index]
		var title := section.get_slice("\n", 0)
		if index == 0 or title in ["Знакомые", "В уезде", "Область Журавля"]:
			sections[index] = "[color=#e4cda2]%s[/color]" % title + section.substr(title.length())
	return "\n\n".join(sections)

func refresh_contacts() -> void:
	var people: Array[TownResident] = []
	for person in simulation.society.all_people:
		if person.memory.visits > 0:
			people.append(person)
	people.sort_custom(func(a: TownResident, b: TownResident) -> bool: return a.memory.last_day > b.memory.last_day)
	var entries := PackedStringArray()
	for person in people:
		var memory := person.memory
		var entry := "%s · %s · %s" % [person.person_name, person.role if person.alive else "Погиб", simulation.society.ties.title(person)]
		if memory.first_day == memory.last_day:
			entry += "\nДень %d · Первая встреча" % memory.first_day
		else:
			entry += "\nЗнакомы с %d-го дня · Последняя встреча в день %d" % [memory.first_day, memory.last_day]
		entry += "\n" + simulation.society.ties.description(simulation.society,person)
		var history := memory.history()
		if not history.is_empty():
			entry += "\n" + history
		if person.alive and memory.ferry == TownResident.Memory.Ferry.HELPED:
			entry += "\nПосле изучения мануала попутчик обещал урок."
		var id := simulation.society.all_people.find(person)
		if simulation.news.by_person.has(id):
			entry += "\n" + simulation.news.by_person[id].text
		entries.append(entry)
	var content := "\n\n".join(entries) if not entries.is_empty() else "Подойди к жителю и нажми E, чтобы познакомиться."
	if event_text.text != content:
		event_text.text = content
		event_text.scroll_to_line(0)

func close_top() -> void:
	for index in range(get_child_count() - 1, -1, -1):
		var window := get_child(index) as FloatingPanel
		if window.visible:
			window.hide()
			return

func fit(bounds: Rect2) -> void:
	# Keep the time controls clear of the journals and the tall shop window.
	var log_bounds := bounds.grow_individual(0, -32, 0, 0)
	scroll.fit(log_bounds)
	journal.set_workspace(log_bounds)
	supplies.set_workspace(log_bounds)
	trading_post.set_workspace(bounds)
	event_text.custom_minimum_size.y = clampf(log_bounds.size.y - 110.0, 56.0, 253.0)
	world_log.set_workspace(log_bounds)
	fit_market()

func fit_market() -> void:
	var available := maxf(76.0, supplies.workspace.size.y - 183.0)
	var page := herb_list if herb_list.visible else market_rows
	market_scroll.custom_minimum_size.y = minf(page.get_combined_minimum_size().y, available)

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
		journal.title_label.text = "Свиток ученика" if simulation.admission.joined else "Свиток странника"
		scroll.refresh()
	refresh_world_log()
	if trading_post.visible:
		refresh_trading_post()
	if not supplies.visible or market_city < 0:
		return
	var available := simulation.at_market(market_city)
	if herb_list.visible:
		refresh_herb_trade(available)
	else:
		refresh_goods(available)
	if available:
		vendor_notice.text = herb_feedback if herb_list.visible else simulation.hero_notice
		if herb_list.visible and herb_feedback.is_empty():
			vendor_notice.text = "Чем меньше запас, тем выше цена." if simulation.herb_contract < 0 else "В продаже учтены и травы для заказа."
	else:
		vendor_notice.text = "Подойди к алхимику." if simulation.has_alchemist(market_city) else "Алхимик сейчас недоступен."
	vendor_notice.visible = not vendor_notice.text.is_empty()
	fit_market()

func refresh_goods(available: bool) -> void:
	var hero := simulation.hero
	market_balance.text = "Твоё серебро · %d" % simulation.silver
	for offer in simulation.market.offers(market_city):
		var label: Label = offer_labels[offer.id]
		var button: Button = offer_buttons[offer.id]
		button.text = "Купить · %d" % offer.price
		var owned: bool = offer.kind == &"manual" and (simulation.scrolls[offer.index] > 0 or hero.manual_levels[offer.index] > 0)
		if offer.kind == &"longevity":
			label.text = Alchemy.title(Alchemy.LONGEVITY + offer.index) + "\n" + simulation.hero_life.pill_text(offer.index, hero)
		elif offer.kind != &"manual":
			label.text = Alchemy.title(offer.index + (Alchemy.MEDICINES if offer.kind == &"pill" else 0))
		else:
			label.text = "Мануал «%s»" % offer.name
			label.text += "\n" + hero.traits.practice_text(offer.index, false)
		if market_city > 0 and offer.id == &"medicine_0":
			label.text += "\nДефицит" if offer.price > Market.IMPORT_PRICE else "\nИз Белого Журавля"
			label.text += "\nЖдём поставку" if offer.stock == 0 else "\nВ наличии · %d" % offer.stock
		elif offer.stock >= 0:
			label.text += "\nВ наличии · %d" % offer.stock
		button.disabled = not available or owned or not simulation.market.can_buy(market_city, offer.id, simulation.silver)
		button.tooltip_text = "Уже есть" if owned else ""
		if offer.id == Market.INSIGHT_OFFER:
			var gain := hero.insight_value(int(simulation.elapsed / Simulation.SECONDS_PER_DAY))
			label.text += "\nСледующая · +%d познания" % gain if gain > 0 else "\nБез эффекта до полуночи"
			button.tooltip_text = Market.INSIGHT_HELP
		elif offer.kind == &"medicine":
			var resource := "ци" if Market.is_qi_medicine(offer.index) else "здоровья"
			button.tooltip_text = "Восстанавливает до %.0f %s" % [Market.MEDICINE_AMOUNTS[offer.index], resource]
	for id: int in alchemy_buttons:
		var price := simulation.alchemy_price(id)
		var known := simulation.owns_alchemy_item(id)
		var button: Button = alchemy_buttons[id]
		var caption: String = Alchemy.title(id) if id >= 0 else Simulation.Cultivation.MANUALS[Simulation.Cultivation.ALCHEMY_BOOKS[-id - 1]].name
		button.text = "%s · %s" % [caption, "Уже есть" if known else str(price)]
		button.tooltip_text = "Рецепт · " + Alchemy.requirements(id, simulation.ingredients()) if id >= 0 else "Мануал · изучить в рюкзаке"
		button.disabled = known or not available or simulation.silver < price
	sell_import.visible = market_city > 0
	if sell_import.visible:
		sell_import.text = "Продать лечебную пилюлю · +%d" % simulation.market.freight_bid(0, market_city)
		sell_import.disabled = not available or simulation.medicines[0] == 0 or not simulation.market.accepts_freight(market_city)
		sell_import.tooltip_text = "У тебя · %d. Цена меняется после поставки." % simulation.medicines[0]
		if not simulation.market.accepts_freight(market_city):
			sell_import.text = "Закупка пилюль приостановлена"
			sell_import.tooltip_text = "Лавка заполнена или не хватает серебра."
	refresh_core_recipe(available)
	refresh_herb_job(available)
	treatment.visible = market_city == 0 and hero.injured
	treatment.disabled = not available

func open_ore_market() -> void:
	trading_post.hide()
	open_page(Scroll.Page.EQUIPMENT)
	scroll.paper_scroll.scroll_vertical = 0

func refresh_trading_post() -> void:
	var available := simulation.at_trading_post(trading_keeper)
	trade_balance.text = "Твоё серебро · %d" % simulation.silver
	for item in trade_buttons:
		var button := trade_buttons[item]
		var count := simulation.beast_materials[item]
		button.text = "%s ×%d · Продать за %d" % [BeastLoot.NAMES[item], count, Market.HUNT_PRICES[item]]
		button.disabled = not available or count <= 0
	for book in forge_books:
		var price: int = Simulation.Cultivation.FORGE_PRICES[book]
		var owned := simulation.scrolls[book] > 0 or simulation.hero.manual_levels[book] > 0
		forge_books[book].text = "%s · %s" % [Simulation.Cultivation.MANUALS[book].name,"Есть" if owned else str(price)]
		forge_books[book].disabled = owned or not available or simulation.silver < price
	trade_notice.text = trade_feedback if available else "Подойди к смотрителю торгового поста."
	trade_notice.visible = not trade_notice.text.is_empty()

func buy_forge_book(book: int) -> void:
	if simulation.buy_forge_book(trading_keeper,book):
		trade_feedback = simulation.hero_notice
	refresh()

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
	var artisan := simulation.market.artisans[market_city]
	var ready := simulation.market.can_brew(market_city, 6)
	if artisan != null:
		core_recipe.text += "\nМастерство %d · успех %d%%" % [artisan.alchemy.skill, artisan.alchemy.chance(6, artisan.alchemy_level()) if ready else 0]
	core_pill_button.disabled = not available or not ready or core_count <= 0 or lotus_count + shop_lotus <= 0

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
	root_job_button.hide()
	mint_job_button.hide()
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
			var button := job_button
			if kind == Market.Job.LOTUS:
				button = lotus_job_button
			elif kind == Market.Job.ROOT:
				button = root_job_button
			elif kind == Market.Job.MOON_MINT:
				button = mint_job_button
			button.visible = available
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

func sell_healing_pill() -> void:
	simulation.sell_import()
	refresh()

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

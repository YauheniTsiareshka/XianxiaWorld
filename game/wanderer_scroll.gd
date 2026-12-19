extends HBoxContainer

const Roster = preload("res://crane_settlements.gd")

signal page_changed
signal cast_started
signal aim_requested(ability_id: int)

const Cultivation = preload("res://cultivation_state.gd")
const Market = preload("res://region_market.gd")
const BeastLoot = preload("res://beast_loot.gd")
const HeroAbilities = preload("res://hero_abilities.gd")
const Simulation = preload("res://world_simulation.gd")
const Style = preload("res://wanderer_scroll_style.gd")
const HerbArt = preload("res://raster_art.gd")
const RasterArt = preload("res://raster_art.gd")
const WIDTH := 846.0
const Mountains = preload("res://mountain_sites.gd")
const MountainView = preload("res://mountain_view.gd")
const Alchemy = preload("res://alchemy.gd")
var recipe_selection := 0
var recipe_buttons: Array[Button] = []
var brewing_title := Label.new()
var brewing_detail := Label.new()
var brew_button := Button.new()
const MEDICINE_TINTS := [Color("a25f4d"), Color("53878c"), Color("ad3e45"), Color("4261a6"), Color("aa7bca")]

const Gear = Cultivation.Equipment
const Workshops = Simulation.Society.Workshops
var equipment_status := Label.new()
var equipment_summary := Label.new()
var gear_buttons: Array[Button] = []
var gear_detail := Label.new()
var gear_title := Label.new()
var gear_add := Button.new()
var gear_remove := Button.new()
var forge := Button.new()
var gear_selected := 0
const Mines = Simulation.Mines
const Smithies = Simulation.Society.Smithies
var forge_market: GridContainer
var smith_name := Label.new()
var smith_choice := OptionButton.new()
var smith_info := Label.new()
var smith_status := Label.new()
var smith_buy := Button.new()
var smith_order := Button.new()
var smith_supply := Button.new()
var ore_panel: VBoxContainer
var ore_choice := OptionButton.new()
var ore_info := Label.new()
var buy_ore := Button.new()
var sell_ore := Button.new()

enum Page { ATTRIBUTES, BACKPACK, TECHNIQUES, ABILITIES, ALCHEMY, EQUIPMENT }

const PAGE_TITLES := ["Характеристики", "Рюкзак", "Техники", "Умения", "Алхимия", "Экипировка"]
const PAGE_MARKS := ["◇", "▣", "▤", "✧", "◉", "◆"]

var simulation: Simulation
var current_page := Page.ATTRIBUTES
var page_buttons: Array[Button] = []
var pages: Array[VBoxContainer] = []
var columns: Array[GridContainer] = []
var paper_scroll := ScrollContainer.new()
var page_title := Label.new()
var notice := Label.new()
var serif := SystemFont.new()

var portrait := TextureRect.new()
var rank_title := Label.new()
var rank_steps := ProgressBar.new()
var stat_values: Array[Label] = []
var health_text := Label.new()
var health_bar := ProgressBar.new()
var qi_text := Label.new()
var qi_bar := ProgressBar.new()
var active_text := Label.new()
var affinity_text := Label.new()
var lifespan_text := Label.new()
var sect_card: VBoxContainer
var sect_rank := Label.new()
var sect_progress := ProgressBar.new()
var sect_task := Label.new()
var practice_text := Label.new()
var practice_bar := ProgressBar.new()
var meditation := Button.new()
var natural_attempt := Button.new()
var assisted_attempt := Button.new()
var failure_warning := Label.new()
var fatal_attempt := ConfirmationDialog.new()

var bag_items: Array[Dictionary] = []
var occupied_slots: Array[int] = []
var bag_slots: Array[Button] = []
var slot_counts: Array[Label] = []
var selected_item := -1
var bag_count := Label.new()
var bag_silver := Label.new()
var bag_icon := TextureRect.new()
var bag_title := Label.new()
var bag_detail := Label.new()
var bag_action := Button.new()

var selected_technique := 0
var technique_buttons: Array[Button] = []
var technique_title := Label.new()
var technique_detail := Label.new()
var technique_progress := ProgressBar.new()
var technique_abilities := Label.new()
var activate_technique := Button.new()

var selected_ability := 0
var ability_buttons: Array[Button] = []
var ability_icons: Array[Texture2D] = []
var locked_icon: Texture2D
var ability_count := Label.new()
var ability_title := Label.new()
var ability_detail := Label.new()
var mastery_bar := ProgressBar.new()
var ability_cast := Button.new()
var ability_meditate := Button.new()
var ability_status := Label.new()
var ability_source := Button.new()

func _ready() -> void:
	theme = Style.make_theme()
	serif.font_names = PackedStringArray(["Georgia", "Times New Roman", "DejaVu Serif"])
	add_theme_constant_override("separation", 10)
	var sidebar := make_panel(self, Style.BINDING, 8)
	sidebar.add_theme_constant_override("separation",4)
	var binding := sidebar.get_parent() as PanelContainer
	binding.custom_minimum_size.x = 166
	binding.size_flags_horizontal = Control.SIZE_FILL
	for index in PAGE_TITLES.size():
		var tab := make_choice("%s  %s" % [PAGE_MARKS[index], PAGE_TITLES[index]], sidebar, show_page.bind(index))
		tab.custom_minimum_size.y = 32
		page_buttons.append(tab)
	var trees := RasterArt.horizontal_frames("res://art/coastal-trees.png", 2)
	if not trees.is_empty():
		var illustration := TextureRect.new()
		illustration.texture = trees[1]
		illustration.size_flags_vertical = Control.SIZE_EXPAND_FILL
		illustration.modulate.a = 0.46
		illustration.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		illustration.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		sidebar.add_child(illustration)

	var sheet := make_panel(self, Style.PAPER, 13)
	sheet.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var heading := HBoxContainer.new()
	sheet.add_child(heading)
	label_in(heading, page_title, "", 28, true)
	page_title.autowrap_mode = TextServer.AUTOWRAP_OFF
	page_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var stamp := PanelContainer.new()
	stamp.custom_minimum_size.x = 32
	stamp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	stamp.add_theme_stylebox_override("panel", Style.box(Style.PAPER, Color("9d543f"), 3))
	heading.add_child(stamp)
	var seal := Label.new()
	label_in(stamp, seal, "印", 19, true)
	seal.autowrap_mode = TextServer.AUTOWRAP_OFF
	seal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	seal.add_theme_color_override("font_color", Color("9d543f"))
	sheet.add_child(HSeparator.new())
	paper_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	paper_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	paper_scroll.follow_focus = true
	sheet.add_child(paper_scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	paper_scroll.add_child(content)
	for index in PAGE_TITLES.size():
		var page := VBoxContainer.new()
		page.add_theme_constant_override("separation", 10)
		content.add_child(page)
		pages.append(page)
	label_in(sheet, notice, "", 12)
	notice.add_theme_color_override("font_color", Style.MUTED)
	build_attributes(pages[Page.ATTRIBUTES])
	build_backpack(pages[Page.BACKPACK])
	build_techniques(pages[Page.TECHNIQUES])
	build_abilities(pages[Page.ABILITIES])
	build_alchemy(pages[Page.ALCHEMY])
	build_equipment(pages[Page.EQUIPMENT])
	show_page(Page.ATTRIBUTES)

func fit(workspace: Rect2) -> void:
	custom_minimum_size.y = clampf(workspace.size.y - 78.0, 175.0, 420.0)
	for grid in columns:
		grid.columns = 1 if workspace.size.x < 670.0 else 2

func show_page(index: int) -> void:
	var changed := current_page != index
	current_page = index as Page
	page_title.text = PAGE_TITLES[index]
	for page in pages.size():
		pages[page].visible = page == index
		page_buttons[page].set_pressed_no_signal(page == index)
	if changed:
		paper_scroll.scroll_vertical = 0
	refresh()
	page_changed.emit()

func refresh() -> void:
	if simulation == null:
		return
	var hero := simulation.hero
	notice.text = simulation.hero_notice
	notice.visible = not notice.text.is_empty()
	match current_page:
		Page.ATTRIBUTES: refresh_attributes(hero)
		Page.BACKPACK: refresh_backpack(hero)
		Page.TECHNIQUES: refresh_techniques(hero)
		Page.ABILITIES: refresh_abilities(hero)
		Page.ALCHEMY: refresh_alchemy(hero)
		Page.EQUIPMENT: refresh_equipment(hero)

func build_equipment(page: VBoxContainer) -> void:
	forge_market = split(page)
	var smith := make_panel(forge_market,Style.PAPER)
	label_in(smith,smith_name,"",17,true)
	smith.add_child(smith_choice)
	for id in Smithies.BASIC+[1,2,3,4]:
		smith_choice.add_item(Gear.NAMES[id],id)
	smith_choice.select(0)
	smith_choice.item_selected.connect(func(_i): smith_status.text = ""; refresh())
	label_in(smith,smith_info,"",15)
	for button in [smith_buy,smith_order]:
		button.custom_minimum_size.y = 36
		smith.add_child(button)
		button.pressed.connect(smith_purchase.bind(button == smith_order))
	label_in(smith,smith_status,"",15,true)
	ore_panel = make_panel(forge_market,Style.INSET)
	label_in(ore_panel,ore_info,"",15,true)
	ore_panel.add_child(ore_choice)
	for i in Mines.NAMES.size():
		ore_choice.add_item(Mines.ROMAN[i]+" · "+Mines.NAMES[i])
	ore_choice.select(0)
	ore_choice.item_selected.connect(func(_id): refresh())
	for button in [buy_ore,sell_ore]:
		button.custom_minimum_size.y = 34
		ore_panel.add_child(button)
		button.pressed.connect(exchange_ore.bind(button == buy_ore))
	ore_panel.add_child(smith_supply)
	smith_supply.pressed.connect(supply_smith)
	var header := make_panel(page,Style.INSET)
	label_in(header,equipment_status,"",17,true)
	label_in(header,equipment_summary,"",15)
	var grid := split(page)
	var items := make_panel(grid,Style.PAPER)
	var detail := make_panel(grid,Style.INSET)
	gear_buttons.resize(Gear.NAMES.size())
	for i in range(Gear.SWORDS)+[Gear.CRANE,Gear.MIRROR,Gear.FEATHER,Gear.WINTER_HEART,Gear.FANG]+range(Gear.SWORDS,Gear.CRANE):
		if i == 0 or i == Gear.FEATHER:
			label_in(items,Label.new(),"АРТЕФАКТЫ" if i == 0 else "РЕЛИКВИИ",13,true)
		var choice := make_choice("",items,select_gear.bind(i))
		var tint: Color = Style.TINTS[Gear.STAGE[i]]
		choice.icon = Style.ability_icon(Cultivation.AbilityType.ATTACK,tint) if i in Gear.ACTIVE else Style.item_icon(false,tint)
		choice.add_theme_font_size_override("font_size",15)
		gear_buttons[i] = choice
	label_in(detail,gear_title,"",20,true)
	label_in(detail,gear_detail,"",15)
	for button in [gear_add,gear_remove,forge]:
		button.custom_minimum_size.y = 39
		button.add_theme_font_size_override("font_size",16)
		detail.add_child(button)
	gear_add.text = "Надеть"
	gear_add.pressed.connect(toggle_gear.bind(true))
	gear_remove.text = "Снять"
	gear_remove.pressed.connect(toggle_gear.bind(false))
	forge.icon = Style.forge_icon(Color("c87834"))
	forge.pressed.connect(forge_selected)
	label_in(detail,Label.new(),"Летающие мечи создают во всех областях. Местные рецепты — «Духовный журавль» и «Перо белого журавля».",14)

func select_gear(id: int) -> void:
	gear_selected = id
	refresh()

func toggle_gear(put_on: bool) -> void:
	var c := simulation.hero
	if c.breaking_through() or c.hp <= 0.0:
		return
	var ok := c.gear.equip(c,gear_selected) if put_on else c.gear.remove(c,gear_selected)
	if ok:
		simulation.hero_notice = ("Надето · " if put_on else "Снято · ") + Gear.NAMES[gear_selected]
	else:
		simulation.hero_notice = c.gear.blocked(c,gear_selected) if put_on else "Сначала освободи духовное сознание."
	refresh()

func forge_selected() -> void:
	simulation.craft_equipment(gear_selected)
	refresh()

func exchange_ore(buying: bool) -> void:
	simulation.trade_ore(ore_choice.selected,buying)
	refresh()

func refresh_ore() -> void:
	var side := simulation.ore_market()
	forge_market.visible = side >= 0
	if side < 0:
		return
	var kind := ore_choice.selected
	var store := simulation.society.mines
	var price := store.ask(side,kind)
	var bid := store.bid(side,kind)
	var unit := "серебра" if side < Roster.CITY_COUNT else "заслуг"
	var wallet := simulation.silver if side < Roster.CITY_COUNT else simulation.merit_balance()
	ore_info.text = "Руда · на складе %d · у тебя %d\nБаланс · %d %s" % [store.stock[side][kind],simulation.ore[kind],wallet,unit]
	var shops := simulation.society.smithies
	var orders := PackedStringArray()
	for i in 2:
		var count := shops.shortage(simulation.society,side,i)
		if count > 0:
			orders.append("%s ×%d" % [Mines.NAMES[i],count])
	ore_info.text += "\nЗаказ кузницы · " + (", ".join(orders) if not orders.is_empty() else "руды хватает")
	var bag := shops.materials[side]
	ore_info.text += "\nЗапас кузницы · клыки %d, шкуры %d" % [Workshops.fangs(bag),Workshops.hides(bag)]
	smith_supply.visible = side >= Roster.CITY_COUNT
	if smith_supply.visible:
		var teeth := mini(Workshops.fangs(simulation.beast_materials),maxi(0,4-Workshops.fangs(bag)))
		var hides := mini(Workshops.hides(simulation.beast_materials),maxi(0,2-Workshops.hides(bag)))
		smith_supply.disabled = teeth+hides == 0
		smith_supply.text = "Сдать клыки ×%d, шкуры ×%d · +%d" % [teeth,hides,3*teeth+5*hides]
	refresh_smith(side,wallet,unit)
	buy_ore.text = "Купить 1 · %d %s" % [price,unit] if price else "На складе нет руды"
	buy_ore.disabled = price == 0 or price > wallet
	sell_ore.text = "Сдать 1 · +%d %s" % [bid,unit] if bid else "Склад не принимает"
	sell_ore.disabled = bid == 0 or simulation.ore[kind] <= 0

func smith_purchase(custom: bool) -> void:
	if simulation.smith_trade(smith_choice.get_selected_id(),custom):
		smith_status.text = simulation.hero_notice
	refresh()

func supply_smith() -> void:
	if simulation.supply_smith():
		smith_status.text = simulation.hero_notice
	refresh()

func refresh_smith(side: int,wallet: int,unit: String) -> void:
	var s := simulation.society
	var master := Smithies.smith(s,side)
	var id := smith_choice.get_selected_id()
	var available := s.smithies.shelf[side][id] > 0
	var price := Smithies.price(side,id)
	var fee := Smithies.fee(side,id)
	var chance := Workshops.chance(master.cultivation,id) if master != null else 0
	var busy := simulation.hero.breaking_through() or master == null
	smith_name.text = "Кузнец · "+master.person_name if master != null else "Кузнец отсутствует"
	smith_info.text = Gear.description(id)+"\nУ тебя · %d\nСвои материалы · " % simulation.hero.gear.owned[id]
	smith_info.text += Workshops.requirements(id,simulation.beast_materials,simulation.ore)
	smith_info.text += "\nПри неудаче материалы и плата сгорают." if chance else "\nМастер пока не может изготовить этот предмет."
	smith_buy.text = "Купить готовое · %d %s" % [price,unit] if available else ("Распродано" if price else "Только под заказ")
	smith_buy.disabled = busy or not available or wallet < price
	smith_order.text = "Заказать · %d %s · %d%%" % [fee,unit,chance]
	smith_order.disabled = busy or wallet < fee or not Workshops.can_forge(s.region_at(master.point),master.cultivation,simulation.beast_materials,id,simulation.ore)

func refresh_equipment(c: Cultivation) -> void:
	var local_region:=simulation.region_at(simulation.hero_point)
	refresh_ore()
	var g := c.gear
	equipment_status.text = "Духовное сознание  %d / %d     Артефакты  %d / %d     Реликвии  %d / %d" % [
		g.used,c.consciousness(),g.active_count,Gear.SLOTS,g.relics,Gear.RELICS]
	equipment_summary.text = "Надето · " + g.summary() if g.active_count+g.relics > 0 else "Нет снаряжения"
	if g.owned[gear_selected] == 0 and (not Workshops.permitted(local_region,gear_selected) or Gear.STAGE[gear_selected] > c.realm()):
		gear_selected = 0
	for i in gear_buttons.size():
		var button := gear_buttons[i]
		button.visible = g.owned[i] > 0 or (Workshops.permitted(local_region,i) and Gear.STAGE[i] <= c.realm()) or i == gear_selected
		button.text = ("✓ " if g.worn[i] > 0 else "") + Gear.NAMES[i] + (" ×%d" % g.owned[i] if g.owned[i] else " · рецепт")
		button.tooltip_text = Gear.NAMES[i] + "\n" + Gear.description(i)
		button.set_pressed_no_signal(i == gear_selected)
	var id := gear_selected
	var reason := g.blocked(c,id)
	var busy := c.hp <= 0.0 or c.breaking_through()
	gear_add.disabled = busy or not reason.is_empty()
	gear_remove.visible = g.worn[id] > 0
	gear_remove.disabled = busy
	gear_title.text = Gear.NAMES[id]
	var info := PackedStringArray([Cultivation.STAGES[Gear.STAGE[id]],Gear.description(id),
		"Надето %d · В сумке %d" % [g.worn[id],g.owned[id]-g.worn[id]]])
	if not reason.is_empty() and g.owned[id] > g.worn[id]:
		info.append(reason)
	if c.active_manual < 0 and g.owned[id] == 0:
		info.append("Сначала изучи технику культивации")
	forge.visible = Workshops.permitted(local_region,id)
	if id in Gear.ACTIVE:
		info.append("Следует за атакой и возвращается. Дальность 14 м · Перерыв 2 с.")
	if forge.visible:
		forge.text = "Создать меч" if id < Gear.SWORDS else ("Создать артефакт" if id in Gear.ACTIVE else "Создать реликвию")
		var craft := c.forging
		var grade: int = Gear.STAGE[id]+1
		var level := c.forge_level()
		var minimum: int = Cultivation.CraftSkill.MIN_LEVEL[grade-1]
		info.append("Создание артефактов · %d" % craft.skill)
		if craft.skill < craft.MAX_SKILL:
			info.append("Опыт %d / %d · за успех +%d" % [craft.experience,craft.target(craft.skill),grade])
		info.append("Освоение ковки · %d   Успех · %d%%" % [level,Workshops.chance(c,id)])
		if level == 0:
			info.append("Книгу ковки можно купить на торговом посту или найти у погибших учеников.")
		elif level < minimum:
			info.append("Нужно освоение ковки %d." % minimum)
		info.append(Workshops.requirements(id,simulation.beast_materials,simulation.ore))
		info.append("При неудаче материалы сгорят.")
		if simulation.current_cave() >= 0:
			info.append("Для изготовления нужно выйти из пещеры.")
		forge.disabled = simulation.current_cave() >= 0 or not Workshops.can_forge(local_region,c,simulation.beast_materials,id,simulation.ore)
	gear_detail.text = "\n".join(info)

func build_alchemy(page: VBoxContainer) -> void:
	var grid := split(page)
	var recipes := make_panel(grid, Style.PAPER)
	var header := Label.new()
	label_in(recipes, header, "РЕЦЕПТЫ · КЛАСС ПИЛЮЛИ", 12)
	for i in Alchemy.RECIPES.size():
		var button := make_choice(Alchemy.title(i), recipes, select_recipe.bind(i))
		button.icon = Style.item_icon(false, Style.TINTS[Alchemy.GRADES[i] - 1])
		recipe_buttons.append(button)
	var detail := make_panel(grid, Style.INSET)
	label_in(detail, brewing_title, "", 19, true)
	label_in(detail, brewing_detail, "", 14)
	brew_button.icon = Style.cauldron_icon(Style.JADE)
	brew_button.pressed.connect(brew_selected)
	detail.add_child(brew_button)

func select_recipe(index: int) -> void:
	recipe_selection = index
	refresh()

func brew_selected() -> void:
	simulation.brew_pill(recipe_selection)
	refresh()

func refresh_alchemy(hero: Cultivation) -> void:
	var craft := hero.alchemy
	var level := hero.alchemy_level()
	var id := recipe_selection
	for i in recipe_buttons.size():
		var button := recipe_buttons[i]
		button.text = Alchemy.title(i) + ("  ✓" if craft.knows(i) else "")
		button.set_pressed_no_signal(i == id)
	brewing_title.text = "Приготовление пилюль"
	var rows := PackedStringArray()
	rows.append("Мастерство %d · опыт %d / %d" % [craft.skill, craft.experience, Alchemy.target(craft.skill)] if craft.skill < 100 else "Мастерство 100 · предел")
	rows.append("Освоение алхимии · %d" % level if level else "Изучи алхимический мануал в рюкзаке.")
	rows.append(Alchemy.title(id))
	if id >= Alchemy.LONGEVITY:
		rows.append(simulation.hero_life.pill_text(id - Alchemy.LONGEVITY, hero))
	rows.append(Alchemy.requirements(id, simulation.ingredients()))
	rows.append("Успех · %d%%   Опыт · +%d" % [craft.chance(id, level), Alchemy.GRADES[id]])
	rows.append("При неудаче ингредиенты сгорят.")
	if not craft.knows(id):
		var city := "Нефритовый" if id in [7, 10] else "Чёрный"
		rows.append("Рецепт продают алхимики всех трёх городов." if id in [0,1,4,8] else "Рецепт можно найти у погибших учеников или купить у алхимика · %s Журавль." % city)
	brewing_detail.text = "\n\n".join(rows)
	var reason := simulation.brewing_blocked(id)
	brew_button.disabled = not reason.is_empty()
	brew_button.text = reason if brew_button.disabled else "Приготовить одну пилюлю"

func build_attributes(page: VBoxContainer) -> void:
	var identity := HBoxContainer.new()
	identity.add_theme_constant_override("separation", 12)
	page.add_child(identity)
	portrait.custom_minimum_size = Vector2(60, 94)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	identity.add_child(portrait)
	var rank := VBoxContainer.new()
	rank.alignment = BoxContainer.ALIGNMENT_CENTER
	rank.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity.add_child(rank)
	label_in(rank, Label.new(), "ЛИЧНЫЙ РАНГ", 11)
	label_in(rank, rank_title, "", 24, true)
	meter(rank, rank_steps, Color("9d683f"), 10.0)
	rank_steps.custom_minimum_size.x = 105.0
	rank_steps.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	label_in(rank, lifespan_text, "", 15, true)
	label_in(rank, affinity_text, "", 13)
	affinity_text.add_theme_color_override("font_color", Style.JADE)
	sect_card = make_panel(page, Style.INSET, 8)
	label_in(sect_card, sect_rank, "", 14, true)
	sect_rank.add_theme_color_override("font_color", Style.JADE)
	meter(sect_card, sect_progress, Style.JADE, Simulation.Merits.INNER_THRESHOLD)
	label_in(sect_card, sect_task, "", 13)
	page.add_child(HSeparator.new())
	var grid := split(page)
	var details := make_panel(grid, Style.INSET)
	var attributes := GridContainer.new()
	attributes.columns = 2
	attributes.add_theme_constant_override("h_separation", 20)
	attributes.add_theme_constant_override("v_separation", 5)
	details.add_child(attributes)
	for caption in ["Атака", "Поглощение", "Потенциал", "Познание", "Скорость познания"]:
		var stat_name := Label.new()
		stat_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label_in(attributes, stat_name, caption)
		var value := Label.new()
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		label_in(attributes, value)
		value.autowrap_mode = TextServer.AUTOWRAP_OFF
		stat_values.append(value)
	details.add_child(HSeparator.new())
	label_in(details, active_text, "", 13)
	var resources := make_panel(grid, Style.PAPER)
	label_in(resources, health_text)
	meter(resources, health_bar, Color("a34a3c"))
	label_in(resources, qi_text)
	qi_text.mouse_filter = Control.MOUSE_FILTER_PASS
	meter(resources, qi_bar, Style.JADE)
	label_in(resources, practice_text, "", 13)
	meter(resources, practice_bar, Color("9d683f"))
	meditation.pressed.connect(toggle_meditation)
	resources.add_child(meditation)
	natural_attempt.pressed.connect(attempt_breakthrough.bind(false))
	assisted_attempt.pressed.connect(attempt_breakthrough.bind(true))
	label_in(resources, failure_warning, "", 14)
	fatal_attempt.title = "Последний шанс"
	fatal_attempt.ok_button_text = "Рискнуть жизнью"
	fatal_attempt.cancel_button_text = "Отложить"
	fatal_attempt.confirmed.connect(start_attempt.bind(false))
	add_child(fatal_attempt)
	resources.add_child(natural_attempt)
	resources.add_child(assisted_attempt)

func attempt_breakthrough(use_pill: bool) -> void:
	if not use_pill and simulation.hero.can_break_through(false) and fatal_risk(simulation.hero):
		fatal_attempt.dialog_text = "Неудача приведёт к смерти и завершит партию.\nШанс успеха · %.0f%%" % (simulation.hero.natural_chance(simulation.hero_lotus() >= 0) * 100)
		fatal_attempt.popup_centered()
		return
	start_attempt(use_pill)

func start_attempt(use_pill: bool) -> void:
	simulation.break_through(use_pill)
	refresh()

func fatal_risk(hero: Cultivation) -> bool:
	var finish_day := int((simulation.elapsed + Cultivation.BREAKTHROUGH_GATHER_TIME) / Simulation.SECONDS_PER_DAY)
	return simulation.hero_life.failure_is_fatal(finish_day, hero)

func injury_risk(hero: Cultivation, use_pill: bool) -> String:
	var risk := hero.failure_injuries(use_pill)
	if risk == Vector2i.ZERO:
		return "Без травм."
	return "Лёгкая травма · %d%%, тяжёлая · %d%%." % [risk.x, risk.y]

func refresh_attributes(hero: Cultivation) -> void:
	rank_title.text = hero.title()
	var day := int(simulation.elapsed / Simulation.SECONDS_PER_DAY)
	lifespan_text.text = simulation.hero_life.description(day, hero) + "\n" + simulation.hero_life.remaining(day, hero)
	if simulation.hero_life.extra_days > 0:
		lifespan_text.text += "\nПродление жизни · +" + Simulation.Life.duration(simulation.hero_life.extra_days)
	if hero.years_lost > 0:
		lifespan_text.text += "\nУтрачено при прорывах · " + Simulation.Life.year_text(hero.years_lost)
	var family := simulation.society.families
	var family_text := family.description(family.hero_name,day)
	if not family_text.is_empty():
		lifespan_text.text += "\n" + family.hero_name + " · " + family_text
	var urgent := simulation.hero_life.last_day(hero) - day <= Simulation.Life.YEAR
	lifespan_text.add_theme_color_override("font_color", Color("982e21") if urgent else Style.JADE)
	rank_steps.value = hero.level()
	stat_values[0].text = "%.0f" % hero.attack()
	stat_values[1].text = "%.0f" % simulation.abilities.effective_absorption(hero)
	stat_values[2].text = "×%.2f" % hero.talent
	stat_values[2].tooltip_text = "Базовый множитель скорости практики. Также влияет на запас здоровья."
	stat_values[3].text = "+%.1f%%" % hero.knowledge_bonus_percent()
	stat_values[4].text = simulation.knowledge_rate_text()
	var has_manual := hero.active_manual >= 0
	var source := Cultivation.ability_manual(simulation.meditation_ability) if simulation.meditation_ability >= 0 else hero.active_manual
	var root: String = hero.traits.root_text(source) if has_manual else hero.traits.ROOTS[hero.traits.root]
	affinity_text.text = "Корень · %s    Место %+.0f%%\nТалант · %s" % [root, simulation.hero_terrain_bonus() * 100.0, hero.traits.gift_text()]
	active_text.text = "Активная техника\n" + Cultivation.MANUALS[hero.active_manual].name if has_manual else "Техника ещё не изучена"
	active_text.text += "\nДуховное сознание · %d / %d" % [hero.gear.used,hero.consciousness()]
	var side := simulation.society.factions.hero
	active_text.text += "\n" + ("Братство свободных душ · Y" if Simulation.Yin.allied(simulation) else "Секта Трупа Инь · Y" if Simulation.Yin.joined(simulation) else (Simulation.Factions.NAMES[side] if side >= 0 else "Вне фракций"))
	sect_card.get_parent().visible = simulation.admission.joined
	sect_progress.visible = simulation.admission.three_branches_member()
	if simulation.admission.three_branches_member():
		var book := simulation.merits
		var total := str(book.earned) if book.inner() else "%d / %d" % [book.earned, Simulation.Merits.INNER_THRESHOLD]
		sect_rank.text = "%s · Заслуги %d · Заработано %s" % [book.title(), book.balance, total]
		sect_progress.value = book.earned
		var job := ""
		if book.task >= 0:
			var info: Dictionary = Simulation.Merits.TASKS[book.task]
			job = "%s · +%d\n" % [info.name, info.reward]
		sect_task.text = "%s · %s\n%s%s" % [Cultivation.MANUALS[simulation.admission.branch].name, simulation.mentor_text(), job, simulation.sect_objective()]
	elif simulation.admission.joined:
		sect_rank.text = "%s · Заслуги %d" % [simulation.admission.sect_name(),simulation.merit_balance()]
		sect_task.text = "Ученик получает 2 заслуги в день. Обмен у главы, старейшины или алхимика."
	elif simulation.admission.pending():
		var location := "на багровой звезде" if simulation.admission.crimson() else "на мозаике секты"
		active_text.text += "\nИспытание · %s\nМедитируй %s (M)" % [Cultivation.MANUALS[simulation.admission.branch].name, location]
	health_text.text = "Здоровье  %.0f / %.0f" % [hero.hp, hero.max_hp()]
	health_bar.max_value = hero.max_hp()
	health_bar.value = hero.hp
	qi_text.text = "Запас ци  %.0f / %.0f" % [hero.qi, hero.max_qi()]
	if has_manual:
		var bonus := simulation.hero_terrain_bonus()
		qi_text.text += "  ·  +%.0f/сут" % hero.purified_qi_rate(1.0, bonus)
		qi_text.tooltip_text = "За сутки медитации здесь\nПриродная ци %.0f → очищенная ци %.0f" % [hero.natural_qi_rate(1.0, bonus), hero.purified_qi_rate(1.0, bonus)]
	else:
		qi_text.tooltip_text = ""
	qi_bar.max_value = hero.max_qi()
	qi_bar.value = hero.qi
	practice_bar.visible = has_manual
	if has_manual:
		show_practice(hero, hero.active_manual, practice_text, practice_bar)
	else:
		practice_text.text = "Изучи мануал в рюкзаке · B"
	if hero.injured:
		practice_text.text = hero.injury.description() + "\nПознание приостановлено · ци до %d%%" % roundi(hero.injury.capacity_multiplier() * 100)
	meditation.text = "Остановить · M" if simulation.hero_meditating else "Медитация · M"
	meditation.disabled = not has_manual or hero.breaking_through()
	natural_attempt.visible = hero.can_break_through(false)
	assisted_attempt.visible = hero.can_break_through()
	var at_lotus := simulation.hero_lotus() >= 0
	failure_warning.visible = natural_attempt.visible
	if failure_warning.visible:
		var fatal := fatal_risk(hero)
		failure_warning.add_theme_color_override("font_color", Color("982e21") if fatal else Style.INK)
		failure_warning.text = "При неудаче подготовка обнулится.\nБез пилюли · "
		failure_warning.text += "смерть и конец партии." if fatal else "−%s жизни. %s" % [Simulation.Life.cost_text(hero), injury_risk(hero, false)]
		if assisted_attempt.visible and hero.chance(at_lotus) >= 1.0:
			failure_warning.text += "\nС пилюлей · гарантированный успех."
		elif assisted_attempt.visible:
			failure_warning.text += "\nС пилюлей · срок жизни сохранится. " + injury_risk(hero, true)
	natural_attempt.text = "Рискнуть без пилюли · %.0f%%" % (hero.natural_chance(at_lotus) * 100.0)
	assisted_attempt.text = "Прорыв с пилюлей · %.0f%%" % (hero.chance(at_lotus) * 100.0)
	if simulation.hero_meditating and simulation.meditation_ability >= 0:
		practice_text.text += "\n" + simulation.meditation_label()

func build_backpack(page: VBoxContainer) -> void:
	make_choice("Артефакты и реликвии  →  Экипировка",page,show_page.bind(Page.EQUIPMENT)).toggle_mode = false
	var grid := split(page)
	var inventory := make_panel(grid, Style.PAPER)
	label_in(inventory, bag_count, "", 12)
	var slots := GridContainer.new()
	slots.columns = 4
	slots.add_theme_constant_override("h_separation", 5)
	slots.add_theme_constant_override("v_separation", 5)
	inventory.add_child(slots)
	build_bag_items()
	for slot in ceili(float(bag_items.size()) / slots.columns) * slots.columns:
		var button := make_choice("", slots, select_item.bind(slot))
		button.name = "Slot%d" % slot
		button.custom_minimum_size = Vector2(36, 38)
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.gui_input.connect(learn_manual_on_double_click.bind(slot))
		bag_slots.append(button)
		var count := Label.new()
		count.mouse_filter = Control.MOUSE_FILTER_IGNORE
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		count.add_theme_font_size_override("font_size", 11)
		button.add_child(count)
		count.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		count.offset_left = -37.0
		count.offset_right = -4.0
		count.offset_top = -19.0
		count.offset_bottom = -2.0
		slot_counts.append(count)
	label_in(inventory, bag_silver)
	bag_silver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var details := make_panel(grid, Style.INSET)
	bag_icon.custom_minimum_size = Vector2(48, 47)
	bag_icon.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	bag_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bag_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	bag_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	details.add_child(bag_icon)
	label_in(details, bag_title, "", 21, true)
	label_in(details, bag_detail)
	bag_action.pressed.connect(use_selected_item)
	details.add_child(bag_action)

func build_bag_items() -> void:
	for index in Cultivation.MANUALS.size():
		bag_items.append({
			"kind": "manual", "index": index,
			"name": "Мануал «%s»" % Cultivation.MANUALS[index].name,
			"icon": Style.manual_icon(index),
		})
	for index in Cultivation.PILLS.size():
		bag_items.append({
			"kind": "pill", "index": index,
			"name": Alchemy.title(index + Alchemy.MEDICINES) if index < 3 else Cultivation.PILLS[index], "icon": Style.item_icon(false, Style.TINTS[index]),
		})
	for index in Market.MEDICINE_NAMES.size():
		bag_items.append({
			"kind": "medicine", "index": index,
			"name": Alchemy.title(index), "icon": Style.item_icon(false, MEDICINE_TINTS[index]),
		})
	for index in Market.HERB_NAMES.size():
		bag_items.append({"kind": "herb", "index": index, "name": Market.HERB_NAMES[index], "icon": HerbArt.herb_frame(index)})
	for index in Mines.NAMES.size():
		bag_items.append({"kind":"ore","index":index,"name":Mines.ROMAN[index]+" · "+Mines.NAMES[index],
			"icon":Style.ore_icon(Mines.TINT[index])})
	for index in BeastLoot.NAMES.size():
		bag_items.append({"kind": "beast_material", "index": index, "name": BeastLoot.NAMES[index],
			"icon": Style.beast_material_icon(index)})

	for index in Mountains.HERBS.size():
		bag_items.append({"kind": "spirit_herb", "index": index, "name": Mountains.HERBS[index],
			"icon": MountainView.sprite(index + 2)})

	for i in 5:
		var caption: String = Alchemy.title(Alchemy.LONGEVITY + i) if i < 3 else Alchemy.RARE[i-3]
		bag_items.append({"kind": "longevity", "index": i, "name": caption,
			"icon": Style.item_icon(false, Style.TINTS[i + 2])})

	for kind in Simulation.Society.Specialties.NAMES.size():
		var tint := Color("9bb9d6") if kind == 0 else Color("49dfa9")
		bag_items.append({"kind":"ware","index":kind,"name":Simulation.Society.Specialties.NAMES[kind],"icon":Style.ore_icon(tint)})

func refresh_backpack(hero: Cultivation) -> void:
	occupied_slots.clear()
	for item_id in bag_items.size():
		var item := bag_items[item_id]
		if quantity(item, hero) > 0:
			occupied_slots.append(item_id)
	if not occupied_slots.has(selected_item):
		selected_item = -1 if occupied_slots.is_empty() else occupied_slots[0]
	bag_count.text = "ПРЕДМЕТЫ   ·   Ячеек занято: %d" % occupied_slots.size()
	bag_silver.text = "Серебро · %d" % simulation.silver
	for slot in bag_slots.size():
		var button := bag_slots[slot]
		var occupied := slot < occupied_slots.size()
		button.disabled = not occupied
		button.set_pressed_no_signal(occupied and occupied_slots[slot] == selected_item)
		if not occupied:
			button.icon = null
			button.text = "·"
			button.tooltip_text = ""
			slot_counts[slot].hide()
			continue
		var item := bag_items[occupied_slots[slot]]
		var count := quantity(item, hero)
		button.icon = item.icon
		button.text = "♧" if item.kind == "herb" else ""
		slot_counts[slot].text = "×%d" % count
		slot_counts[slot].visible = count > 1
		button.tooltip_text = "%s ×%d" % [item.name, count]
	bag_icon.hide()
	bag_action.hide()
	if selected_item < 0:
		bag_title.text = "Рюкзак пуст"
		bag_detail.text = ""
		return
	var item := bag_items[selected_item]
	var index: int = item.index
	bag_icon.texture = item.icon
	bag_icon.visible = bag_icon.texture != null
	bag_title.text = "%s ×%d" % [item.name, quantity(item, hero)]
	bag_action.visible = item.kind in ["manual", "pill", "medicine", "spirit_herb"] or (item.kind == "longevity" and index < 3)
	match item.kind:
		"longevity":
			if index < 3:
				bag_detail.text = simulation.hero_life.pill_text(index, hero) + "\nПрибавка сохраняется после прорыва. Следующая доза вдвое слабее."
				bag_action.text = "Принять"
				bag_action.disabled = simulation.hero_life.gain(index, hero) == 0 or hero.breaking_through() or hero.hp <= 0
			else:
				bag_detail.text = "Редкий ингредиент для пилюль долголетия. Можно продать алхимику."
		"spirit_herb":
			bag_detail.text = "Редкое духовное растение. " + Mountains.DESCRIPTIONS[index]
			bag_action.text = "Применить"
			bag_action.disabled = not simulation.can_consume_spirit(index)
		"manual":
			bag_detail.text = "Открывает технику «%s». Двойной щелчок по книге — изучить." % Cultivation.MANUALS[index].name
			bag_detail.text += "\nПрактика · " + hero.traits.practice_text(index, false)
			bag_action.text = "Изучить мануал"
			bag_action.disabled = false
		"pill":
			bag_detail.text = "Для перехода на стадию «%s».\nТребуется %s, уровень 10 и %.0f познания для прорыва." % [
				Cultivation.STAGES[index + 1], Cultivation.STAGES[index], Cultivation.breakthrough_cost(index),
			]
			bag_action.text = "Применить"
			bag_action.disabled = hero.realm() != index or not hero.can_break_through()
			if hero.realm() == index and hero.at_realm_boundary() and not hero.awaiting_breakthrough():
				bag_detail.text += "\n" + hero.manual_requirement()
			if not bag_action.disabled:
				bag_detail.text += "\nШанс прорыва %.0f%%. При неудаче подготовка обнулится, срок жизни сохранится. %s" % [hero.chance(simulation.hero_lotus() >= 0) * 100.0, injury_risk(hero, true)]
		"medicine":
			bag_action.text = "Принять пилюлю"
			if index == Market.INSIGHT:
				bag_detail.text = Market.INSIGHT_HELP
				var day := int(simulation.elapsed / Simulation.SECONDS_PER_DAY)
				bag_action.disabled = not hero.can_take_insight(day)
				if hero.insight_value(day) == 0:
					bag_detail.text += "\nБез эффекта до полуночи."
				elif not bag_action.disabled:
					bag_action.text = "Принять · +%d познания" % hero.insight_value(day)
				else:
					bag_detail.text += "\nСейчас познание недоступно."
			elif Market.is_qi_medicine(index):
				bag_detail.text = "Восстанавливает до %.0f ци. Каждый приём пилюли ци уменьшает восстановление от следующей на %d п. п. Перерыв в %.0f игровых часов сбрасывает штраф." % [
					Market.MEDICINE_AMOUNTS[index], Market.QI_PENALTY_PERCENT, Market.QI_TOLERANCE_HOURS,
				]
				bag_action.disabled = hero.hp <= 0.0 or hero.qi >= hero.max_qi()
			else:
				bag_detail.text = "Лечит травму и восстанавливает до %.0f здоровья." % Market.MEDICINE_AMOUNTS[index]
				bag_action.disabled = hero.hp <= 0.0 or (not hero.injured and hero.hp >= hero.max_hp())
		"herb":
			bag_detail.text = "Можно сдать алхимику по заказу на травы."
			if index == Market.CORE_LOTUS:
				bag_detail.text += "\nАлхимик Чёрного Журавля варит из лотоса и ядра зверя Пилюлю ядра."
		"ware":
			var buyers := PackedStringArray()
			for city in Simulation.Roster.CITY_COUNT:
				if Simulation.Society.Specialties.product(city) == 1-index:
					buyers.append(Simulation.Town.DESTINATIONS[city])
			bag_detail.text = "Товар для особых ремесленных заказов. В разговоре с торговцем выбери «Товары города»."
			if not buyers.is_empty():
				bag_detail.text += "\nПокупатели · " + ", ".join(buyers) + "\nО закупочных ценах можно узнать в таверне."
		"ore":
			bag_detail.text = "Сырьё для ковки. Торгуй у смотрителя торгового поста или сдавай за заслуги во дворе своей секты через «Экипировку»."
		"beast_material":
			if index == BeastLoot.Item.CORE:
				bag_detail.text = "Алхимик Чёрного Журавля сварит Пилюлю ядра, если есть Звёздный лотос."
			else:
				bag_detail.text = "Смотритель торгового поста Белого Журавля купит за %d серебра." % Market.HUNT_PRICES[index]

func quantity(item: Dictionary, hero: Cultivation) -> int:
	match item.kind:
		"manual": return simulation.scrolls[item.index]
		"pill": return hero.pills[item.index]
		"medicine": return simulation.medicines[item.index]
		"herb": return simulation.herbs[item.index]
		"spirit_herb": return simulation.spirit_herbs[item.index]
		"longevity": return simulation.hero_life.goods[item.index]
		"ware": return simulation.wares[item.index]
		"ore": return simulation.ore[item.index]
		"beast_material": return simulation.beast_materials[item.index]
	return 0

func select_item(slot: int) -> void:
	if slot < occupied_slots.size():
		selected_item = occupied_slots[slot]
		refresh()

func learn_manual_on_double_click(event: InputEvent, slot: int) -> void:
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT or not event.pressed or not event.double_click:
		return
	if slot >= occupied_slots.size() or bag_items[occupied_slots[slot]].kind != "manual":
		return
	bag_slots[slot].accept_event()
	select_item(slot)
	use_selected_item()

func use_selected_item() -> void:
	if selected_item < 0 or not bag_action.visible or bag_action.disabled:
		return
	var item := bag_items[selected_item]
	if item.kind == "manual":
		if simulation.study_scroll(item.index):
			select_technique(item.index)
			return
	elif item.kind == "longevity":
		simulation.consume_longevity(item.index)
	elif item.kind == "spirit_herb":
		simulation.consume_spirit(item.index)
	elif item.kind == "medicine":
		simulation.consume_medicine(item.index)
	elif item.kind == "pill" and simulation.hero.realm() == item.index:
		simulation.break_through()
	refresh()

func build_techniques(page: VBoxContainer) -> void:
	var grid := split(page)
	var learned := make_panel(grid, Style.PAPER)
	for index in Cultivation.MANUALS.size():
		var button := make_choice("", learned, select_technique.bind(index))
		button.icon = Style.manual_icon(index)
		technique_buttons.append(button)
	var detail := make_panel(grid, Style.INSET)
	label_in(detail, technique_title, "", 21, true)
	label_in(detail, technique_detail)
	meter(detail, technique_progress, Color("9d683f"))
	detail.add_child(HSeparator.new())
	label_in(detail, technique_abilities, "", 13)
	activate_technique.text = "Сделать активной"
	activate_technique.pressed.connect(apply_selected_technique)
	detail.add_child(activate_technique)

func refresh_techniques(hero: Cultivation) -> void:
	if selected_technique < 0 or hero.manual_levels[selected_technique] == 0:
		selected_technique = hero.active_manual
	for index in technique_buttons.size():
		var button := technique_buttons[index]
		var manual: Dictionary = Cultivation.MANUALS[index]
		button.visible = hero.manual_levels[index] > 0
		var active := " · Активна" if hero.active_manual == index else ""
		button.text = "%s\nОсвоение %d / %d%s" % [manual.name, hero.manual_levels[index], manual.ceiling, active]
		button.tooltip_text = button.text
		button.set_pressed_no_signal(index == selected_technique)
	technique_progress.visible = selected_technique >= 0
	technique_abilities.visible = selected_technique >= 0
	if selected_technique < 0:
		technique_title.text = "Техники ещё не изучены"
		technique_detail.text = "Изучи мануал в рюкзаке · B"
		activate_technique.hide()
		return
	var manual: Dictionary = Cultivation.MANUALS[selected_technique]
	var realm := Cultivation.realm_of(manual.ceiling)
	technique_title.text = manual.name
	show_practice(hero, selected_technique, technique_detail, technique_progress)
	technique_detail.text = "Предел · %s · Очистка %.0f%%\n%s" % [Cultivation.STAGES[realm], manual.purification * 100.0, technique_detail.text]
	technique_detail.text += "\nПрактика · " + hero.traits.practice_text(selected_technique, false)
	if manual.has("style"):
		technique_detail.text += "\n" + manual.style
	var levels := hero.manual_levels[selected_technique]
	technique_detail.text += "\n+%.1f%% к познанию" % (levels * (1.2 if selected_technique in [Cultivation.SOUL_ALCHEMY,Cultivation.HEAVENLY_FORGE] else 1.0))
	if selected_technique in Cultivation.STAT_BOOKS:
		technique_detail.text += "\n+%d атаки · +%d поглощения" % [levels * manual.attack, levels * manual.absorption]
	var movement_bonus := ("%.1f" % hero.movement_bonus_percent(selected_technique)).replace(".", ",")
	if selected_technique in Cultivation.FORGE_BOOKS:
		technique_detail.text += "\n+%d к духовному сознанию" % (levels * manual.consciousness)
	else:
		technique_detail.text += "\nПассивно · +%s%% к скорости передвижения" % movement_bonus
	if selected_technique == 1:
		technique_detail.text += "\n+%d к поглощению" % hero.ice_absorption_bonus()
	var rows: PackedStringArray = []
	if selected_technique in Cultivation.SOUL_BOOKS:
		rows.append("Братство · за уровень +%d атаки и +%d поглощения"%[manual.attack,manual.absorption])
	if selected_technique==Cultivation.YIN:
		rows.append("Y · Управление слугой\n1 · Нить Инь   11 · Мёртвый заслон\n21 · Шаг из гроба   31 · Обратная печать")
	for kind in manual.abilities.size():
		var id := Cultivation.ability_id(selected_technique, kind)
		var ability := Cultivation.ability_definition(id)
		var state := "открыто" if hero.knows_ability(id) else "с освоения %d" % Cultivation.unlock_at(id)
		rows.append("%s · %s · %s" % [Cultivation.ABILITY_TYPES[kind], ability.name, state])
	if selected_technique in Cultivation.ALCHEMY_BOOKS:
		rows.append("Приготовление пилюль · %d · вкладка «Алхимия»" % hero.alchemy.skill)
	if selected_technique in Cultivation.FORGE_BOOKS:
		rows.append("Создание артефактов · %d · вкладка «Экипировка»" % hero.forging.skill)
	technique_abilities.text = "\n".join(rows)
	activate_technique.visible = hero.active_manual != selected_technique

func select_technique(index: int) -> void:
	selected_technique = index
	show_page(Page.TECHNIQUES)

func apply_selected_technique() -> void:
	simulation.select_hero_manual(selected_technique)
	refresh()

func build_abilities(page: VBoxContainer) -> void:
	var grid := split(page)
	var abilities := make_panel(grid, Style.PAPER)
	label_in(abilities, ability_count, "", 12)
	var hint := Label.new()
	label_in(abilities, hint, "Перетащи активное умение на панель внизу.", 12)
	hint.add_theme_color_override("font_color", Style.MUTED)
	locked_icon = Style.ability_icon(Style.LOCKED, Style.MUTED.lightened(0.2))
	ability_buttons.resize(Cultivation.ABILITY_LAYOUT.size())
	ability_icons.resize(Cultivation.ABILITY_LAYOUT.size())
	for manual_index in Cultivation.MANUALS.size():
		for kind in Cultivation.MANUALS[manual_index].abilities.size():
			var index := Cultivation.ability_id(manual_index, kind)
			var button := make_choice("", abilities, select_ability.bind(index))
			if Cultivation.is_active_ability(index):
				button.set_drag_forwarding(drag_ability.bind(index), Callable(), Callable())
			ability_buttons[index] = button
			ability_icons[index] = Style.technique_ability_icon(index)
	var detail := make_panel(grid, Style.INSET)
	detail.add_theme_constant_override("separation", 4)
	label_in(detail, ability_title, "", 21, true)
	label_in(detail, ability_detail, "", 13)
	meter(detail, mastery_bar, Style.JADE)
	label_in(detail, ability_status, "", 12)
	ability_status.add_theme_color_override("font_color", Style.MUTED)
	ability_cast.text = "Применить"
	ability_cast.pressed.connect(apply_selected_ability)
	detail.add_child(ability_cast)
	ability_meditate.pressed.connect(meditate_on_selected_ability)
	detail.add_child(ability_meditate)
	ability_source.text = "Открыть технику"
	ability_source.pressed.connect(open_ability_source)
	detail.add_child(ability_source)

func refresh_abilities(hero: Cultivation) -> void:
	if selected_ability < 0 or hero.manual_levels[source_manual(selected_ability)] == 0:
		selected_ability = Cultivation.ability_id(hero.active_manual, Cultivation.AbilityType.ATTACK)
	var opened := 0
	var total := 0
	for index in ability_buttons.size():
		var manual_index := source_manual(index)
		var kind := Cultivation.ability_kind(index)
		var button := ability_buttons[index]
		button.visible = hero.manual_levels[manual_index] > 0
		if not button.visible:
			continue
		total += 1
		var unlocked := hero.knows_ability(index)
		var status := "Закрыто"
		if unlocked:
			opened += 1
			status = "Мастерство %d" % hero.ability_mastery(index) if Cultivation.is_active_ability(index) else "Пассивное"
		var ability := Cultivation.ability_definition(index)
		button.text = "%s\n%s · %s" % [ability.name, Cultivation.ABILITY_TYPES[kind], status]
		button.icon = ability_icons[index] if unlocked else locked_icon
		button.set_pressed_no_signal(index == selected_ability)
		var tooltip := Style.ability_tooltip(hero, index, simulation.abilities)
		if button.tooltip_text != tooltip:
			button.tooltip_text = tooltip
	ability_count.text = "ОТКРЫТО %d ИЗ %d" % [opened, total]
	ability_source.visible = selected_ability >= 0
	if selected_ability < 0:
		ability_title.text = "Умений пока нет"
		ability_detail.text = "Приготовление пилюль доступно во вкладке «Алхимия»." if hero.alchemy_level() > 0 else "Изучи мануал, чтобы открыть первый приём."
		mastery_bar.hide()
		ability_cast.hide()
		ability_meditate.hide()
		ability_status.hide()
		return
	var manual_index := source_manual(selected_ability)
	var kind := Cultivation.ability_kind(selected_ability)
	var manual: Dictionary = Cultivation.MANUALS[manual_index]
	var ability := Cultivation.ability_definition(selected_ability)
	var level := hero.ability_mastery(selected_ability)
	var unlocked := hero.knows_ability(selected_ability)
	var can_practice := unlocked and Cultivation.is_active_ability(selected_ability)
	var details := "Откроется при освоении %d · сейчас %d" % [Cultivation.unlock_at(selected_ability), hero.manual_levels[manual_index]]
	mastery_bar.visible = can_practice
	ability_cast.visible = can_practice
	ability_meditate.visible = can_practice
	ability_status.hide()
	if unlocked:
		details = Style.ability_parameters(hero, selected_ability, simulation.abilities)
	if can_practice:
		mastery_bar.max_value = hero.ability_mastery_target(selected_ability)
		mastery_bar.value = hero.ability_progress(selected_ability) if level < Cultivation.MAX_ABILITY_MASTERY else mastery_bar.max_value
		var mastery := "Мастерство · уровень %d" % level
		if level < Cultivation.MAX_ABILITY_MASTERY:
			mastery += " · %.1f / %.0f" % [mastery_bar.value, mastery_bar.max_value]
		details = mastery + "\n" + details
		var reason := simulation.cast_requirement(selected_ability)
		ability_cast.text = "Прицелиться" if HeroAbilities.requires_aim(selected_ability) else "Применить"
		ability_cast.disabled = not reason.is_empty()
		ability_cast.tooltip_text = reason
		ability_status.text = reason
		ability_status.visible = not reason.is_empty()
		var training := simulation.hero_meditating and simulation.meditation_ability == selected_ability
		ability_meditate.text = "Остановить практику" if training else "Медитировать на умении"
		ability_meditate.disabled = hero.hp <= 0.0 or (level >= Cultivation.MAX_ABILITY_MASTERY and not training)
	elif unlocked:
		var remaining := simulation.abilities.cooldown_remaining(selected_ability)
		ability_status.text = "До повторного срабатывания %.1f с" % remaining
		ability_status.visible = remaining > 0.0
	ability_title.text = ability.name
	ability_detail.text = "%s · %s\n%s\n%s" % [
		Cultivation.ABILITY_TYPES[kind], manual.name, ability.description, details,
	]
	if Cultivation.is_active_ability(selected_ability):
		ability_detail.text += "\nПрактика · " + hero.traits.practice_text(manual_index, true)

func apply_selected_ability() -> void:
	if not Cultivation.is_active_ability(selected_ability) or not simulation.hero.knows_ability(selected_ability):
		return
	if HeroAbilities.requires_aim(selected_ability):
		aim_requested.emit(selected_ability)
		return
	if simulation.begin_ability(selected_ability):
		cast_started.emit()
	refresh()

func drag_ability(_position: Vector2, index: int) -> Variant:
	if not simulation.hero.knows_ability(index) or not Cultivation.is_active_ability(index):
		return null
	return Style.drag_ability(ability_buttons[index], index, ability_icons[index])

func meditate_on_selected_ability() -> void:
	if Cultivation.is_active_ability(selected_ability):
		simulation.meditate_on_ability(selected_ability)
		refresh()

func select_ability(index: int) -> void:
	selected_ability = index
	refresh()

func open_ability_source() -> void:
	if selected_ability >= 0:
		select_technique(source_manual(selected_ability))

func source_manual(index: int) -> int:
	return Cultivation.ability_manual(index)

func show_practice(hero: Cultivation, index: int, text: Label, bar: ProgressBar) -> void:
	var level := hero.manual_levels[index]
	if index == hero.active_manual and hero.breaking_through():
		text.text = "Ци собирается для прорыва · %.0f%%" % (hero.attempt_chance * 100.0)
		bar.max_value = 1.0
		bar.value = hero.breakthrough_charge(simulation.elapsed)
	elif index == hero.active_manual and hero.awaiting_breakthrough():
		var cost := Cultivation.breakthrough_cost(hero.realm())
		var earned := hero.breakthrough * cost / Cultivation.BREAKTHROUGH_TARGET
		text.text = "Познание для прорыва · %.1f / %.0f" % [earned, cost]
		if hero.ready_for_pill():
			var lotus := simulation.hero_lotus() >= 0
			text.text += "\nБез пилюли %.0f%% · с пилюлей %.0f%%" % [hero.natural_chance(lotus) * 100.0, hero.chance(lotus) * 100.0]
			if lotus:
				text.text += "\nКаменный лотос · +10 п. п."
			if not hero.can_break_through():
				text.text += "\n%s · %s" % [Cultivation.PILLS[hero.realm()], "Алхимия" if hero.realm() >= 2 else "алхимик Чёрного Журавля"]
			text.text += "\nНеудача сбросит готовность."
			if hero.realm() == Market.CORE_PILL_INDEX:
				text.text += " Возможна травма."
		bar.max_value = cost
		bar.value = earned
	elif level >= Cultivation.MANUALS[index].ceiling:
		text.text = "Освоение %d · достигнут предел" % level
		if index == hero.active_manual and hero.needs_higher_manual():
			text.text += "\n" + hero.manual_requirement()
			if hero.rank == 30:
				text.text += "\nИщи «Звёздную Душу» у водопадов или «Печь небесной души» в Нефритовом Журавле."
			elif hero.rank == 40:
				text.text += "\nСеверные мануалы можно искать в заводях у водопадов."
			if hero.breakthrough > 0:
				text.text += "\nГотовность сохранена · %.0f%%" % hero.breakthrough
		bar.value = bar.max_value
	else:
		var target := hero.knowledge_target(index)
		text.text = "Освоение %d\nПознание %.1f / %.0f" % [level, hero.manual_progress[index], target]
		if hero.catching_up(index):
			text.text += "\nПройденные уровни · +50% к скорости познания"
		bar.max_value = target
		bar.value = hero.manual_progress[index]

func toggle_meditation() -> void:
	simulation.toggle_hero_meditation()
	refresh()

func split(parent: Control) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	parent.add_child(grid)
	columns.append(grid)
	return grid

func make_panel(parent: Control, fill: Color, padding := 10.0) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN if parent is GridContainer else Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", Style.box(fill, Style.RULE, padding))
	parent.add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 7)
	panel.add_child(content)
	return content

func label_in(parent: Control, label: Label, caption := "", font_size := 14, heading := false) -> void:
	label.text = caption
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	if heading:
		label.add_theme_font_override("font", serif)
	parent.add_child(label)

func make_choice(caption: String, parent: Control, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.toggle_mode = true
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 42
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.add_theme_constant_override("icon_max_width", 23)
	button.expand_icon = true
	button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func meter(parent: Control, bar: ProgressBar, tint: Color, maximum := 100.0) -> void:
	bar.show_percentage = false
	bar.max_value = maximum
	bar.step = 0.0
	bar.custom_minimum_size.y = 6.0
	bar.add_theme_stylebox_override("background", Style.box(Style.BINDING, Style.BINDING))
	bar.add_theme_stylebox_override("fill", Style.box(tint, tint))
	parent.add_child(bar)

extends PanelContainer

const Roster = preload("res://crane_settlements.gd")

signal supplies_requested
const Industry = preload("res://city_specialties.gd")

signal hunt_trade_requested
signal smith_requested
signal portal_used

const TownResident = preload("res://town_resident.gd")
const Dialogue = preload("res://town_dialogue.gd")
const Sect = preload("res://three_branches.gd")
const Memory = preload("res://hero_memory.gd")
const Simulation = preload("res://world_simulation.gd")
const Merits = Simulation.Merits
const INK := Color("eef1e6")
const MUTED := Color("adbdbe")
const GOLD := Color("dcc498")

var resident: TownResident
var simulation: Simulation
var speaker := Label.new()
var personal := Button.new()
var profile := Label.new()
var line := Label.new()
var answers := VBoxContainer.new()
var choices: Array = []
var region := Rect2()

func _ready() -> void:
	name = "TownConversation"
	hide()
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color("17242cf7")
	frame.border_color = Color("b19870")
	frame.set_border_width_all(1)
	frame.set_content_margin_all(15)
	add_theme_stylebox_override("panel", frame)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	add_child(content)
	var header := HBoxContainer.new()
	content.add_child(header)
	header.add_child(speaker)
	speaker.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	speaker.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	personal.text="Отношения"
	personal.focus_mode=Control.FOCUS_NONE
	personal.pressed.connect(personal_menu.bind(""))
	header.add_child(personal)
	for label: Label in [profile, line]:
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		content.add_child(label)
	style_label(speaker, 19, GOLD)
	style_label(profile, 13, MUTED)
	style_label(line, 17, INK)
	answers.add_theme_constant_override("separation", 5)
	content.add_child(answers)
	resized.connect(place_at_bottom)
	minimum_size_changed.connect(shrink_to_content)

func style_label(label: Label, font_size: int, color: Color) -> void:
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)

func lines_for(person: TownResident) -> Array:
	if person.office == &"smith" and simulation != null:
		var side := Simulation.Factions.of(person)
		if side >= Roster.CITY_COUNT and (simulation.society.factions.hero != side or not simulation.admission.joined):
			return ["Я %s, кузнец секты. Работаю для наших учеников за заслуги." % person.person_name,[
				["Что нужно для ковки?", "Руда и трофеи. Состав зависит от изделия."],["Уйти","",&"leave"]]]
		return ["Я %s. Можно купить готовую вещь или принести свои материалы. За попытку я беру %s." % [person.person_name,"заслуги" if side >= Roster.CITY_COUNT else "серебро"],[
			["Открыть кузницу", "", &"smith"],["Что будет при неудаче?", "Материалы сгорят. Оплату за работу я не возвращаю."],["Уйти","",&"leave"]]]
	if simulation != null and person.office in Simulation.Society.Village.STAFF:
		var offers := []
		if person.office == &"herb_elder":
			for kind in Simulation.Society.Village.HERBS:
				var amounts := [1,5]
				var batch := mini(simulation.hero_freight_space(),simulation.society.village.stock[kind])
				if batch > 5:
					amounts.append(batch)
				for amount in amounts:
					offers.append(["Купить · %s ×%d · %d серебра" % [Simulation.Market.HERB_NAMES[kind], amount,
						Simulation.Society.Village.ASK[kind] * amount], "", &"village_buy", kind, amount])
			offers.append(["Уйти", "", &"leave"])
			return [simulation.society.village.info(simulation.society) + "\nСвободных мест для трав · %d" % simulation.hero_freight_space(), offers]
		return [Dialogue.VILLAGE_LINES.get(person.person_name, person.activity), [
			["Где купить травы?", "Загляни к старосте у общего склада. Там продают мяту и нефритовый корень."],
			["Как добраться до города?", "Иди по дороге на юго-восток. Придёшь к северным воротам Нефритового Журавля."],
			["Уйти", "", &"leave"]]]
	if simulation != null and person.faction == Simulation.Town.CRIMSON_NAME:
		var offers := []
		var member := simulation.admission.joined and simulation.admission.crimson()
		if member and person.office in [&"crimson_head",&"crimson_elder",&"crimson_brewer"]:
			offers.append(["Обменять заслуги · %d" % simulation.merit_balance(),"",&"rewards"])
		if person.office in [&"crimson_head", &"crimson_elder"] and not simulation.admission.joined:
			offers.append(["Пройти отбор Багровой Звезды", "", &"crimson_trial"])
		var ledger: Dictionary = simulation.society.economy.books[Simulation.Factions.CRIMSON]
		if person.office == &"crimson_head" and person.scrolls[Simulation.Cultivation.CRIMSON] + ledger.manuals[Simulation.Cultivation.CRIMSON] > 0 and simulation.hero.manual_levels[Simulation.Cultivation.CRIMSON] == 0:
			offers.append(["Купить «Сердце Багровой Звезды» · %d" % Simulation.Factions.PRICE, "", &"crimson", -1])
		if person.office == &"crimson_brewer" and not member:
			offers.append(["Лечебная пилюля · 45 серебра · осталось %d" % ledger.pills[0], "", &"crimson", 0])
			offers.append(["Пилюля понимания · 160 серебра · осталось %d" % ledger.pills[4], "", &"crimson", 4])
			offers.append(["Продать по 2 кроволиста, мяты и корня · 36 серебра", "", &"crimson", -2])
		if simulation.admission.joined and simulation.admission.crimson() and person.office in [&"crimson_head", &"crimson_elder"]:
			offers.append(["Покинуть секту", "", &"leave_sect"])
		offers.append(["Уйти", "", &"leave"])
		var greeting: String = {
			"Сюэ Лин": "Лорды городов зовут нас еретиками. Три Ветви клянутся нас искоренить. А ты пришёл за техникой, верно?",
			"Чжу Дань": "У меня две печи. В одной варю лечебные пилюли, в другой — пилюли понимания. Принёс травы?",
			"Ло Янь": "Удар Багровой Звезды силён, но после него на защиту остаётся мало ци. Выбирай миг с умом.",
			"Цзинь Хо": "Вчера нас учили гасить свет звезды в ладони. Я опять прожёг рукав.",
			"Мэй Лань": "Когда зацветут клёны, я вызову старшего ученика на поединок. Пока держи это в тайне.",
			"Хань Чи": "На юге ворота Чёрного Журавля. Мы проверяем, сколько там стражников, и патрулируем тракт.",
		}.get(person.person_name, "Свободным странникам здесь нечего бояться.")
		return [greeting, offers]
	if simulation != null and person.office == &"portal":
		return portal_lines(person)
	match person.memory.ferry:
		Memory.Ferry.WAITING:
			return ["Мы с одной лодки! На мануал мне хватает, а на лечебную пилюлю не хватает %d серебра. Выручишь?" % Memory.GIFT, [
				["Держи %d серебра." % Memory.GIFT, "Спасибо! Я иду в Белый Журавль. Как освою мануал, покажу тебе, чему научился.", Memory.Ferry.HELPED],
				["Прости, мне самому пригодятся.", "Понимаю. Удачи в пути!", Memory.Ferry.DECLINED],
				["Отстань, попрошайка.", "Можно было и просто отказать.", Memory.Ferry.OFFENDED],
			]]
		Memory.Ferry.OFFENDED:
			return ["Опять ты? Я помню, как ты назвал меня у пристани.", [
				["Прости, я был груб.", "Ладно. Давай забудем об этом.", Memory.Ferry.APOLOGIZED],
				["Я уже ухожу.", "Счастливого пути."],
			]]
		Memory.Ferry.HELPED:
			if person.cultivation != null:
				return ["Спасибо за помощь у пристани! Я освоил мануал. Хочешь, покажу, как удержать ци на выдохе?", [
					["Давай потренируемся.", "На выдохе направь ци к ладоням. Вот так, теперь ты чувствуешь течение.", Memory.Ferry.LESSON],
					["В другой раз.", "Буду ждать."],
				]]
			return ["Спасибо за серебро! Когда изучу мануал в Белом Журавле, найди меня. Потренируемся вместе.", [["До встречи.", "Пусть дорога будет лёгкой."]]]
	var dialogue := ordinary_lines(person)
	var greeting := person.memory.duel_greeting()
	if greeting.is_empty():
		match person.memory.ferry:
			Memory.Ferry.DECLINED: greeting = "Узнаёшь меня? Мы вместе сошли с лодки."
			Memory.Ferry.APOLOGIZED: greeting = "Рад, что мы помирились."
			Memory.Ferry.LESSON: greeting = "Привет, друг! Помнишь наш урок?"
			_:
				if person.memory.visits >= 2:
					greeting = "Снова встретились!"
	if not greeting.is_empty():
		return [greeting + " " + dialogue[0], dialogue[1]]
	return dialogue

func portal_lines(person: TownResident) -> Array:
	var service := simulation.society.portals
	var day := int(simulation.elapsed / Simulation.SECONDS_PER_DAY)
	var keeper := service.on_duty(person.home_city, day)
	if person != keeper:
		return ["Сегодня я медитирую. У портала дежурит %s." % keeper.person_name, [["Хорошей практики.", "", &"leave"]]]
	var options := []
	for city in simulation.town.portals.size():
		if city != person.home_city:
			var distance := service.distance(person.home_city, city)
			var fare := service.fare(person.home_city, city)
			options.append(["%s · %.0f м · %d серебра" % [Simulation.Town.DESTINATIONS[city], distance, fare], "", &"portal", city])
	options.append(["Лошади и караваны", "", &"transport"])
	options.append(["Останусь здесь.", "", &"leave"])
	return ["Портал %s к твоим услугам. Куда отправимся? При тебе %d серебра." % [Simulation.Town.FROM_CITY[person.home_city], simulation.silver], options]

func show_guild(note := "") -> void:
	var city := resident.home_city
	var s := simulation.society
	var g := s.guilds
	var owned: int = g.members[city].get(g.HERO,0)
	var total := g.total(city)
	var a := g.accounts[city]
	var status := "Глава · "+g.leader_name(s,city) if g.active(city) else "Основание · %d из %d паёв" % [total,g.FOUNDING]
	var wait: int = a.stats.last_failure+g.Calendar.DAYS_PER_SEASON-s.last_day if a.stats.bankrupt>0 else 0
	if wait>0:
		status = "Банкротство · новый сбор через %d дн." % wait
	var paid: int = a.investors.get(g.HERO,{}).get("dividends",0)
	line.text = note+"%s · %s\nПаёв %d · касса %d · прибыль %d\nТвои паи %d · выплачено %d · при тебе %d серебра\nПай стоит %d. Дивиденды раз в сезон." % [
		Simulation.Town.CITY_NAMES[city],status,total,g.funds[city],a.profit(),owned,paid,simulation.silver,g.PRICE]
	choices = []
	var lots := [1,5]
	if not g.active(city) and not lots.has(g.FOUNDING-total):
		lots.append(g.FOUNDING-total)
	for amount in lots:
		if wait<=0 and amount*g.PRICE <= simulation.silver:
			choices.append(["Купить паи ×%d · %d серебра" % [amount,amount*g.PRICE],"",&"guild",amount])
	if owned>0:
		var one := g.redemption(city,1)
		var all := g.redemption(city,owned)
		if one<=g.funds[city] and one>0:
			choices.append(["Вернуть один пай · %d серебра" % one,"",&"guild",-1])
		if owned>1 and all<=g.funds[city] and all>0:
			choices.append(["Вернуть все паи · %d серебра" % all,"",&"guild",-owned])
		if all>g.funds[city]:
			line.text += "\nЧасть средств в обороте. Полный выкуп пока недоступен."
	choices.append(["Отчёт гильдии и вкладчики","",&"guild_report",0])
	choices.append(["Уйти","",&"leave"])
	refresh_answers()
	fit(region)

func show_guild_report(page: int) -> void:
	var city := resident.home_city
	var s := simulation.society
	var g := s.guilds
	var a := g.accounts[city]
	var stats := a.stats
	var rows := PackedStringArray()
	if stats.opened > 0:
		rows.append("Основатель · %s · решающий взнос · %s" % [g.name_for(s,a.first_promoter),g.name_for(s,a.opening_partner)])
	elif a.promoter != g.NONE:
		rows.append("Собирает паи · %s · принято приглашений %d из %d" % [g.name_for(s,a.promoter),a.convinced,a.invites])
	rows.append("Активы %d · в рейсе %d · на складе %d · в кредитах %d" % [a.assets(g.funds[city]),a.trip.get("guild",0),a.cost,a.credit()])
	rows.append("Рейсы %d · вернулись %d · потеряны %d" % [stats.started,stats.completed,stats.lost])
	rows.append("Торговля %+d · проценты +%d · списано %d" % [stats.freight,stats.interest,stats.defaults])
	rows.append("Дивиденды за всё время · %d серебра" % stats.dividends)
	const PER_PAGE := 3
	for id in a.investors.keys().slice(page*PER_PAGE,(page+1)*PER_PAGE):
		var who := g.name_for(s,id)
		rows.append("%s · паёв %d · дивиденды %d" % [who,g.members[city].get(id,0),a.investors[id].dividends])
	line.text = "\n".join(rows)
	choices = []
	if page>0:
		choices.append(["Предыдущие вкладчики","",&"guild_report",page-1])
	if (page+1)*PER_PAGE<a.investors.size():
		choices.append(["Следующие вкладчики","",&"guild_report",page+1])
	choices.append(["Вернуться к паям","",&"guild",0])
	choices.append(["Уйти","",&"leave"])
	refresh_answers()
	fit(region)

func show_specialties(note := "") -> void:
	var city := resident.home_city
	var own := Industry.product(city)
	var s := simulation.society
	var prices := s.specialties.bids(s,city,s.guilds.yard_credit(s,city,simulation.wares[1-own]))
	var offer := 0
	var count := mini(prices.size(),simulation.wares[1-own])
	for i in count:
		offer += prices[i]
	var held: int = s.specialties.available(city)
	var room := simulation.hero_freight_space()
	var first := "%d серебра за первую штуку" % prices[0] if not prices.is_empty() else "закупка закрыта"
	line.text = note + "%s · %s в продаже ×%d\nПринимаем · %s · %s\nПри тебе · %d серебра · слитков %d · камней %d · мест %d" % [
		Simulation.Town.DESTINATIONS[city],Industry.NAMES[own],held,Industry.NAMES[1-own],first,simulation.silver,simulation.wares[0],simulation.wares[1],room]
	var raw := Industry.input_kind(city)
	line.text += "\nСырьё · %s ×%d · выход за смену %d" % [Industry.Mines.NAMES[raw],s.mines.stock[city][raw],Industry.LOT]
	choices = [["Купить 1 шт. · %d серебра" % Industry.ASK,"",&"specialty",1]]
	var batch := mini(mini(room,held),floori(float(simulation.silver)/Industry.ASK))
	if batch > 1:
		choices.append(["Купить %d шт. · %d серебра" % [batch,batch*Industry.ASK],"",&"specialty",batch])
	if count > 0:
		choices.append(["Продать %d шт. · %d серебра" % [count,offer],"",&"specialty",-1])
	choices.append(["Уйти","",&"leave"])
	refresh_answers()
	fit(region)

func show_transport() -> void:
	var service := simulation.society.portals
	var t := simulation.society.transport
	var a := resident.home_city
	var wait := ceili(t.departure(simulation.elapsed) - simulation.elapsed)
	line.text = "Караваны · выезд через %d с · при тебе %d серебра\nБилет на одну поездку. При выходе оплата не возвращается." % [wait,simulation.silver]
	choices = []
	if not t.horse:
		choices.append(["Лошадь · %d серебра · 16 трав · H — в седло" % t.HORSE_PRICE,"",&"road_buy",-1])
	for b in simulation.town.portals.size():
		if a == b:
			continue
		var days := service.distance(a,b) / t.WAGON_SPEED / simulation.SECONDS_PER_DAY
		choices.append(["%s · %.1f дн. · %d серебра · мест %d" % [Simulation.Town.DESTINATIONS[b],days,t.ticket_price(service,a,b),t.available(a,b,simulation.elapsed)],"",&"road_buy",b])
	choices.append(["Уйти","",&"leave"])
	refresh_answers()
	fit(region)

func ordinary_lines(person: TownResident) -> Array:
	if person.task == &"craft":
		var work: String = ["Плету корзины", "Шью дорожные сумки", "Шлифую нефрит"][person.home_city] if person.home_city<3 else Roster.CITIES[person.home_city].work
		return ["%s для купцов из соседней области. К полудню надо закончить." % work, [
			["Сколько платят?", "За шесть часов работы получу %d серебра. Заказчик отдельно платит торговому посту." % Simulation.Society.CRAFT_WAGE],
			["Как тебе достался заказ?", "Утром торговый пост раздаёт работу свободным горожанам. Сперва тем, у кого в кошельке меньше."],
			["На что уйдут деньги?", "За обед отдам %d серебра, если после этого останется хотя бы %d. Остальное пока приберегу." % [Simulation.Society.SERVICE_PRICE, Simulation.Society.LIVING_RESERVE]],
		]]
	if person.task == &"merchant":
		if person.industry_trip:
			var target: String = Simulation.Town.DESTINATIONS[person.merchant_destination]
			var convoy := "Повозок · %d. " % person.freight_carts if person.freight_cart else ""
			if simulation.society.escorts.has(person):
				convoy += "Охранник · %s. " % simulation.society.escorts[person].person_name
			return [convoy+"Иду на торговый двор в %s. Везу слитков · %d, духовных камней · %d." % [target,person.wares[0],person.wares[1]],[
				["Где узнаёшь цены?", "Путники приносят вести в таверну. Сколько заплатят за весь груз, узнаю уже у покупателя."],
				["Счастливого пути.","",&"leave"]]]
		var herbs := Simulation.Society.Freight.manifest(person)
		var cargo := "Лечебные пилюли ×%d. " % person.medicines[0] if person.medicines[0] > 0 else ""
		if not herbs.is_empty():
			cargo += herbs + "."
		if cargo.is_empty():
			cargo = "Пока иду налегке."
		if person.merchant_robbed:
			cargo = "На дороге меня ограбили. " + cargo
		var loaded := person.merchant_destination >= 0 and (person.medicines[0] > 0 or not herbs.is_empty())
		var buyer: String = Simulation.Town.DESTINATIONS[maxi(0, person.merchant_destination)]
		var journey := "Иду в %s. " % buyer if loaded else "Ищу выгодный рейс. "
		if person.freight_cart:
			journey = "Грузовой караван в %s. " % buyer
		cargo += "\nТравы %d/%d · пилюли %d/%d" % [Simulation.Society.Freight.cargo(person),Simulation.Society.Freight.capacity(person),person.medicines[0],Simulation.Society.Freight.pill_slots(person,person.freight_cart)]
		var sale := "Иди в %s. Там алхимик купит товар по цене на день доставки." % buyer if loaded else "Решу у прилавка. Узнаю, сколько платят в соседних городах."

		return ["Я %s, путевой торговец. " % person.person_name + journey + cargo, [
			["Откуда у тебя товар?", "Лечебные пилюли беру в Белом Журавле. В обе стороны вожу излишки трав, если путники сообщают о хороших ценах."],
			["Куда везёшь товар?", sale],
			["Как выбираешь дорогу?", "Считаю, сколько заработаю за сутки пути туда и обратно. Вычитаю закупку, пошлины и плату охране. Если путники видели следы нападения, часть товара могу потерять."],
		]]
	if simulation != null and Sect.belongs(person):
		return simulation.society.sect.dialogue(person, simulation.ruin_manual < 0)
	var known: Array = Dialogue.LINES.get(person.person_name, [])
	var first_office: StringName
	match person.person_name:
		"Шэнь Юй": first_office = &"lord"
		"Фан Хэ": first_office = &"trader"
		"Ло Вэнь", "Лин Чжи": first_office = &"alchemist"
		"Сунь Бо", "Тао Вэнь": first_office = &"tavern"
		"Чжао Мин", "У Цзянь", "Хань Ши": first_office = &"guard"
	if not known.is_empty() and (first_office.is_empty() or person.office == first_office):
		return known
	match person.office:
		&"alchemist":
			return ["Заходи. Я %s, местный алхимик. Какие тебе нужны пилюли? У меня бывает работа для сборщиков трав." % person.person_name,
				[["Где искать травы?", "За стенами. Заказ приноси целиком. Лишнее куплю и поштучно. Чем меньше у меня запас, тем больше заплачу."]]]
		&"lord":
			return ["Я %s, лорд %s. Чем могу помочь путнику?" % [person.person_name,Simulation.Town.FROM_CITY[person.home_city]], [["Что есть на площади?", "Управляющий у портала за серебро отправит тебя в любой другой город области. Для поединков отведена арена, а у журавля собирается ци."]]]
		&"tavern":
			return ["Моё имя %s. Заходи, путник. Для тебя найдётся свободная скамья." % person.person_name, [["Кто держит таверну?", "Мне доверили место с одобрения лорда. Теперь я отвечаю за постояльцев."]]]
		&"guard":
			return ["Я %s, городской стражник. Кто ты и зачем пришёл?" % person.person_name, [
				["Я путник, ищу ночлег.", "Таверна в городской черте. Проходи."],
				["Я везу товар.", "Торговцы идут на пост. Оружие держи при себе."],
				["Хочу начать культивацию.", "Спроси про мануалы у алхимика."],
			]]
	var activity := person.activity if not person.activity.is_empty() else "Осматриваюсь и ищу своё место."
	return ["Я %s. %s" % [person.person_name, activity], [["Как тебе живётся в городе?", person.personality]]]

func start(person: TownResident) -> bool:
	if not person.alive or (simulation != null and not simulation.residents.has(person)):
		return false
	if simulation != null and simulation.society.factions.enemies(simulation.society.factions.hero, Simulation.Factions.of(person)):
		return false
	if simulation != null:
		simulation.remember_meeting(person)
	var dialogue := lines_for(person)
	if dialogue.is_empty():
		return false
	resident = person
	style_label(line, 17, INK)
	line.remove_theme_constant_override("line_spacing")
	profile.show()
	refresh_profile()
	line.text = dialogue[0]
	choices = dialogue[1]
	if simulation != null and Sect.belongs(person) and person.office in [&"sect_head", &"elder", &"mentor"]:
		if simulation.admission.three_branches_member():
			if simulation.lesson_available(person):
				choices = choices + [["Хочу отработать первый приём.", "", &"lesson"]]
			else:
				choices = choices + [["С кем я занимаюсь?", simulation.mentor_text() + ". Занятия на мозаике с 10 до 14 часов."]]
			choices = choices + [["Поручения и заслуги · %d" % simulation.merits.balance, "", &"merits"]]
			if person.office in [&"sect_head", &"elder"]:
				choices = choices + [["Покинуть секту", "", &"leave_sect"]]
		elif not simulation.admission.joined:
			var offer := "Сменить ветвь испытания." if simulation.admission.pending() else "Хочу вступить в секту."
			choices = choices + [[offer, "", &"admission"]]
	if simulation != null and person.is_trading_post_keeper():
		choices = choices + [["Торговая гильдия · паи","",&"guild",0]]
	if simulation != null and person.is_trading_post_keeper() and Industry.product(person.home_city) >= 0:
		choices = choices + [["Товары города · " + Roster.CITIES[person.home_city].specialty,"",&"specialty",0]]
	if person.office == &"tavern" and simulation != null:
		choices = choices + [["Какие новости в области?", "", &"news"]]
	if simulation != null:
		var society := simulation.society
		var family_option := society.families.hero_action(simulation,person)
		if not family_option.is_empty():
			choices = choices + [[family_option,"",&"family",family_option]]
		var family_info := society.families.description(person.person_name,society.last_day)
		if not family_info.is_empty():
			choices = choices + [["Расскажи о семье",family_info]]
		if person.social_id>=0:
			var links:=society.abodes.describe_school(society,person.social_id)
			if not links.is_empty():
				choices.append(["Кто твой наставник и ученики?",links])
		var school := Simulation.Factions.of(person)
		if school > Simulation.Factions.CRIMSON and person.office in [&"sect_head",&"elder",&"mentor"]:
			if not simulation.admission.joined and not simulation.hostile_to_hero(person):
				for manual in simulation.Admission.manuals(school):
					choices.append(["Пройти отбор · " + Simulation.Cultivation.MANUALS[manual].name,"",&"apply",manual])
			elif simulation.can_exchange(person):
				choices.append(["Обменять заслуги · %d" % simulation.merit_balance(),"",&"rewards"])
				if person.office != &"mentor":
					choices.append(["Покинуть секту","",&"leave_sect"])
		if simulation.admission.joined and school == society.factions.hero and school in Simulation.Society.Pharmacy.SIDES \
				and (society.pharmacy.teacher(person) or person.office in [&"sect_head",&"crimson_head"]):
			choices = choices + [["Хранилище · пилюли долголетия", "", &"pharmacy"],["Казна и склад секты","",&"ledger"]]
		if school in Simulation.Society.Pharmacy.SIDES and society.pharmacy.teacher(person) and not simulation.hostile_to_hero(person):
			var supplies := "Сдать ингредиенты за заслуги" if simulation.admission.joined and school == society.factions.hero else "Продать ингредиенты секте"
			choices = choices + [[supplies,"",&"offers_sect"]]
		if person.office == &"lord":
			if society.factions.hero == Simulation.Factions.NONE and not society.hero_oath.enemy_of(person.home_city):
				choices = choices + [["Вступить во фракцию · " + Simulation.Town.DESTINATIONS[person.home_city], "", &"pledge"]]
			elif society.factions.hero == person.home_city:
				choices = choices + [["Покинуть фракцию города", "", &"release"]]
			var terms := Simulation.Society.Contract.offer(person)
			if not terms.is_empty() and not society.hero_oath.enemy_of(person.home_city):
				choices = choices + [["Мануал «%s» · %d серебра" % [terms.name, terms.price], "", &"lord_offer", terms]]
			choices = choices + [["За кого назначена награда?", society.bounty_board(person.home_city)]]
			choices = choices + [["Вы просили секту о помощи?", society.petitions.city_reply(person.home_city, society.all_people) + "\n" + society.orders.influence_text(person.home_city)]]
		elif Sect.belongs(person) and person.office in [&"sect_head", &"elder"]:
			choices = choices + [["Какое влияние у секты в городах?", society.orders.influence_overview()]]
			choices = choices + [["О чём просят лорды городов?", society.petitions.sect_reply(society.orders.assignees(society.sect))]]
		elif person.task in Simulation.Society.Petitions.TASKS:
			var letter: Dictionary = society.petitions.letters[person.home_city]
			var message := "Лорд %s просит секту остановить шайку «%s»." % [letter.lord, letter.band]
			if person.task == &"envoy_return":
				message += " Письмо уже у старейшин."
			choices = choices + [["Что за поручение у тебя?", message]]
	personal.visible=simulation!=null and person.social_id>=0 and person.memory.ferry!=Memory.Ferry.WAITING
	refresh_answers()
	show()
	fit(region)
	return true

func refresh_profile() -> void:
	var person := resident
	var attitude: String=simulation.society.ties.title(person) if simulation!=null else person.memory.attitude()
	speaker.text = "%s · %s · %s" % [person.person_name, person.role, attitude]
	var status := "%s · %s" % [person.stage, person.activity] if not person.activity.is_empty() else person.stage
	var side := Simulation.Factions.of(person)
	if side >= 0:
		status += "\nФракция · " + Simulation.Factions.NAMES[side]
	elif not person.faction.is_empty():
		status += "\nФракция · " + person.faction
	if Sect.belongs(person):
		status += " · " + person.cultivation.technique_name()
		if person.merits != null:
			status += " · Заслуги %d из %d" % [person.merits.balance,person.merits.earned]
	if simulation != null and (person.paid_guard or person.office == &"disciple" or (person.home_city >= 0 and person.office.is_empty())):
		var plan := Simulation.Society.Finances.describe(person, simulation.market)
		if not plan.is_empty():
			status += "\n" + plan
	if person.oath.city >= 0:
		status += "\n" + person.oath.status()
	profile.text = "%s\n%s\n%s" % [status, person.traits.identity(), person.personality]

func merit_menu(action: StringName, item: int, target := "") -> void:
	if not (simulation.can_exchange(resident) if action in [&"rewards",&"medicine"] else simulation.can_manage_merits(resident)):
		dismiss()
		return
	profile.hide()
	var book := simulation.merits
	var day := int(simulation.elapsed / Simulation.SECONDS_PER_DAY)
	var heading := "%s · Заслуги %d · Заработано %d" % [book.title(), book.balance, book.earned]
	var red := not simulation.admission.three_branches_member()
	var back := ["Закончить разговор", "", &"leave"] if red else ["Вернуться к заслугам", "", &"merits"]
	choices = []
	match action:
		&"merits":
			line.text = heading + "\n" + ("Тебе открыта библиотека секты." if book.inner() else "До внутреннего ранга ещё %d заслуг. Обмен не замедляет повышение." % (Merits.INNER_THRESHOLD - book.earned))
			if book.task < 0:
				choices.append(["Выбрать поручение", "", &"jobs"])
			else:
				var job: Dictionary = Merits.TASKS[book.task]
				line.text += "\n%s · +%d\n%s" % [job.name, job.reward, simulation.sect_objective()]
				if book.ready(simulation.herbs):
					var claim := "Передать травы и получить заслуги" if book.task == Merits.Task.HERBS else "Сдать поручение"
					choices.append([claim, "", &"claim"])
				choices.append(["Отказаться от поручения…", "", &"abandon"])
			choices.append(["Обменять заслуги", "", &"rewards"])
			choices.append(["Закончить разговор", "", &"leave"])
		&"jobs":
			line.text = "Выбери одно поручение. В полночь обновляются только ежедневные задания."
			for i in Merits.TASKS.size():
				if book.available(i, day):
					var job: Dictionary = Merits.TASKS[i]
					choices.append(["%s · +%d" % [job.name, job.reward], "", &"details", i])
			var society := simulation.society
			for band in society.orders.postings:
				if book.task < 0 and society.orders.available(society.sect, society.bands, band):
					choices.append(["Шайка «%s» · +%d" % [band, Merits.TASKS[Merits.Task.BAND].reward], "", &"order", -1, band])
			if choices.is_empty():
				line.text = "Свободных поручений пока нет. Ежедневные задания обновятся в полночь."
			choices.append(back)
		&"order", &"take_order", &"take_party":
			var society := simulation.society
			if action != &"order" and simulation.take_sect_order(resident, target, action == &"take_party"):
				dismiss()
				return
			line.text = "Это поручение уже недоступно."
			if action == &"order" and society.orders.available(society.sect, society.bands, target):
				var job: Dictionary = Merits.TASKS[Merits.Task.BAND]
				var cities := PackedStringArray()
				for city in society.orders.postings[target].cities:
					cities.append(Simulation.Town.DESTINATIONS[city])
				var group := Simulation.Society.Orders.find_band(society.bands, target)
				line.text = "%s · «%s» · +%d заслуг\nУчастников шайки · %d. До лагеря %d м.\n%s" % [", ".join(cities), target, job.reward, group.members.size(), roundi(simulation.hero_point.distance_to(group.camp)), job.hint]
				choices.append(["Пойти одному", "", &"take_order", -1, target])
				var party := society.expedition_party(group, resident, true)
				if not party.is_empty():
					var names := PackedStringArray()
					for pupil in party:
						names.append(pupil.person_name)
					line.text += "\nВ отряде засчитываются общие победы, если ты рядом."
					choices.append(["Возглавить отряд · " + ", ".join(names), "", &"take_party", -1, target])
				else:
					line.text += "\nСейчас не хватает сил на совместный поход."
			choices.append(["Другие поручения", "", &"jobs"])
		&"details":
			var job: Dictionary = Merits.TASKS[item]
			line.text = "%s · +%d заслуг\n%s" % [job.name, job.reward, job.hint]
			choices = [["Взять поручение", "", &"take", item], ["Другие поручения", "", &"jobs"]]
		&"take":
			if simulation.take_sect_task(resident, item):
				dismiss()
				return
			line.text = "Это поручение уже недоступно."
			choices = [back]
		&"claim":
			line.text = simulation.hero_notice if simulation.turn_in_sect_task(resident) else "Поручение ещё не выполнено."
			choices = [back, ["Закончить разговор", "", &"leave"]]
		&"abandon":
			line.text = "Прогресс поручения будет потерян. Вещи останутся у тебя."
			choices = [back, ["Отказаться", "", &"cancel_task"]]
		&"cancel_task":
			if book.joint and not book.ready(simulation.herbs):
				simulation.society.recall_party(book.band)
			book.cancel()
			simulation.hero_notice = "Поручение отменено."
			merit_menu(&"merits", -1)
			return
		&"rewards":
			line.text = "Багровая Звезда · Заслуги %d" % simulation.merit_balance() if red else heading
			var store: Dictionary = simulation.society.economy.books[Simulation.Factions.of(resident)]
			for i in Merits.MEDICINE_COSTS:
				choices.append(["%s · %d заслуг · осталось %d" % [Simulation.Market.MEDICINE_NAMES[i], Merits.MEDICINE_COSTS[i], store.pills[i]], "", &"medicine", i])
			if red:
				line.text += "\nУченик получает 2 заслуги в день."
			elif book.inner():
				choices.append(["Библиотека секты", "", &"library"])
			else:
				line.text += "\nБиблиотека откроется с внутреннего ранга."
			choices.append(back)
		&"library":
			line.text = "Заслуги · %d\nИзучи технику другой ветви. Твой наставник останется прежним." % book.balance
			for branch: int in Sect.Cultivation.BRANCHES:
				if simulation.hero.manual_levels[branch] == 0 and simulation.scrolls[branch] == 0:
					choices.append(["Изучить «%s» · %d" % [Sect.Cultivation.MANUALS[branch].name, Merits.BOOK_COST], "", &"book", branch])
			if choices.is_empty():
				line.text = "Все три техники уже изучены или лежат в твоём рюкзаке."
			choices.append(back)
		&"medicine", &"book":
			var success := simulation.redeem_medicine(resident, item) if action == &"medicine" else simulation.study_library_manual(resident, item)
			line.text = simulation.hero_notice + "\nОсталось заслуг · %d" % simulation.merit_balance() if success else "Недостаточно заслуг или награда недоступна."
			choices = [["К наградам", "", &"rewards"], back]
		&"leave":
			dismiss()
			return
	refresh_answers()
	fit(region)

func personal_menu(action: String) -> void:
	if resident==null or not resident.alive or simulation==null:
		dismiss()
		return
	personal.hide()
	var s=simulation.society
	var ties=s.ties
	var id := resident.social_id
	choices=[]
	profile.hide()
	if action=="friends":
		line.text=ties.connections(s,resident)
		choices.append(["К нашим отношениям","",&"ties",""])
	else:
		var result: String=ties.act(simulation,resident,action) if not action.is_empty() else ""
		refresh_profile()
		line.text=ties.description(s,resident,3)
		if not result.is_empty():
			line.text+="\n"+result
		if not simulation.hostile_to_hero(resident):
			if ties.get_bond(id,-1).get("gift",-1)<s.last_day:
				choices.append(["Подарить 50 серебра","",&"ties","give"])
			if ties.loans.has(id) and ties.loans[id].creditor==-1:
				choices.append(["Напомнить о возврате 50 серебра","",&"ties","collect"])
				choices.append(["Простить долг","",&"ties","forgive"])
			elif ties.loans.has(-1) and ties.loans[-1].creditor==id:
				choices.append(["Вернуть 50 серебра","",&"ties","repay"])
			elif not ties.loans.has(-1) and not ties.loans.has(id):
				choices.append(["Одолжить 50 серебра на неделю","",&"ties","lend"])
				choices.append(["Попросить взаймы 50 серебра","",&"ties","borrow"])
			if ties.get_bond(-1,id).get("favor",false):
				choices.append(["Отблагодарить за спасение · 50 серебра","",&"ties","thank"])
			if ties.get_bond(id,-1).get("favor",false):
				choices.append(["Попросить 50 серебра за спасение","",&"ties","favor"])
		choices.append(["С кем ты дружишь или враждуешь?","",&"ties","friends"])
	choices.append(["Закончить разговор","",&"leave"])
	refresh_answers()

func choose(index: int) -> void:
	if not visible or index < 0 or index >= choices.size():
		return
	if not resident.alive:
		dismiss()
		return
	var response: Array = choices[index]
	line.text = "%s\n\n%s" % [response[0], response[1]]
	var action: StringName = response[2] if response.size() > 2 and response[2] is StringName else &""
	if action == &"ties":
		personal_menu(response[3])
		return
	if action == &"guild_report":
		show_guild_report(response[3])
		return
	if action == &"guild":
		var note := ""
		if response[3] != 0:
			simulation.trade_guild_shares(resident,response[3])
			note = simulation.hero_notice + "\n"
		show_guild(note)
		return
	if action == &"specialty":
		var note := ""
		if response[3] != 0:
			simulation.trade_specialty(resident,response[3])
			note = simulation.hero_notice + "\n"
		show_specialties(note)
		return
	if action == &"smith":
		smith_requested.emit()
		return
	if action == &"leave":
		dismiss()
		return
	elif action in [&"ledger",&"offers_sect",&"sect_deal"]:
		var bank := simulation.society.economy
		var side := Simulation.Factions.of(resident)
		if side not in Simulation.Society.Pharmacy.SIDES:
			dismiss()
			return
		var note := ""
		if action == &"sect_deal":
			var ok := simulation.sect_transaction(resident,response[3],response[4])
			note = (simulation.hero_notice if ok else "Сделка недоступна. Проверь цену и запасы.") + "\n"
		choices = []
		if action == &"ledger" or (action == &"sect_deal" and response[3] < 0):
			line.text = note + bank.status(side,simulation.society.campaigns.groups)
			line.text += "\nЛунный Луг · " + simulation.society.campaigns.Protection.status(simulation.society)
			if resident.office in [&"sect_head",&"crimson_head"]:
				choices.append(["Помочь секте · 100 серебра","",&"sect_deal",-1,100])
		else:
			var internal := simulation.admission.joined and side == simulation.society.factions.hero
			var currency := "заслуг" if internal else "серебра"
			line.text = note + "Цена за штуку зависит от запасов секты."
			for item in [7,4]:
				var quote := bank.supply_merits(simulation.society,side,item) if internal else bank.rare_offer(simulation.society,side,item)
				var amount := simulation.hero_life.goods[3] if item == 7 else simulation.beast_materials[Simulation.Society.Pharmacy.CORE]
				if quote > 0 and amount > 0:
					choices.append(["%s · +%d %s" % ["Женьшень" if item == 7 else "Ядро зверя",quote,currency],"",&"sect_deal",item,quote])
			for i in 3:
				var bid := bank.supply_merits(simulation.society,side,i) if internal else bank.herb_offer(side,i)
				if internal and bank.shortage(side,i) > 0:
					line.text += "\nЗаказ · %s ×%d · +%d заслуг за шт." % [Simulation.Market.HERB_NAMES[i],bank.shortage(side,i),bid]
				if bid > 0 and simulation.herbs[i] > 0:
					choices.append(["%s · +%d %s" % [Simulation.Market.HERB_NAMES[i],bid,currency],"",&"sect_deal",i,bid])
			if choices.is_empty():
				line.text += "\nПодходящих ингредиентов для продажи сейчас нет."
		choices.append(["Уйти","",&"leave"])
		refresh_answers()
		fit(region)
		return
	elif action == &"family":
		var families := simulation.society.families
		var ok := families.propose(simulation,resident,response[3])
		line.text = families.description(families.hero_name,simulation.society.last_day) if ok else "Сейчас это невозможно."
		choices = [["Уйти","",&"leave"]]
		refresh_answers()
		fit(region)
		return
	elif action == &"pharmacy":
		var store := simulation.society.pharmacy
		var side := Simulation.Factions.of(resident)
		var total := simulation.merit_balance()
		line.text = store.info(simulation.society,side) + "\nТвои заслуги · %d" % total
		choices = []
		if store.teacher(resident):
			choices.append(["Передать один плод · +500 заслуг","",&"sect_supply",&"fruit"])
			choices.append(["Передать недостающие корни и ядра для одной варки","",&"sect_supply",&"materials"])
		if resident.office in [&"sect_head",&"crimson_head"]:
			line.text += "\n" + simulation.society.campaigns.Warrants.bulletin(simulation.society,side)
			choices.append(["Попросить у главы пилюлю для себя","",&"sect_supply",&"request"])
		choices.append(["Уйти","",&"leave"])
		refresh_answers()
		fit(region)
		return
	elif action == &"sect_supply":
		simulation.sect_pharmacy(resident,response[3])
		line.text = simulation.hero_notice
		choices = [["Хранилище","",&"pharmacy"],["Уйти","",&"leave"]]
		refresh_answers()
		fit(region)
		return
	elif action == &"village_buy":
		simulation.buy_village_herb(resident, response[3], response[4])
		var updated := lines_for(resident)
		line.text = simulation.hero_notice + "\n" + updated[0]
		choices = updated[1]
		refresh_answers()
		fit(region)
		return
	elif action == &"pledge":
		line.text = "После присяги Багровая Звезда станет твоим врагом. Вступление в секту Трёх Ветвей прекратит гражданство."
		choices = [["Принести присягу", "", &"join_city"], ["Уйти", "", &"leave"]]
		refresh_answers()
		fit(region)
		return
	elif action in [&"join_city", &"release", &"crimson"]:
		if action == &"crimson":
			simulation.crimson_trade(resident, response[3])
		else:
			simulation.citizenship(resident, action == &"join_city")
		line.text = simulation.hero_notice
		choices = [["Уйти", "", &"leave"]]
		refresh_answers()
		fit(region)
		return
	elif action == &"lord_offer":
		var terms: Dictionary = response[3]
		profile.hide()
		line.text = "«%s» · Заложение Основ 10. Можешь заплатить сразу или встать в стражу. За 8 часов в пределах 12 м от любых наших ворот спишу 16 серебра в конце дня. Жалованья нет. Пропустишь три полных дня подряд — станешь врагом города." % terms.name
		choices = [["Купить за %d" % terms.price, "", &"lord_cash", terms], ["Взять за службу · %d смен" % ceili(terms.price / 16.0), "", &"lord_credit", terms], ["Уйти", "", &"leave"]]
		refresh_answers()
		fit(region)
		return
	elif action in [&"lord_cash", &"lord_credit"]:
		simulation.obtain_lord_manual(resident, action == &"lord_credit", response[3])
		line.text = simulation.hero_notice
		choices = [["Уйти", "", &"leave"]]
		refresh_answers()
		fit(region)
		return
	elif action == &"transport":
		show_transport()
		return
	elif action == &"road_buy":
		if simulation.transport_purchase(resident,response[3]):
			dismiss()
		else:
			line.text = simulation.hero_notice
			fit(region)
		return
	elif action == &"portal":
		if simulation.use_portal(resident, response[3]):
			dismiss()
			portal_used.emit()
		else:
			line.text = simulation.hero_notice
			fit(region)
		return
	elif action == &"crimson_trial":
		var book := Simulation.Cultivation.CRIMSON
		var seconds := ("%.1f" % Simulation.Admission.duration(book, simulation.hero.traits)).replace(".", ",")
		line.text = "Мы принимаем и смертных. Встань на красную звезду во дворе и медитируй %s с без перерыва (M). Получишь форму и изучишь «Сердце Багровой Звезды». Три города и Три Ветви станут твоими врагами." % seconds
		choices = [["Принять испытание", "", &"apply", book], ["Отказаться", "", &"leave"]]
		refresh_answers()
		fit(region)
		return
	elif action == &"leave_sect":
		line.text = "После выхода ты станешь свободным странником. Изученные техники сохранятся. Для возвращения придётся снова пройти отбор."
		choices = [["Выйти из секты", "", &"confirm_departure"], ["Остаться", "", &"leave"]]
		refresh_answers()
		fit(region)
		return
	elif action == &"confirm_departure":
		simulation.leave_sect(resident)
		line.text = simulation.hero_notice
		choices = [["Уйти", "", &"leave"]]
		refresh_answers()
		fit(region)
		return
	elif action == &"admission":
		var traits := simulation.hero.traits
		line.text = traits.identity() + "\nИспытание открыто для всех. Выбери ветвь и медитируй на мозаике без перерыва (M). Затем получишь форму и изучишь технику."
		choices = []
		for branch: int in Sect.Cultivation.BRANCHES:
			var seconds := Simulation.Admission.duration(branch, traits)
			var label := "%s · %.1f с" % [Sect.Cultivation.MANUALS[branch].name, seconds]
			choices.append([label.replace(".", ","), "", &"apply", branch])
		refresh_answers()
		fit(region)
		return
	elif action == &"apply":
		if simulation.request_admission(resident, response[3]):
			dismiss()
			return
		line.text = "Подойди ближе, чтобы подать заявку."
	elif action == &"lesson":
		if simulation.attend_lesson(resident):
			dismiss()
			return
		line.text = "Приходи на мозаику с 10 до 14 часов."
	elif action == &"news" or action == &"news_page":
		profile.hide()
		style_label(line, 15, INK)
		line.add_theme_constant_override("line_spacing", 0)
		var stories := simulation.tavern_news(resident.home_city).split("\n\n")
		var page: int = response[3] if action == &"news_page" else 0
		if stories.size() > 2:
			page = mini(page, stories.size() - 1)
			line.text = stories[page]
			choices = []
			for other in stories.size():
				if other != page:
					var title := stories[other].get_slice("\n", 0)
					choices.append([title, "", &"news_page", other])
			choices.append(["Закончить разговор", "", &"leave"])
			refresh_answers()
			fit(region)
			return
		line.text = "\n\n".join(stories)
	elif not action.is_empty():
		merit_menu(action, response[3] if response.size() > 3 else -1, response[4] if response.size() > 4 else "")
		return
	elif response.size() > 2:
		var result := simulation.answer_companion(resident, response[2])
		if result.has("error"):
			line.text = result.error
			fit(region)
			return
		refresh_profile()
		if not result.bonus.is_empty():
			line.text += "\n" + result.bonus
	choices = []
	refresh_answers()
	fit(region)

func refresh_answers() -> void:
	for button in answers.get_children():
		answers.remove_child(button)
		button.queue_free()
	if choices.is_empty():
		add_answer("Закончить разговор · E", dismiss)
		return
	for index in choices.size():
		add_answer("%d. %s" % [index + 1, choices[index][0]], choose.bind(index))
	if at_alchemist():
		add_answer("%d. Мануалы, пилюли и продажа трав" % (choices.size() + 1), supplies_requested.emit)
	elif resident.is_trading_post_keeper():
		add_answer("%d. Трофеи, руда и книги ковки" % (choices.size() + 1), hunt_trade_requested.emit)

func add_answer(caption: String, action: Callable) -> void:
	var button := Button.new()
	button.text = caption
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.y = 31
	button.pressed.connect(action)
	answers.add_child(button)

func handle_key(key: Key) -> void:
	if key == KEY_ESCAPE or (key == KEY_E and choices.is_empty()):
		dismiss()
	elif key >= KEY_1 and key <= KEY_9:
		var index := key - KEY_1
		if index == choices.size() and not choices.is_empty() and resident != null:
			if at_alchemist():
				supplies_requested.emit()
			elif resident.is_trading_post_keeper():
				hunt_trade_requested.emit()
			return
		choose(index)

func at_alchemist() -> bool:
	return resident != null and resident.alive and resident.office == &"alchemist"

func dismiss() -> void:
	resident = null
	hide()

func fit(bounds: Rect2) -> void:
	region = bounds
	if visible:
		size = Vector2(minf(560, region.size.x - 24), 0)
		place_at_bottom()

func shrink_to_content() -> void:
	if visible:
		size.y = get_combined_minimum_size().y

func place_at_bottom() -> void:
	position = Vector2(region.get_center().x - size.x * 0.5, region.end.y - size.y - 12)

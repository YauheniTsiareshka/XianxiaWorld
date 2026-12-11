extends PanelContainer

signal supplies_requested
signal hunt_trade_requested

const TownResident = preload("res://town_resident.gd")
const Dialogue = preload("res://town_dialogue.gd")
const INK := Color("eef1e6")
const MUTED := Color("adbdbe")
const GOLD := Color("dcc498")

var resident: TownResident
var speaker := Label.new()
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
	for label: Label in [speaker, profile, line]:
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
	var known: Array = Dialogue.LINES.get(person.person_name, [])
	var first_office: StringName
	match person.person_name:
		"Ло Вэнь": first_office = &"alchemist"
		"Сунь Бо": first_office = &"tavern"
		"Чжао Мин", "У Цзянь", "Хань Ши": first_office = &"guard"
	if not known.is_empty() and (first_office.is_empty() or person.office == first_office):
		return known
	match person.office:
		&"alchemist":
			return ["Заходи. Скажи, какие тебе нужны пилюли. У меня бывает работа для сборщиков трав.",
				[["Где искать травы?", "За стенами. Приноси заказ целиком, и я отсчитаю серебро."]]]
		&"lord":
			return ["Чем могу помочь путнику?", [["Что есть на площади?", "Портал ведёт в соседний город. Для поединков отведена арена, а у журавля собирается ци."]]]
		&"tavern":
			return ["Заходи. Если устанешь с дороги, всегда найдётся свободная скамья.", [["Кто держит таверну?", "Мне доверили место с одобрения лорда. Теперь я отвечаю за постояльцев."]]]
		&"guard":
			return ["Я %s, городской стражник. Кто ты и зачем пришёл?" % person.person_name, [
				["Я путник, ищу ночлег.", "Таверна в городской черте. Проходи."],
				["Я везу товар.", "Торговцы идут на пост. Оружие держи при себе."],
				["Хочу начать культивацию.", "Спроси про мануалы у алхимика."],
			]]
	var activity := person.activity if not person.activity.is_empty() else "Осматриваюсь и ищу своё место."
	return ["Я %s. %s" % [person.person_name, activity], [["Как тебе живётся в городе?", person.personality]]]

func start(person: TownResident) -> bool:
	var dialogue := lines_for(person)
	if dialogue.is_empty():
		return false
	resident = person
	speaker.text = "%s · %s" % [person.person_name, person.role]
	var status := "%s · %s" % [person.stage, person.activity] if not person.activity.is_empty() else person.stage
	if not person.faction.is_empty():
		status += "\nФракция · " + person.faction
	profile.text = "%s\n%s" % [status, person.personality]
	line.text = dialogue[0]
	choices = dialogue[1]
	refresh_answers()
	show()
	fit(region)
	return true

func choose(index: int) -> void:
	if not visible or index < 0 or index >= choices.size():
		return
	var response: Array = choices[index]
	line.text = "%s\n\n%s" % [response[0], response[1]]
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
		add_answer("%d. Мануалы и пилюли" % (choices.size() + 1), supplies_requested.emit)
	elif resident.is_trading_post_keeper():
		add_answer("%d. Продать шкуры и клыки" % (choices.size() + 1), hunt_trade_requested.emit)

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

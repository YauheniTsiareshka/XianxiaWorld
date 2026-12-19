extends ColorRect

# Keep the world paused while choosing commitments and transferring goods.
const Council = preload("res://clan_council_panel.gd")
const INK := Color("f5edce")
const JADE := Color("a6e3c9")
const GOLD := Color("f5ca7a")
var book := PanelContainer.new()
var text := Label.new()
var reply := Label.new()
var actions := VBoxContainer.new()
var scroll := ScrollContainer.new()
var pages: Array[Button]=[]
var page := 0
var world
var charter_name:=LineEdit.new()
var found_dialog:=ConfirmationDialog.new()
var proposal:=""

static func style(fill: Color,border: Color) -> StyleBoxFlat:
	var frame := StyleBoxFlat.new()
	frame.bg_color=fill
	frame.border_color=border
	frame.set_corner_radius_all(7)
	frame.set_border_width_all(1)
	frame.content_margin_top=8
	frame.content_margin_bottom=8
	frame.content_margin_left=12
	frame.content_margin_right=12
	return frame

func button(title:String, callback: Callable) -> Button:
	var b:=Button.new()
	b.text=title
	b.custom_minimum_size.y=42
	b.add_theme_font_size_override("font_size",17)
	b.add_theme_color_override("font_color",INK)
	b.add_theme_stylebox_override("normal",style(Color("233e3b"),Color("48645a")))
	b.add_theme_stylebox_override("hover",style(Color("30574f"),JADE))
	b.add_theme_stylebox_override("pressed",style(Color("704f2e"),GOLD))
	b.pressed.connect(callback)
	return b

func _ready() -> void:
	name="PathPanel"
	found_dialog.ok_button_text="Подтвердить"
	found_dialog.cancel_button_text="Отмена"
	found_dialog.confirmed.connect(confirm_charter)
	add_child(found_dialog)
	charter_name.max_length=28
	charter_name.custom_minimum_size=Vector2(350,44)
	charter_name.add_theme_font_size_override("font_size",18)
	charter_name.placeholder_text="Название владения"
	found_dialog.add_child(charter_name)
	hide()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color=Color(0.02,0.06,0.06,0.73)
	add_child(book)
	book.add_theme_stylebox_override("panel",style(Color("102523"),Color("bc9e65")))
	var body:=VBoxContainer.new()
	body.add_theme_constant_override("separation",10)
	book.add_child(body)
	var bar:=HBoxContainer.new()
	body.add_child(bar)
	for i in 5:
		var b:=button(["Обитель","Фракции","Семья","Совет","Поиски"][i],open_tab.bind(i))
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		b.toggle_mode=true
		pages.append(b)
		bar.add_child(b)
	bar.add_child(button("Закрыть  ×",hide))
	body.add_child(scroll)
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll.follow_focus=true
	var column:=VBoxContainer.new()
	column.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation",12)
	scroll.add_child(column)
	column.add_child(text)
	column.add_child(actions)
	actions.add_theme_constant_override("separation",5)
	body.add_child(reply)
	for label in [text,reply]:
		label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_font_size_override("font_size",17)
		label.add_theme_color_override("font_color",JADE if label==text else GOLD)
		label.add_theme_constant_override("line_spacing",5)
	resized.connect(fit)
	# Wrapped captions can initially request the height of one character per line.
	book.minimum_size_changed.connect(fit,CONNECT_DEFERRED)

func fit() -> void:
	book.size=Vector2(minf(size.x-32,760),minf(size.y-60,690))
	book.position=(size-book.size)*0.5

func open_tab(index:int) -> void:
	page=index
	for i in pages.size():
		pages[i].set_pressed_no_signal(i==page)
	reply.text="Время остановлено · P или Esc для выхода"
	scroll.scroll_vertical=0
	refresh()

func present(sim) -> void:
	world=sim
	show()
	open_tab(page)
	fit()

func refresh() -> void:
	for child in actions.get_children():
		actions.remove_child(child)
		child.queue_free()
	var s=world.society
	if page==4:
		text.text=s.expeditions.status(world)
		for pair in s.expeditions.actions(world):
			append_action(pair[0],pair[1])
	elif page==0:
		text.text=s.abodes.status(world)
		for pair in s.abodes.actions(world):
			append_action(pair[0],pair[1])
	elif page==3:
		text.text=Council.status(world)
		for pair in Council.actions(world):
			append_action(pair[0],pair[1])
	elif page==2:
		text.text=s.families.houses.status(world)
		for pair in s.families.houses.actions(world):
			append_action(pair[0],pair[1])
	else:
		var r=world.migration.realms
		if not r.seat.is_empty():
			var v:Dictionary=r.home(world.migration)
			text.text="Ваше владение · %s · область №%d\n%s  ·  %d/%d жителей  ·  охрана %d\nМесто %.2f / %.2f км"%[v.name,r.seat.area,"Лорд города" if v.lord==-1 else "Глава секты",v.members.size(),r.Domain.capacity(v),v.guard,v.point.x/1000,v.point.y/1000]
			if v.lord==-1:
				text.text+="\nКазна %d серебра · продано %d товаров"%[v.treasury,v.sold]
				if v.capital:text.text+="\nСтолица · "+v.realm
				var crowns=world.migration.crowns
				var code:int=crowns.key(r.seat.area,r.seat.index)
				if crowns.courts.has(code):
					var c:Dictionary=crowns.courts[code]
					text.text+="\nЛегитимность %d/100 · репутация %d · признали %d"%[c.legitimacy,c.reputation,c.recognized.size()]
					if c.crown:text.text+="\n"+c.empire+" · Вы на престоле"
					text.text+="\nПрямых подданных городов · %d"%crowns.subjects(code)
				append_action("domain_fund","Пополнить казну · 100 серебра")
			else:
				text.text+="\nУчеников %d из 6 · запасы %d"%[r.pupils(v),v.stock]
				append_action("domain_fund","Купить 10 ед. припасов для секты · 100 серебра")
			append_action("domain_leave","Сложить полномочия…")
		else:
			text.text=s.factions.rule.status(world)
			if s.factions.hero==-1 and not world.Yin.joined(world):
				text.text+="\n\nСобственное владение · выбери свободное место за городом. Новое поселение возникнет там, где ты стоишь. В него смогут переехать переселенцы."
				append_action("domain_city","Основать город · Заложение Основ · %d серебра"%r.CITY_PRICE)
				append_action("domain_school","Основать секту · Создание Ядра · %d серебра"%r.SCHOOL_PRICE)
			for item in s.factions.rule.options(world):
				append_action(item.id,item.label)

func append_action(id:String,title:String) -> void:
	var b:=button("",choose.bind(id))
	b.tooltip_text=title
	var caption:=Label.new()
	caption.text=title
	caption.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	caption.add_theme_font_size_override("font_size",17)
	caption.add_theme_color_override("font_color",INK)
	caption.mouse_filter=Control.MOUSE_FILTER_IGNORE
	caption.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	b.add_child(caption)
	caption.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	caption.offset_left=14
	caption.offset_right=-14
	caption.minimum_size_changed.connect(func(): b.custom_minimum_size.y=maxf(42,caption.get_minimum_size().y+14))
	actions.add_child(b)

func confirm_charter() -> void:
	var r=world.migration.realms
	if proposal=="leave":reply.text=r.resign(world.migration)
	else:reply.text=r.found(world,proposal,charter_name.text)
	world.hero_notice=reply.text
	refresh()

func charter(kind:String) -> void:
	var r=world.migration.realms
	var v:Dictionary=r.home(world.migration)
	if kind=="fund":
		if v.is_empty() or world.silver<100:
			reply.text="Не хватает серебра."
			return
		if v.master==-1 and v.stock>90:
			reply.text="На складе нет места для партии."
			return
		world.silver-=100
		if v.lord==-1:v.treasury+=100
		else:v.stock+=10
		reply.text="Вклад принят."
		refresh()
		return
	proposal=kind
	charter_name.visible=kind!="leave"
	if kind=="leave":
		found_dialog.title="Сложить полномочия"
		found_dialog.dialog_text="Владение останется в мире. Вернуть вложения нельзя."
	else:
		var issue:String=r.founding_problem(world,kind)
		if not issue.is_empty():
			reply.text=issue
			return
		charter_name.text=""
		found_dialog.title="Город · %d серебра"%r.CITY_PRICE if kind=="city" else "Секта · %d серебра"%r.SCHOOL_PRICE
		found_dialog.dialog_text="Введите название. Строительство начнётся здесь."
	found_dialog.popup_centered(Vector2i(510,170))
	if charter_name.visible:charter_name.grab_focus()

func choose(id:String) -> void:
	if page==1 and id.begins_with("domain_"):
		charter(id.trim_prefix("domain_"))
		return
	var s=world.society
	match page:
		0: reply.text=s.abodes.act(world,id)
		1: reply.text=s.factions.rule.act(world,id)
		2: reply.text=s.families.houses.act(world,id)
		3: reply.text=Council.act(world,id)
		4: reply.text=s.expeditions.act(world,id)
	world.hero_notice=reply.text
	if page==4 and s.expeditions.trials.has(-1) and s.expeditions.trials[-1].ready>world.elapsed:
		hide()
		return
	refresh()

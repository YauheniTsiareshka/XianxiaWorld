extends PanelContainer
const Actions=preload("res://yin_hero.gd")
const Art=Actions.Art
const ICE:=Color("9bf0e0")
const LIGHT:=Color("f4ebd0")
const GOLD:=Color("eac377")
const INK:=Color("151b29")
const ROBE:=Color("72babd")
const BLOOD:=Color("ff877f")
var host:Control
var list:=VBoxContainer.new()
var aim:=Vector2.ZERO
var page:=""
var error:=""
var ticks:=0.0

func _init() -> void:
	hide()
	z_index=30
	var style:=StyleBoxFlat.new()
	style.bg_color=Color("111e27f7")
	style.border_color=Color("508381")
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(15)
	add_theme_stylebox_override("panel",style)
	var scroll:=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	list.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation",7)
	scroll.add_child(list)

func text_line(t:String,color:=LIGHT,points:=17) -> Label:
	var label:=Label.new()
	label.text=t
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size",points)
	label.add_theme_color_override("font_color",color)
	list.add_child(label)
	return label

func option(t:String,cmd:String,target:=Vector2.INF,enabled:=true,mark:=-1) -> void:
	var btn:=Button.new()
	btn.text=t
	btn.alignment=HORIZONTAL_ALIGNMENT_LEFT
	btn.add_theme_font_size_override("font_size",17)
	btn.custom_minimum_size.y=38
	btn.disabled=not enabled
	btn.focus_mode=Control.FOCUS_NONE
	if mark>=0:
		btn.icon=seal_icon(mark)
	btn.pressed.connect(perform.bind(cmd,target))
	list.add_child(btn)

static func seal_icon(id:int) -> Texture2D:
	var g:=Gradient.new()
	g.colors=PackedColorArray([ICE,GOLD])
	var image:=Image.create(32,32,false,Image.FORMAT_RGBA8)
	for i in 32:
		for j in 32:
			var r:=Vector2(i-15.5,j-15.5)
			var d:=r.length()
			if d>15:continue
			var line:=d>=13
			match id:
				0:line=line or absf(r.x-5*sin(r.y*0.4))<1.6
				1:line=line or absf(absf(r.x)+absf(r.y)-9)<1.5 or absf(r.x)<1.5
				2:line=line or absf(absf(r.x)+r.y-4)<1.5 or absf(absf(r.x)+r.y+3)<1.5
				5:line=line or absf(r.x+r.y*0.52)<1.6 or (absf(d-8)<1.5 and absf(r.y)>3)
				6:line=line or absf(absf(r.x)+r.y+3)<1.5 or (absf(r.y)<6 and absf(absf(r.x)-6)<1.3)
				3:line=line or absf(d-7)<1.5 or absf(r.x)<1.5 or absf(r.y)<1.5
				_:line=line or (absf(r.y)<10 and (absf(absf(r.x)-6)<1.3 or (absf(r.x)<6 and posmod(j,5)<2)))
			image.set_pixel(i,j,g.sample(d/15) if line else INK)
	return ImageTexture.create_from_image(image)

func perform(cmd:String,target:Vector2) -> void:
	if cmd=="close":
		hide()
		return
	var s=host.simulation
	if cmd in ["take","steal"] and page!=fingerprint(Actions.branch(s)):
		refresh()
		return
	if Actions.act(s,cmd,target):
		host.refresh_character()
		if cmd in ["call","guard","shield","step","reverse","leave"]:
			hide()
			return
		error=""
	else:error="Действие не удалось. Проверьте запас ци, расстояние и состояние печати."
	refresh()

func open_panel(view:Control) -> void:
	host=view
	aim=view.center+(view.cursor_position()-view.area.get_rect().get_center())/view.display_tile()
	size=Vector2(minf(490,view.size.x-32),minf(645,view.size.y-44))
	position=Vector2(16,(view.size.y-size.y)*0.5)
	error=""
	show()
	refresh()

func _process(delta:float) -> void:
	if not visible:return
	ticks+=delta
	if ticks<0.45:return
	ticks=0
	if not host.hero.visible:
		hide()
		return
	var a=Actions.branch(host.simulation)
	if a==null:
		hide()
		return
	if page!=fingerprint(a):refresh()

func fingerprint(a) -> String:
	var s=host.simulation
	var m:Dictionary=a.yin.hero
	var p:Dictionary=m.get("puppet",{})
	return str([a.day,a.yin.vault.size(),m.get("due"),p.get("danger"),p.get("awake"),m.get("cooldown",0)<=0,s.hero.injured,
		s.hero_point.distance_to(a.yin.point)<=22,mini(31,int(s.hero.qi/30)),Actions.nearby(s).get("body",{}).get("key")])

func refresh() -> void:
	var s=host.simulation
	var a=Actions.branch(s)
	if a==null:
		hide()
		return
	page=fingerprint(a)
	var y=a.yin
	var c=s.hero
	var m:Dictionary=y.hero
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	text_line("Секта Трупа Инь",GOLD,24)
	var dist:float=s.hero_point.distance_to(y.point)
	var here:=dist<=22
	text_line("Вечная Зима   ·   %.2f / %.2f км   ·   %.0f м до ворот"%[y.point.x/1000,y.point.y/1000,dist],ICE)
	if error!="":text_line(error,BLOOD)
	var brotherhood=y.community
	if brotherhood.leader!="":
		var camp:Vector2=brotherhood.camp
		var distance:float=camp.distance_to(s.hero_point)
		text_line("%s · %s"%[brotherhood.NAME,"война с Инь" if y.council.war else "перемирие" if y.council.truce>a.day else "мир"],GOLD,20)
		text_line("Лагерь %.3f / %.3f км · %.0f м · %d душ · %d соратников"%[camp.x/1000,camp.y/1000,distance,brotherhood.members.size(),y.council.residents.size()],ICE)
		if m.is_empty():
			var member:bool=y.council.hero!=""
			if not member:text_line("У лагеря выбери технику и вступи в братство. Клятва отменит прежнее членство.")
			else:
				for home in y.council.relations:
					text_line(a.land.sites[home].name+" · "+y.council.relations[home].status,ICE,15)
				text_line("Вторая книга доступна после освоения первой до 10-го уровня.")
			for i in Art.C.SOUL_BOOKS:
				if member and c.manual_levels[i]>0:continue
				var book:Dictionary=Art.C.MANUALS[i]
				var other:int=c.manual_levels[Art.C.UNBOUND if i==Art.C.HAVEN else Art.C.HAVEN]
				var ready:bool=c.manual_levels[i]>0 or other==0 or other>=10
				option(("Изучить " if member else "Вступить · ")+book.name+" · +%d атаки, +%d поглощения"%[book.attack,book.absorption],"unbound" if i==Art.C.UNBOUND else "haven",Vector2.INF,distance<=15 and ready)
			if member:
				option("Покинуть братство","depart")
				option("Закрыть · Y","close")
				return
	if m.is_empty():
		text_line("Испытание у хранителя табличек",GOLD,20)
		text_line("Нужны изученная техника, 100 ци и 6 свободных единиц сознания. Во время травмы и прорыва испытание недоступно.")
		text_line("Клятва прекращает прежнее членство. Сначала завершите службу, поручения и сложите полномочия. Секта получит частицу души. Верните пустой гроб для выхода. На рубежах 10, 30 и 100 лет хранитель проверяет развитие. За просрочку назначается долг.")
		text_line("Первое поручение — найти тело. Слуга может взбунтоваться. Не оставляйте его без присмотра.",ICE)
		option("Принести клятву и получить Писание","oath",Vector2.INF,here and Art.candidate(c),4)
		option("Уйти без клятвы   ·   Y","close")
		return
	var level:int=c.manual_levels[Art.C.YIN]
	var free:int=c.consciousness()-c.gear.used
	text_line("Келья %d   ·   Писание %d/40   ·   Заслуги %d"%[m.cell,level,m.merit],LIGHT,18)
	text_line("Ци %d   ·   Свободное сознание %d   ·   Печатей %d"%[c.qi,free,y.seals],ICE)
	text_line(m.notice,GOLD)
	var tablet:Dictionary=y.archive.tablets[m.cell]
	text_line("Нефритовая табличка №%d · %s"%[m.cell,"в архиве" if tablet.held else "у вас"],ICE)
	if tablet.secret>0:text_line(y.archive.TRUTH if tablet.secret==2 else y.archive.CLUE,BLOOD)
	if tablet.held and here:
		var price:int=y.archive.PRICE+tablet.debt
		option("Выкупить табличку · %d заслуг"%price,"redeem",Vector2.INF,m.merit>=price)
	if m.puppet.is_empty():
		var offers:=PackedStringArray()
		for i in y.archive.board.size():
			var band:Array=y.archive.BANDS[i]
			if not y.archive.board[i].filled:offers.append("%d–%d (+%d)"%band)
		text_line("Заказы до дня %d · %s"%[y.archive.board[0].until,", ".join(offers) if not offers.is_empty() else "выполнены"],ICE)
		text_line("Нужны тела с сохранностью от 30. Доплату получает первый доставивший.",LIGHT,15)
	if m.wanted>a.day:text_line("Розыск до дня %d"%m.wanted,BLOOD)
	if not m.puppet.is_empty():
		var v:Dictionary=m.puppet
		text_line("%s   ·   %d/%d   ·   Корпус %d   ·   Воля %d"%[v.body.name,v.level,v.max,v.hp,v.will])
		if v.has("memory") and v.memory.fragments>0:
			var memory:String="Обрывок памяти · "+v.memory.name
			if v.memory.manual>=0:memory+=" · "+Art.C.MANUALS[v.memory.manual].name
			if v.will>=70 and v.memory.face!="":memory+=" · убийца "+v.memory.face
			text_line(memory,BLOOD)
		text_line("%s   ·   Атака %d   ·   Поглощение %d"%[Art.WARN[v.danger],Art.attack(v),25*v.level],BLOOD if v.danger else ICE)
		option("Нить Инь · 30 ци · останется %d сознания"%(free if v.awake else free-Art.cost(v.body)),"call",Vector2.INF,Art.available(m,c,0),0)
		option("Охранять точку курсора при открытии · 12 м","guard",aim,Art.available(m,c,0))
		for k in range(1,4):
			option("%s · ур. %d · %d ци"%[Art.NAMES[k],1+10*k,Art.COST[k]],["","shield","step","reverse"][k],Vector2.INF,Art.available(m,c,k),k)
		if v.danger:
			option("Запечатать самостоятельно · 80 ци","bind")
			option("Позвать мастера · 5 заслуг","master",Vector2.INF,here and m.merit>=5)
		elif v.awake:option("Убрать в гроб для восстановления","rest")
		option("Разорвать связь навсегда","release")
	elif not m.cargo.is_empty():
		var b:Dictionary=m.cargo
		text_line("%s · ранг %d · сохранность %d/100"%[b.name,b.rank,b.quality])
		text_line("Нужно %d сознания, 200 ци и одна печать. Риск потерять тело и получить травму — %d%%."%[Art.cost(b),100-Art.chance(c,b)])
		if m.due<0:
			if here:option("Передать в зал гробов · +%d заслуг"%y.archive.quote(b,a.day),"deposit",Vector2.INF,y.vault.size()<6)
			option("Готовить в келье · сутки","prepare",Vector2.INF,here and y.seals>0 and free>=Art.cost(b) and c.qi>=200)
			option("Похоронить","bury")
		else:option("Завершить ритуал · день %d"%m.due,"finish",Vector2.INF,here and a.day>=m.due)
	else:
		var r:=Actions.nearby(s)
		if r.is_empty():
			text_line("Подойдите к останкам на 5 м. Родные могут забрать тело раньше вас. Вернитесь с гробом в келью.")
			var clues:=[]
			for b in a.bodies.ground.values()+s.migration.bodies.ground.values():
				if b.region==a.land.ID and not b.guarded:clues.append(b)
			clues.sort_custom(func(b,f):return b.point.distance_to(s.hero_point)<f.point.distance_to(s.hero_point))
			for b in clues.slice(0,3):
				text_line("%s   ·   %.3f / %.3f км   ·   %s"%[b.name,b.point.x/1000,b.point.y/1000,b.right],ICE)
		else:
			var b:Dictionary=r.body
			text_line("%s · ранг %d · %s · до дня %d"%[b.name,b.rank,b.right,b.until])
			var steal:bool=b.right=="кража"
			option("Могилу охраняет зверь" if b.guarded else ("Украсть · риск мести" if steal else "Положить в гроб"),"steal" if steal else "take",b.point,not b.guarded)
		if here:option("Получить тело со склада · в наличии %d"%y.vault.size(),"claim",Vector2.INF,not y.vault.is_empty())
		if here:option("Вернуть гроб и покинуть секту","leave")
	if not y.rogues.is_empty():
		text_line("Вольные души",GOLD,20)
		if y.community.leader!="":
			text_line("%s · %d участников · глава %s"%[y.community.NAME,y.community.members.size(),y.freedom.lives[y.community.leader].name],ICE)
		for soul in y.rogues:
			var r:Dictionary=y.freedom.lives[soul.body.key]
			var ties:=PackedStringArray()
			for role in r.get("links",{}):ties.append(role+" · "+r.links[role].name)
			text_line("%s · ур. %d · %s · %s"%[r.name,r.level,"человек" if r.has("human") else "марионетка",soul.intent],LIGHT)
			if not ties.is_empty():text_line("    "+", ".join(ties),ICE,15)
	if tablet.secret==2:
		text_line("Записи зала переселения",GOLD,20)
		if y.transfers.events.is_empty():text_line("Записей пока нет.",ICE)
		for row in y.transfers.events:
			text_line("День %d · %s · %s → %s · келья %d"%[row[0],row[1],row[2],row[3],row[5]],BLOOD if row[1]=="переселение" else ICE,16)
	option("Закрыть   ·   Y","close")

static func paint(v) -> void:
	var s=v.simulation
	var a=Actions.branch(s)
	if a==null:return
	var y=a.yin
	var layer:Node2D=v.spirit_layer
	var px:float=v.display_tile()
	var origin:Vector2=v.area.size*0.5
	if not y.hero.is_empty():
		var p:Dictionary=y.hero.puppet
		if p.get("awake",false):
			puppet(layer,origin+(s.hero_point-v.center)*px,origin+(p.point-v.center)*px,px,p,s.elapsed)
		var province=s.provinces.get(s.context.region_at(s.hero_point))
		var ledgers:=[s.migration.bodies,s.society.bodies]
		if province!=null:ledgers.append(province.bodies)
		for ledger in ledgers:
			for b in ledger.ground.values():
				if b.point.distance_to(v.center)>40:continue
				var center:Vector2=origin+(b.point-v.center)*px
				if ledger!=s.society.bodies:
					layer.draw_line(center-Vector2(0.7,0.2)*px,center+Vector2(0.7,0.2)*px,INK,px*0.44)
				layer.draw_arc(center,px,0,TAU,32,BLOOD if b.guarded else GOLD,1.8,true)
				layer.draw_string(ThemeDB.fallback_font,center+Vector2(-20,-px),"Y · "+b.name,HORIZONTAL_ALIGNMENT_LEFT,-1,15,ICE)
	if y.community.leader!="" and y.community.camp.distance_to(v.center)<60:
		var place:Vector2=origin+(y.community.camp-v.center)*px
		layer.draw_arc(place,4*px,0,TAU,48,GOLD,2,true)
		layer.draw_string(ThemeDB.fallback_font,place-Vector2(95,5*px),y.community.NAME,HORIZONTAL_ALIGNMENT_LEFT,-1,17,GOLD)
	var slot:=0
	for rogue in y.rogues:
		if rogue.point.distance_to(v.center)>50:continue
		var pos:Vector2=origin+(rogue.point-v.center)*px
		if y.community.members.has(rogue.body.key) and rogue.point.distance_to(y.community.camp)<1:
			pos+=Vector2.from_angle(2.4*slot)*px*2.7
			slot+=1
		var human:bool=rogue.get("human",false)
		if human and v.disciple_frames.size()==16:
			var img:Texture2D=v.disciple_frames[15 if rogue.intent=="культивация" else 12]
			var height:float=px*(v.LOTUS_HEIGHT_METERS if rogue.intent=="культивация" else v.HERO_HEIGHT_METERS)
			var span:=Vector2(height*img.get_width()/img.get_height(),height)
			layer.draw_texture_rect(img,Rect2(pos-span*Vector2(0.5,1.0),span),false,Color("d4f7ff"))
		else:puppet(layer,pos,pos,px,rogue,s.elapsed)
		var title:String="Глава · " if y.community.leader==rogue.body.key else ""
		layer.draw_string(ThemeDB.fallback_font,pos-Vector2(45,2*px),"%s%s · ур. %d · %s"%[title,rogue.body.name,rogue.level,rogue.intent],HORIZONTAL_ALIGNMENT_LEFT,-1,15,GOLD if human else ICE)

static func puppet(layer:CanvasItem,master:Vector2,foot:Vector2,px:float,p:Dictionary,clock:float) -> void:
	var tint:=BLOOD if p.danger>=2 else ICE
	var base:=foot+Vector2(0,0.07*sin(clock*4))*px
	var head:=base-Vector2(0,1.48)*px
	if master!=foot:
		var hand:=master-Vector2(0,1.05)*px
		var curve:=PackedVector2Array()
		for i in 17:
			var t:=i/16.0
			curve.append(hand.lerp(head,t)+Vector2(0,px*0.18*sin(PI*t)*sin(clock*6+5*t)))
		layer.draw_polyline(curve,Color(tint,0.85),1.6,true)
	layer.draw_circle(foot,px*0.45,Color("14142966"))
	for side in [-1,1]:
		layer.draw_line(base-Vector2(0,0.85)*px,base+Vector2(0.19*side,-0.05)*px,INK,px*0.18)
		layer.draw_line(base+Vector2(0,-1.15)*px,base+Vector2(0.47*side,-0.75)*px,Color("526071"),px*0.18)
	layer.draw_colored_polygon(PackedVector2Array([base+Vector2(-0.25,-1.3)*px,base+Vector2(0.25,-1.3)*px,base+Vector2(0.39,-0.25)*px,base+Vector2(-0.39,-0.25)*px]),INK)
	layer.draw_circle(head,px*0.24,Color("92b2ad"))
	layer.draw_rect(Rect2(head-Vector2(0.25,0.27)*px,Vector2(0.5,0.15)*px),INK)
	layer.draw_line(head-Vector2(0.17,0)*px,head+Vector2(0.17,0)*px,tint,2.0)
	layer.draw_line(head-Vector2(0,0.14)*px,head+Vector2(0,0.38)*px,GOLD,px*0.12)
	if p.shield:layer.draw_arc(base-Vector2(0,0.8)*px,px,0,TAU,36,tint,2,true)

static func hall(v,at:Vector2) -> void:
	var px:float=v.pixels
	var origin:Vector2=v.screen(at)
	v.draw_circle(origin,px*21,Color("11192b80"))
	for i in 9:
		var angle:=TAU*i/9.0
		v.draw_arc(origin,px*21,angle-0.31,angle+0.31,18,ICE,2,true)
		var stone:=origin+Vector2.from_angle(angle)*px*21
		v.draw_circle(stone,px*0.36,INK)
		v.draw_circle(stone,px*0.18,GOLD)
	if not v.temples.is_empty():
		v.sprite(v.temples[0],at+Vector2(0,-7),12,Color("577290"))
		v.label(v.screen(at+Vector2(-4,-7)),"Зал переселения · закрыт",GOLD,14,true)
	for side in [-1,1]:
		if not v.temples.is_empty():v.sprite(v.temples[-1],at+Vector2(10*side,2),9,ROBE)
		v.label(v.screen(at+Vector2(10*side-3,3)),"Зал гробов" if side<0 else "Таблички",ICE,15,true)
		for i in 3:
			if not v.houses.is_empty():v.sprite(v.houses[0],at+Vector2((5+i*4)*side,11),4,Color("94b2c1"))
		var pillar:=origin+Vector2(side*3,18)*px
		v.draw_rect(Rect2(pillar-Vector2(0.55,5)*px,Vector2(1.1,5)*px),INK)
		v.draw_circle(pillar-Vector2(0,4)*px,0.24*px,ICE)
	v.draw_line(origin+Vector2(-4,13)*px,origin+Vector2(4,13)*px,INK,0.9*px)
	v.draw_line(origin+Vector2(-4,12.6)*px,origin+Vector2(4,12.6)*px,ROBE,0.15*px)
	for i in 24:
		var pos:=origin+Vector2.from_angle(i*2.4+v.date)*px*(11+7*sin(i))
		v.draw_circle(pos,px*4,Color(ICE,0.055))
	v.draw_circle(origin,px*2,INK)
	v.draw_arc(origin,px*1.6,0,TAU,32,ICE,2,true)
	v.label(origin+Vector2(-1,0)*px,"Инь",ICE,18,true)

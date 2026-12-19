extends Control

# Observer view. Switching between the atlas and a local tile never moves
# the hero, advances time, or creates another simulation.
const Art = preload("res://raster_art.gd")
const MineArt = preload("res://mine_art.gd")
const Mountain = preload("res://mountain_view.gd")
const Province = preload("res://settled_province.gd")
const Land = preload("res://province_land.gd")
const Winter = preload("res://winter_land.gd")
const ICON := {"город":"eeb65e","секта":"ad94e4","деревня":"78c597",
	"shrine":"ffdf80","mine":"94623b","ruin":"bd5864","cave":"486594","spring":"008c93"}
const INK := Color("152f3c")
const LIGHT := Color("f0f7f5")
signal focused(point: Vector2)
const Growth=preload("res://regional_settlements.gd")
var villages:Array=[]
var camps:Array=[]
var province: Province
var atlas := false
var with_hero := false
var camera := Vector2.ZERO
var pixels := 40.0
var date := 0.0
var houses: Array[AtlasTexture]
var actors: Array[AtlasTexture]
var temples := []
var shrines:Array[AtlasTexture] = []
var trail := -1
const SHRINE_PANEL := 310.0
var fauna := {}
const Belo=preload("res://belozerye_art.gd")
var strides: Dictionary = {}

func draw_native(id:int, person_name:String, role:int, foot:Vector2, tint:Color) -> void:
	if not strides.has(id):
		strides[id]=Belo.Gait.new()
	var gait:Belo.Gait=strides[id]
	var pose:=gait.follow(foot,date*Province.Lake.DAY)
	var frames:=Belo.frames(Belo.outfit(person_name,role))
	if frames.is_empty():
		return
	var tex:=frames[pose]
	var span:=tex.get_size()*(1.8*pixels/tex.get_height())
	var mirror:bool=gait.facing==Belo.Resident.Facing.WEST
	draw_set_transform(screen(foot),0,Vector2(-1 if mirror else 1,1))
	draw_texture_rect(tex,Rect2(-span*Vector2(0.5,1.0),span),false,tint)
	draw_set_transform(Vector2.ZERO)

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()

func bind(region: Province, settlements: Array=[], bands: Array=[]) -> void:
	strides.clear()
	villages=settlements
	camps=bands
	if region != province:
		trail = -1
	province = region
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = region!=null
	atlas = false
	z_index = 0
	if visible and houses.is_empty():
		houses = Art.grid_frames("res://art/region17-buildings.png",3,2)
		actors = Art.grid_frames("res://art/region17-residents.png",3,2)
		for species in ["fox","wolf","bear"]:
			fauna[species]=Art.grid_frames("res://art/%s-east.png"%species,4,3,false)
		temples = [Art.single_frame("res://art/pagoda-eight-winds.png"),Art.single_frame("res://art/pagoda-ash-clouds.png")]
	queue_redraw()

func sync(point: Vector2, scale_px: float, when: float) -> void:
	camera = point
	pixels = scale_px
	if floori(date)!=floori(when):
		strides.clear()
	date = when
	queue_redraw()

func toggle() -> void:
	atlas = not atlas
	z_index = 20 if atlas else 0
	mouse_filter = Control.MOUSE_FILTER_STOP if atlas else Control.MOUSE_FILTER_IGNORE
	queue_redraw()

func map_scale() -> float:
	var span: Vector2 = province.land.bounds.size
	return minf((size.x-64.0-panel_width())/span.x,(size.y-156.0)/span.y)

func panel_width() -> float:
	return SHRINE_PANEL if province.lake and size.x >= 925 and size.y >= 470 else 0.0

func shrine_row(index:int) -> Rect2:
	var h:=minf(60,(size.y-182)/6)
	return Rect2(18,112+index*h,SHRINE_PANEL-18,h-4)

func project(point: Vector2) -> Vector2:
	return (point-province.land.bounds.get_center())*map_scale()+size*0.5+Vector2(panel_width()*0.5,16)

func closest(cursor: Vector2) -> Dictionary:
	if panel_width()>0 and cursor.x<SHRINE_PANEL:
		for item in province.land.places:
			if item.kind=="shrine" and shrine_row(item.index).has_point(cursor):
				return item
	var best := 14.0
	var result := {}
	for item in province.land.sites+province.land.places+villages+camps:
		var distance := cursor.distance_to(project(item.point))
		if distance < best or (distance==best and item.get("kind")=="shrine"):
			best = distance
			result = item
	return result

func _gui_input(event: InputEvent) -> void:
	if not atlas:
		return
	if with_hero:
		if province.lake and event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
			var shrine:=closest(event.position)
			if shrine.get("kind")=="shrine":
				trail = -1 if trail==shrine.index else shrine.index
				queue_redraw()
				accept_event()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		var point: Vector2 = (event.position-size*0.5-Vector2(panel_width()*0.5,16))/map_scale()+province.land.bounds.get_center()
		var item := closest(event.position)
		if not item.is_empty():
			point = item.point
		if province.land.contains(point):
			toggle()
			focused.emit(point)
		accept_event()

func label(at: Vector2, text: String, color := LIGHT, points := 16, halo := false) -> void:
	var font := ThemeDB.fallback_font
	if halo:
		draw_string_outline(font,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,points,5,INK)
	draw_string(font,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,points,color)

func _draw() -> void:
	if province == null or size.x<50 or size.y<140:
		return
	if atlas:
		draw_map()
	else:
		draw_local()
		if province.ecology!=null: draw_snow()
		if province.lake:
			draw_trail()

func draw_trail() -> void:
	if Province.Lake.Legends.storm_in(province.day)==0:
		var t:=date*Province.Lake.DAY
		for i in 64:
			var at:=Vector2(fposmod(i*361.7-t*125,size.x),fposmod(i*245.6+t*460,size.y))
			draw_line(at,at+Vector2(-3,12),Color("b8e3ff",0.48),1.2,true)
	if trail<0 or not with_hero:
		return
	var shrine:Array=Province.Lake.Legends.PLACES[trail]
	var dir:=camera.direction_to(shrine[1])
	var metres:=camera.distance_to(shrine[1])
	if metres<=Province.Lake.Legends.REACH:
		trail=-1
		return
	var tip:=size*0.5+dir*minf(108,metres*pixels)
	var arrow:=PackedVector2Array([tip,tip-dir.rotated(-0.49)*19,tip-dir.rotated(0.49)*19])
	draw_circle(tip-dir*9,13,Color(INK,0.87))
	draw_colored_polygon(arrow,Color("ffdc86"))
	lake_caption("%s · %.0f м"%[shrine[0],metres],90,Color("ffdf80"))

func lake_caption(text:String,y:float,color:Color) -> void:
	var width:=ThemeDB.fallback_font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x
	var start:=Vector2(maxf(12,size.x-18-width),y)
	draw_rect(Rect2(start-Vector2(7,18),Vector2(width+14,24)),Color(INK,0.83))
	label(start,text,color,16)

func draw_shrine_row(i:int,icon:Texture2D) -> void:
	var rect:=shrine_row(i)
	var row:Array=Province.Lake.Legends.PLACES[i]
	var selected:=i==trail
	var hover:=rect.has_point(get_local_mouse_position())
	var accent:=Color("ffda85") if selected else LIGHT
	draw_rect(rect,Color("36545d") if hover or selected else Color("203e4a"))
	if selected:
		draw_rect(rect,accent,false,1.5)
	var at:=rect.position+Vector2(10,rect.size.y/2)
	draw_texture_rect(icon,Rect2(at-Vector2(0,15),Vector2(30,30)),false)
	label(at+Vector2(41,-2),row[0],accent,16)
	var status:String=Province.Cultivation.MANUALS[row[3]].name
	var days:int=province.legends.ready[i]-province.day
	if days>0:
		status+=" · ещё %d дн."%days
	elif row[3]==Province.Cultivation.PERUN:
		status+=" · в грозу"
	label(at+Vector2(41,16),status,Color("afcfd1"),13)

func draw_map() -> void:
	var land: Land = province.land
	draw_rect(Rect2(Vector2.ZERO,size),Color("142b38"))
	var outline := PackedVector2Array()
	for v in land.polygon:
		outline.append(project(v))
	draw_colored_polygon(outline,Color("94b885") if province.lake else Color("d8e6e9") if province.sand==null else Color("deaa72"))
	outline.append(outline[0])
	draw_polyline(outline,Color("82b9c9"),2,true)
	for place in land.places:
		var at := project(place.point)
		var r := maxf(4.0,place.radius*map_scale())
		match place.kind:
			"shrine": continue
			"peak":
				draw_colored_polygon(PackedVector2Array([at+Vector2(-r,r),at+Vector2(0,-r),at+Vector2(r,r)]),Color("9aa9bb"))
			"dune": draw_circle(at,r,Color("b66a40"),true,-1,true)
			"forest": draw_circle(at,r,Color("719b91"),true,-1,true)
			"lake","glacier": draw_circle(at,r,Color("87bed7"),true,-1,true)
			_: draw_circle(at,3,Color(ICON[place.kind]),true,-1,true)
	for i in range(1,Winter.RIVER.size() if province.ecology!=null else 0):
		draw_line(project(Winter.RIVER[i-1]),project(Winter.RIVER[i]),Color("87bed7"),3,true)
	for line in land.roads:
		draw_line(project(line[0]),project(line[-1]),Color("987d66"),2,true)
	for v in villages:
		var at:=project(v.point)
		draw_line(at,project(v.hub),Color("476758"),1,true)
		draw_rect(Rect2(at-Vector2(6,6),Vector2(12,12)),INK)
		var fill:=Color("ff806e") if v.owner else (Color("ffd16e") if v.city else Color("94efad"))
		draw_rect(Rect2(at-Vector2(4,4),Vector2(8,8)),fill)
		if v.capital:draw_arc(at,11,0,TAU,28,Color("fff2bf"),3,true)
		if v.master:draw_arc(at,8,0,TAU,24,Color("824ac4"),2,true)
	for g in camps:
		var at:=project(g.point)
		if g.fort:
			draw_rect(Rect2(at-Vector2(8,8),Vector2(16,16)),Color("793a37"))
			draw_rect(Rect2(at-Vector2(8,8),Vector2(16,16)),Color("ffbb96"),false,2)
		draw_circle(at,6,INK,true,-1,true)
		for y in [-1,1]:
			draw_line(at-Vector2(3,3*y),at+Vector2(3,3*y),Color("ff8873"),2,true)
	for p in province.people:
		if province.ecology!=null and province.ecology.trips.has(p.id):
			draw_circle(project(province.position(p,date)),3,Color("713ba5"))
		if p.start>=0:
			draw_circle(project(province.position(p,date)),4,Color("e57332"))
	for site in land.sites:
		var at := project(site.point)
		var radius := 5 if site.kind=="деревня" else 8
		draw_circle(at,radius+2,INK,true,-1,true)
		draw_circle(at,radius,Color(ICON[site.kind]),true,-1,true)
		if site.kind=="город" and size.x>730:
			label(at+Vector2(12,-6),site.name,LIGHT,15,true)
	if province.yin!=null:
		var brotherhood=province.yin.community
		if brotherhood.leader!="":
			var mark:=project(brotherhood.camp)
			draw_circle(mark,9,INK)
			draw_arc(mark,7,0,TAU,24,Color("f3cb78"),3,true)
			label(mark+Vector2(12,18),brotherhood.NAME+" · "+str(brotherhood.members.size()),Color("ffde98"),16,true)
		for soul in province.yin.rogues:
			if land.contains(soul.point):
				draw_circle(project(soul.point),3,Color("ffde98") if soul.get("human",false) else Color("94e6fa"))
	var gates: Array=[Province.Lake.GATE] if province.lake else [Province.Sands.GATE] if province.sand!=null else [province.crossing.palace,province.crossing.north_gate,province.crossing.Routes.WINTER_EXIT]
	for point: Vector2 in gates:
		var pin := project(point)
		draw_arc(pin,10,0,TAU,32,INK,4,true)
		draw_arc(pin,10,0,TAU,32,Color("79ffed"),2,true)
		if province.lake:
			label(pin+Vector2(-45,26),"Врата Белого озера",LIGHT,14,true)
		elif province.sand!=null:
			label(pin+Vector2(-45,26),"Огненная арка",LIGHT,14,true)
		elif point==province.crossing.palace:
			label(pin+Vector2(-45,26),"Вход · Руины дворца",LIGHT,14,true)
		elif point==province.crossing.Routes.WINTER_EXIT:
			label(pin+Vector2(-45,26),"Выход · Ледяной алтарь",LIGHT,14,true)
	if province.lake:
		if panel_width()>0:
			label(Vector2(19,103),"СВЯТЫНИ   ·   "+("ЛКМ — метка" if with_hero else "ЛКМ — осмотр"),Color("ffda85"),15)
		for i in Province.Lake.Legends.PLACES.size():
			var row:Array=Province.Lake.Legends.PLACES[i]
			var pin:=project(row[1])
			if trail==i:
				draw_dashed_line(project(camera),pin,Color("ffdf80"),2.5,6.0)
				draw_arc(pin,13,0,TAU,32,LIGHT,2,true)
			draw_circle(pin,9,INK)
			var icon:=preload("res://wanderer_scroll_style.gd").manual_icon(row[3])
			if icon!=null:
				if panel_width()>0:
					draw_shrine_row(i,icon)
				draw_texture_rect(icon,Rect2(pin-Vector2(8,8),Vector2(16,16)),false,Color.WHITE if province.day>=province.legends.ready[i] else Color("afa9ae"))
	var current := project(camera)
	draw_arc(current,13,0,TAU,32,Color("df6652"),2,true)
	var summary:=conditions() if province.ecology==null else "Вечная Зима · "+conditions()
	var homes:=province.free_beds()
	var total:=province.population
	for v in villages:
		total+=v.members.size()
		if date>=v.unsafe and not v.owner:homes+=Growth.Domains.capacity(v)-v.members.size()
	label(Vector2(19,60),"%s · %d жителей · свободно %d · поставок %d" % [summary,total,homes,province.deliveries],LIGHT,16)
	if villages or camps:
		label(Vector2(19,81),"Село ■ зелёное · город ■ золотой · захват ■ красный · секта ○ · лагерь × · крепость ⊠",LIGHT,14,true)
	var item := closest(get_local_mouse_position())
	var hint := "Красный круг — вы · Бирюзовые круги — переходы · Tab — вернуться" if with_hero else "Выберите место для осмотра   ·   Tab — вернуться"
	if not item.is_empty():
		hint = item.get("name","")
		if item.has("members"):
			hint=frontier_info(item)
		elif item.get("kind")=="shrine":
			hint += " · " + province.legends.status(item.index,province.day)
			if with_hero:
				hint+=" · ЛКМ — "+("снять метку" if trail==item.index else "отметить путь")
		elif item.has("trade"):
			var site_id := land.sites.find(item)
			var account: Dictionary = province.accounts[site_id]
			hint += "   ·   %s   ·   %d жителей   ·   %d серебра" % [item.trade,account.living,account.silver]
			if province.lake and site_id < Province.Lake.Legends.SHOPS.size():
				var book:int=Province.Lake.Legends.SHOPS[site_id]
				hint+=" · "+Province.Cultivation.MANUALS[book].name+" · E на площади"
			if province.sand!=null:
				hint+=" · руды %d · инструментов %d"%[account.stock[1],account.crafted[0]]
			elif province.ecology!=null:
				draw_depot(site_id)
		else:
			var node := node_at(item.point)
			if not node.is_empty():
				hint = node_text(node)
	label(Vector2(19,size.y-44),hint,LIGHT,15)
	var x := 14.0
	for kind in ICON:
		if not province.lake and kind=="shrine": continue
		if province.lake and kind in ["mine","spring","cave"]: continue
		if province.sand!=null and kind=="cave": continue
		draw_circle(Vector2(x,size.y-19),5,Color(ICON[kind]),true,-1,true)
		var text: String = Winter.LABELS.get(kind,kind.capitalize())
		if kind=="shrine": text="Святыни"
		if kind=="spring": text = "Источник" if province.sand==null else "Оазис"
		if kind=="cave": text = "Пещера"
		if kind=="ruin": text = "Врата" if province.lake else "Руины" if province.sand==null else "Арка"
		label(Vector2(x+10,size.y-14),text,LIGHT,14)
		x += 21+ThemeDB.fallback_font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x

func draw_depot(id: int) -> void:
	var sky := province.ecology
	var depot := sky.stores[id]
	var base := Vector2(12 if get_local_mouse_position().x>size.x*0.5 else size.x-260,80)
	draw_rect(Rect2(base,Vector2(248,251)),Color("112935f7"))
	draw_rect(Rect2(base,Vector2(248,251)),Color("78999f"),false,1)
	label(base+Vector2(12,21),"Склад поселения",Color("ffdc9a"),16)
	var rows: Array=sky.RESOURCES+sky.INDUSTRY+["Ледяное зеркало","Сердце зимы"]
	var counts: Array=depot.stock+depot.items+[depot.get("mirror",0),depot.get("heart",0)]
	for row in rows.size():
		var offset:=base+Vector2(12,42+row*18)
		label(offset,rows[row],LIGHT if counts[row]>0 else Color("8ba3ab"),14)
		label(offset+Vector2(199,0),str(counts[row]),Color("9fe9d2"),14)

func screen(point: Vector2) -> Vector2:
	return (point-camera)*pixels+size*0.5

func sprite(tex: Texture2D, foot: Vector2, width: float, tint: Color) -> void:
	if tex == null:
		return
	var span := tex.get_size() * (width*pixels/tex.get_width())
	draw_texture_rect(tex,Rect2(screen(foot)-span*Vector2(0.5,1.0),span),false,tint)

func frontier_info(item: Dictionary) -> String:
	if item.has("phase"):
		var stage: String={"camp":"в лагере","ambush":"в засаде","march":"в походе","return":"возвращаются"}[item.phase]
		var leader: String=""
		for p in item.members:
			if p.key==item.leader:leader=p.name
		return "%s №%d · %s · главарь %s · бойцов %d · оружия %d · дань %d"%["Крепость" if item.fort else "Шайка",item.id,stage,leader,item.members.size(),item.arms,item.tithe]+(" · стены %d/3"%item.wall if item.fort else "")
	var id:int=province.land.ID
	var text:="%s · %d/%d · стража %d"%[Growth.Domains.title(item),item.members.size(),Growth.Domains.capacity(item),item.guard]
	if item.city:
		text+=" · лорд %s · казна %d · продано %d"%[Growth.Domains.person(item,item.lord),item.treasury,item.sold]
	elif item.owner:text+=" · шайка №%d · дань %d"%[item.owner,item.tribute]
	else:text+=" · %s %d · отправлено %d%s"%[Growth.goods(id,item),item.stock,item.shipped," · разорена" if date<item.unsafe else ""]
	if item.patron and not item.owner:text+=" · под защитой "+villages[item.patron-1].name
	if item.master:text+=" · "+item.sect
	return text

func draw_local() -> void:
	var land: Land = province.land
	var viewport := Rect2(camera-size*0.5/pixels,size/pixels)
	var info := ""
	var inspect := ""
	for item in land.places:
		if not viewport.grow(item.radius).has_point(item.point):
			continue
		var point: Vector2 = item.point
		info = item.name
		var node := node_at(point)
		if not node.is_empty():
			info = node_text(node)
		match item.kind:
			"shrine":
				if shrines.is_empty():
					shrines=Art.grid_frames("res://art/belozerye/shrines.png",3,2)
				info += " · " + province.legends.status(item.index,province.day)
				var awake:bool=province.legends.ready[item.index]<=province.day and (Province.Lake.Legends.PLACES[item.index][3]!=Province.Cultivation.PERUN or Province.Lake.Legends.storm_in(province.day)==0)
				if awake:
					var rim:=PackedVector2Array()
					for j in 49:
						rim.append(screen(point)+Vector2.from_angle(j*TAU/48)*Vector2(2.65,0.92)*pixels)
					draw_polyline(rim,Color("f7ce69"),2.5,true)
				if shrines.size()>item.index:
					sprite(shrines[item.index],point+Vector2.DOWN*0.8,4.7,Color.WHITE if awake else Color("afa9ae"))
			"cave":
				sprite(Mountain.sprite(0),point+Vector2.DOWN*2,9,Color("aed8f5"))
			"mine":
				var tint := Color("d9e8ff") if province.ecology != null else Color("de9f69")
				var ready: bool = node.is_empty() or node.ready <= province.ecology.today
				MineArt.draw(self, screen(point), tint, ready, pixels)
			"ruin":
				if province.lake:
					sprite(Belo.building("gate"),point,5.5,Color.WHITE)
					continue
				sprite(temples[1],point,11,Color("94a6b0"))
				for side in [-1,1]:
					draw_line(screen(point+Vector2(5*side,3)),screen(point+Vector2(5*side,1)),Color("566677"),pixels*0.55)
			"spring":
				if province.sand!=null:
					for palm in 11:
						var foot:=screen(point+Vector2.from_angle(palm*TAU/11)*16)
						var crown:=foot+Vector2(0.35,-3)*pixels
						draw_line(foot,crown,Color("925832"),pixels*0.26,true)
						for leaf in 7:
							var tip:=Vector2.from_angle(leaf*TAU/7)*pixels*1.4
							draw_colored_polygon(PackedVector2Array([crown,crown+tip*0.5+tip.orthogonal()*0.22,crown+tip,crown+tip*0.5-tip.orthogonal()*0.22]),Color("47845a") if leaf%2 else Color("697f35"))
				for i in 7:
					var v := point + Vector2(cos(i*3.1)*i*0.5, sin(i*1.5)*2)
					draw_arc(screen(v),pixels*0.55,0,TAU,26,Color("cafffcb0"),2,true)
			"peak","glacier":
				for i in range(-4,5):
					var bottom := screen(point+Vector2(i*4,2+sin(i*2)))
					var top := bottom-Vector2(0,(6+cos(i*3)*2)*pixels)
					draw_colored_polygon(PackedVector2Array([bottom-Vector2(4,0)*pixels,top,bottom+Vector2(4,0)*pixels]),Color("647e97"))
					draw_colored_polygon(PackedVector2Array([bottom-Vector2(4,0)*pixels,top,top.lerp(bottom,0.65)]),Color("cce6ef"))
	for item in villages+camps:
		var at_site:=viewport.grow(18).has_point(item.point)
		if not at_site and not item.members.any(func(p):return p.has("journey") and viewport.grow(2).has_point(Province.Work.position(p,date))):continue
		if at_site:info=frontier_info(item)
		var camp: bool=item.has("phase")
		var tint:=Color("d89481") if camp else Color("deefd9")
		if at_site and not houses.is_empty():
			var buildings:int=(4 if item.fort else 1) if camp else (6 if item.city else item.level+1)
			for i in buildings:
				var house:=houses[i%houses.size()]
				if province.lake:
					house=Belo.building("kremlin" if not camp and item.city and i==0 else ["izba","dvor","sloboda"][i%3])
				sprite(house,item.point+Vector2((i%2)*8-4,(i/2)*8-5),6,tint)
		if at_site and not camp and item.master and not temples.is_empty():
			sprite(Belo.building("terem") if province.lake else temples[0],item.point+Vector2(-12,-4),8,Color("dbbef9"))
		if camp and item.phase!="camp":continue
		if not actors.is_empty():
			for i in item.members.size():
				var p: Dictionary=item.members[i]
				var pos: Vector2=item.point+Vector2.from_angle(2.4*i)*(3+i%5)+Vector2(sin(date*TAU+p.key),cos(date*TAU+p.key))
				var skin:int=i%2
				if not camp and p.key==item.lord:skin=3
				if not camp and (p.key==item.master or p.student):skin=4
				if p.has("journey"):pos=Province.Work.position(p,date)
				if not viewport.grow(2).has_point(pos):continue
				if p.origin==Province.Lake.ID:
					if not p.has("journey"):pos=Province.Lake.stroll(item.point,p.key,3+i%5,date)
					draw_native(-1-p.key,p.name,skin,pos,tint)
				else:
					var tex:=actors[skin%actors.size()]
					sprite(tex,pos,1.8*tex.get_width()/tex.get_height(),tint)
				if not with_hero and screen(pos).distance_to(get_local_mouse_position())<pixels:
					inspect="%s · область №%d · ступень %d"%[p.name,p.origin,p.rank]+Province.Work.description(p)
	for index in land.sites.size():
		var site: Dictionary = land.sites[index]
		if not viewport.grow(34).has_point(site.point):
			continue
		draw_site(site,index)
		info = "%s   ·   %s   ·   %d жителей" % [site.name,site.trade,province.accounts[index].living]
	for node in (province.ecology.nodes if province.ecology!=null else []):
		if viewport.grow(10).has_point(node.point) and province.ecology.has_beast(node):
			draw_beast(node)
	for p in province.people:
		if p.life.death_day>=0 or province.emigrants.has(p.id):
			continue
		var point := province.position(p,date)
		if not viewport.grow(2).has_point(point):
			continue
		var appearance := int(p.id)%2
		match p.role:
			"Стражник","Дозорный": appearance=2
			"Глава","Лорд","Старейшина": appearance=3
			"Ученик","Ученик Инь","Алхимик": appearance=4
			"Торговец","Поставщик": appearance=5
		if actors.size()>appearance:
			var native:bool=p.get("origin",land.ID)==Province.Lake.ID
			var shade := Color("bdd5ff") if land.sites[p.home].kind=="секта" else Color.WHITE
			if province.yin!=null and p.home==province.yin.site:
				shade=preload("res://yin_panel.gd").ROBE
				var vessel:Dictionary=province.yin.students.get(p.id,{}).get("puppet",{})
				if vessel.get("awake",false):preload("res://yin_panel.gd").puppet(self,screen(point),screen(point+Vector2(1.4,0)),pixels,vessel,date*30)
			if native:
				draw_native(p.id,p.name,appearance,point,shade)
			else:
				var texture := actors[appearance]
				sprite(texture,point,1.8*texture.get_width()/texture.get_height(),shade)
		if not with_hero and (screen(point)-Vector2(0,pixels*0.8)).distance_to(get_local_mouse_position()) < pixels:
			inspect = "%s   ·   %s   ·   %s" % [p.name,p.role,p.cultivation.title()]+Province.Work.description(p)
			if province.yin!=null and province.yin.students.has(p.id):
				var student=province.yin.students[p.id]
				inspect+=" · "+student.order.get("kind","медитация")
				if p.has("soul_uid"):inspect+=" · переселённая душа"
				elif province.yin.transfers.reserved(p.id):inspect+=" · назначен ритуал"
				if not student.puppet.is_empty():
					inspect+=" · Слуга %s · ур. %d · %s"%[student.puppet.body.name,student.puppet.level,province.yin.ThreadArt.WARN[student.puppet.danger]]
			if province.lake and province.legends.trips.has(p.id):
				var trip:Dictionary = province.legends.trips[p.id]
				inspect+=" · "+("Возвращается" if trip.visit<=province.day else "Ищет")+" · "+Province.Lake.Legends.PLACES[trip.site][0]
			if p.has("origin"): inspect+=" · из области № %d"%p.origin
	if province.yin!=null and not with_hero:
		var branch=province.yin
		var place:Vector2=branch.community.camp
		if branch.community.leader!="" and viewport.grow(6).has_point(place):
			draw_arc(screen(place),pixels*4,0,TAU,48,Color("ffde98"),2,true)
			info=branch.community.NAME+" · глава "+branch.freedom.lives[branch.community.leader].name
		var slot:=0
		for soul in branch.rogues:
			var foot:Vector2=soul.point
			if not viewport.grow(4).has_point(foot):continue
			if branch.community.members.has(soul.body.key) and foot.distance_to(place)<1:
				foot+=Vector2.from_angle(2.4*slot)*2.7
				slot+=1
			var human:bool=soul.get("human",false)
			if human and actors.size()>4:
				sprite(actors[4],foot,1.8*actors[4].get_width()/actors[4].get_height(),Color("d4f7ff"))
			else:
				preload("res://yin_panel.gd").puppet(self,screen(foot),screen(foot),pixels,soul,date*30)
			if (screen(foot)-Vector2(0,pixels*0.8)).distance_to(get_local_mouse_position())<pixels:
				inspect="%s · %s · ур. %d · %s"%[soul.body.name,"Человек" if human else "Вольная душа",soul.level,soul.intent]
	if province.lake and with_hero:
		lake_caption(conditions(),32,LIGHT)
		if not info.is_empty():
			lake_caption(info,61,LIGHT)
	else:
		label(Vector2(16,59),conditions(),LIGHT,16,true)
		if not info.is_empty():
			label(Vector2(16,82),info,LIGHT,16,true)
	if not inspect.is_empty():
		label(Vector2(16,size.y-20),inspect,LIGHT,17,true)

func conditions() -> String:
	if province.lake:
		var wait_days:=Province.Lake.Legends.storm_in(province.day)
		return "Белозерье · "+("гроза над капищами" if wait_days==0 else "гроза через %d дн."%wait_days)
	if province.sand!=null:
		return "Алые Пески · добыто руды %d · продано инструментов %d"%[province.sand.mined,province.sand.sold]
	var sky := province.ecology
	return "%s · %d °C" % [sky.FORECAST[sky.weather],sky.temperature]

func node_at(point: Vector2) -> Dictionary:
	for node in (province.ecology.nodes if province.ecology!=null else []):
		if node.point==point:
			return node
	return {}

func node_text(node: Dictionary) -> String:
	var system := province.ecology
	var text: String = system.RESOURCES[node.resource]
	if node.ready>system.today:
		text+=" · через %d дн."%(node.ready-system.today)
	if system.has_beast(node):
		text+=" · %s · %s"%[system.SPECIES[node.kind],Province.Cultivation.rank_title(node.rank)]
	return text

func draw_snow() -> void:
	var storm := province.ecology.weather
	if storm==0:
		return
	var t := fposmod(date,1.0)*600.0
	var wind := 28 if storm==1 else 170
	draw_rect(Rect2(Vector2.ZERO,size),Color("cbe8fa",0.065*storm))
	for i in (100 if storm==1 else 350):
		var depth := 0.6+(i%7)*0.14
		var speed := Vector2(wind+15*sin(i+t),48+12*storm)*depth
		var delta := Vector2(wind*t+15*sin(i+t),t*(48+12*storm))*depth
		var point := (Vector2(i*313,i*137)+delta).posmodv(size)
		draw_line(point,point+speed*0.026,Color("f6fbff",depth*0.58),1.2*depth,true)

func draw_beast(node: Dictionary) -> void:
	var t: float = fposmod(date,1.0)*600.0+node.rank
	var point: Vector2=node.point+Vector2(sin(t*0.55)*3.1,2+cos(t*0.55)*0.6)
	var direction := 1.0 if cos(t*0.55)>0 else -1.0
	var unit := pixels
	draw_set_transform(screen(point),0.0,Vector2(direction,1)*unit)
	var ice := Color("bdedff")
	var dark := Color("294c68")
	draw_circle(Vector2.ZERO,0.28,Color("25406150"))
	if node.kind in [1,2,3]:
		var species: String=["","wolf","fox","bear"][node.kind]
		var sheet: Array=fauna[species]
		if not sheet.is_empty():
			var span := 3.5 if node.kind==3 else 2.4
			draw_texture_rect(sheet[4+int(t*8)%4],Rect2(-0.5*span,-0.87*span,span,span),false,ice)
	elif node.kind==0:
		var body := Vector2(0,-0.22-0.18*absf(sin(t*4)))
		draw_circle(body,0.26,LIGHT)
		draw_circle(body+Vector2(0.23,-0.14),0.17,LIGHT)
		for s in [-1,1]:
			draw_line(body+Vector2(0.19,-0.24),body+Vector2(0.06+s*0.11,-0.61),LIGHT,0.09,true)
		draw_circle(body+Vector2(0.31,-0.17),0.035,dark)
		draw_circle(body-Vector2(0.25,0),0.105,LIGHT)
	elif node.kind==4:
		draw_arc(Vector2(-1,-0.4),0.5,PI,TAU,12,dark,0.1,true)
		for i in 4:
			var base := Vector2(0.56 if i<2 else -0.56,-0.56)
			draw_line(base,base+Vector2(sin(t*5+i*PI)*0.24,0.56),ice,0.2,true)
		draw_line(Vector2(-0.65,-0.75),Vector2(0.62,-0.75),ice,0.78,true)
		for i in 6:
			var x := i*0.23-0.67
			draw_line(Vector2(x,-1.1),Vector2(x+0.12,-0.75),dark,0.075,true)
		draw_circle(Vector2(0.85,-0.97),0.46,ice)
		for s in [-1,1]:
			draw_circle(Vector2(0.85+s*0.27,-1.32),0.1,dark)
			draw_circle(Vector2(0.92+s*0.17,-1.01),0.06,dark)
	else:
		var head := Vector2.ZERO
		for i in 46:
			var f := i/45.0
			head=Vector2(8*f-4,-1.75+sin(11*f-t*1.6)*0.9)
			draw_circle(head,0.13+0.45*f,dark)
			draw_circle(head+Vector2(0,-0.09),0.11+0.41*f,ice)
			if i%3==0:
				draw_line(head+Vector2(0,-0.3*f),head+Vector2(-0.28,-1.0)*f,Color("639ac3"),0.14,true)
		for i in [0,1]:
			draw_line(head,head+Vector2(-0.62+i*0.52,-1.2),Color("f4d893"),0.13,true)
		draw_line(head,head+Vector2(0.9,0.14),ice,0.63,true)
		draw_circle(head+Vector2(0.24,-0.13),0.115,dark)
		draw_circle(head+Vector2(0.26,-0.14),0.065,Color("ffc360"))
	draw_set_transform(Vector2.ZERO)

func draw_lake_wall(a:Vector2,b:Vector2,outward:Vector2) -> void:
	var direction:=a.direction_to(b)
	draw_line(a,b,Color("472b25"),pixels*1.1)
	draw_line(a,b,Color("903d2b"),pixels*0.94)
	draw_line(a-outward*pixels*0.32,b-outward*pixels*0.32,Color("d78756"),pixels*0.16)
	for i in 28:
		var at:=a.lerp(b,(i+0.5)/28.0)
		var offset:=direction*pixels*0.23
		draw_line(at-offset,at+offset,Color("5d3225"),pixels*0.9)
		draw_line(at-offset,at+offset,Color("be6542"),pixels*0.76)
		draw_line(at-offset-outward*pixels*0.32,at+offset-outward*pixels*0.32,Color("ebbf8c"),pixels*0.13)

func draw_lake_site(site: Dictionary, index: int) -> void:
	var at:Vector2=site.point
	var city:bool=site.kind=="город"
	var school:bool=site.kind=="секта"
	if city:
		for i in 4:
			var outward:=Vector2.RIGHT.rotated(i*PI*0.5)
			for side in [-1,1]:
				var tangent:Vector2=outward.orthogonal()*side
				var a:=screen(at+outward*22+tangent*3)
				var b:=screen(at+outward*22+tangent*22)
				draw_lake_wall(a,b,outward)
			sprite(Belo.building("watch"),at+(outward+outward.orthogonal())*22+Vector2.DOWN,3.2,Color.WHITE)
	if city or school:
		sprite(Belo.building("kremlin" if city else "terem"),at+Vector2(0,-4),15 if city else 10,Color.WHITE)
	for side in [-1,1]:
		for row in (3 if city else 2):
			var key:String=["izba","sloboda","dvor"][(index+row+side+3)%3]
			if city and row==0 and side==1:key="terem"
			var offset:=Vector2(side*(13 if city else 9),row*10-8 if city else row*12-4)
			sprite(Belo.building(key),at+offset,8 if city else 6,Color.WHITE)

func draw_site(site: Dictionary, index: int) -> void:
	if province.yin!=null and index==province.yin.site:
		preload("res://yin_panel.gd").hall(self,site.point)
		return
	if province.lake:
		draw_lake_site(site,index)
		return
	var at: Vector2 = site.point
	var city: bool = site.kind=="город"
	var school: bool = site.kind=="секта"
	if city:
		for i in 4:
			var outward := Vector2.RIGHT.rotated(i*PI*0.5)
			for side in [-1,1]:
				var tangent: Vector2 = outward.orthogonal()*side
				var a := screen(at+outward*24+tangent*3)
				var b := screen(at+outward*24+tangent*24)
				draw_line(a,b,INK,pixels*1.3)
				draw_line(a,b,Color("8497a7"),pixels)
				draw_line(a,b,LIGHT,pixels*0.45)
	if school:
		sprite(temples[index%2],at+Vector2(-9,-5),11,Color("bacfff"))
	if houses.is_empty():
		return
	for side in [-1,1]:
		for row in ([-1,0,1] if city else [-1,1]):
			if school and side==-1 and row==-1:
				continue
			var offset := Vector2(side*(14.0 if city else 9.0),row*(12 if city else 7))
			var tex := houses[(index+row+side+6)%houses.size()]
			sprite(tex,at+offset,8 if city else 6,Color("cedffd") if province.sand==null else Color("ffcb8c"))

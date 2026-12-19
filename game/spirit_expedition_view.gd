extends RefCounted

const Sprites = preload("res://wildlife_sprites.gd")
const Sense = preload("res://spirit_sense.gd")
const Bond = preload("res://spirit_companion.gd")
const Battles = preload("res://spirit_battles.gd")
const GOLD := Color("ffdb88")
const JADE := Color("89ffe2")
const INK := Color("172433")

static func paint(v) -> void:
	var sim = v.simulation
	var x = sim.society.expeditions
	var day := floori(sim.elapsed/sim.SECONDS_PER_DAY)
	var px:float = v.display_tile()
	var now:float = sim.elapsed
	var layer:Node2D = v.spirit_layer
	var offset:Vector2 = v.area.size*0.5
	if sim.current_cave() < 0:
		for ground in x.lives.ranges.grounds:
			if sim.hero_point.distance_squared_to(ground.point)>60.0*60.0:
				continue
			for position in ground.hares:
				if sim.hero_point.distance_squared_to(position)<900:
					hare(layer,offset+(position-v.center)*px,px,now+position.y)
		for a in x.lives.free.values():
			if sim.hero_point.distance_squared_to(a.point)>900:
				continue
			var uid:int = a.beast.uid
			var i:int = x.lives.ranges.nearest(a.point)
			var ruler:bool = i>=0 and x.lives.ranges.grounds[i].ruler==uid
			var lord:bool = ruler and x.lives.ranges.grounds[i].lord
			var fighting:bool = x.lives.ranges.busy(uid)
			var member:bool = i>=0 and uid in x.lives.ranges.grounds[i].pack
			var t:=clampf((now-a.get("moved",-INF))/(0.28 if fighting else 1.2),0.0,1.0)
			var visual:Vector2 = a.point if t>=1 else a.previous.lerp(a.point,t)
			var foot:Vector2=offset+(visual-v.center)*px
			var tint:=Color("d9b7ff") if a.guard else (GOLD if ruler else Color("8ed1e8"))
			if fighting:
				tint=Color("ff907c")
			elif member:
				tint=Color("f7bb85")
			if a.guard:
				layer.draw_rect(Rect2(foot+Vector2(-0.31,-1.05)*px,Vector2(0.62,1.05)*px),INK)
				layer.draw_line(foot-Vector2(0,0.82*px),foot-Vector2(0,0.18*px),tint,2)
				foot.x+=px*0.68
			animal(v,foot,a.beast.species,a.beast.stage(),now,t<1,now-a.get("strike",-INF),a.get("facing",Vector2.DOWN),tint)
			var role := "Страж могилы" if a.guard else "На воле"
			if ruler:
				role = "Повелитель зверей" if lord else "Вожак"
				if lord:
					role+=" · стая %d"%(1+x.lives.ranges.grounds[i].pack.size())
			elif member:
				role="В стае"
			if fighting and i>=0 and x.lives.ranges.grounds[i].fight.get("rival")==uid:
				role="Претендент"
			technique(layer,foot,a,offset,v.center,px,now)
			identity(layer,foot,a,px,now,lord,fighting,role,tint)
		var den=x.local_spirits(sim)
		if den!=null:
			for uid in den.free:
				var a:Dictionary=den.free[uid]
				if sim.hero_point.distance_squared_to(a.point)>900:continue
				var g:Dictionary=den.grounds[a.site]
				var leader:bool=g.ruler==uid
				var color:=GOLD if leader else (Color("f7bb85") if uid in g.pack else Color("8ed1e8"))
				var visual:Vector2=a.point
				var age:float=now-a.get("moved",-INF)
				if age<0.7:visual=a.previous.lerp(a.point,clampf(age/0.7,0,1))
				var foot:Vector2=offset+(visual-v.center)*px
				animal(v,foot,a.beast.species,a.beast.stage(),now,age<0.7,now-a.get("strike",-INF),a.get("facing",Vector2.DOWN),color)
				technique(layer,foot,a,offset,v.center,px,now)
				var role:="В стае" if uid in g.pack else "На воле"
				if leader:role="Повелитель зверей · стая %d"%(1+g.pack.size()) if g.lord else "Вожак"
				identity(layer,foot,a,px,now,leader and g.lord,now-a.get("strike",-INF)<3.0,role,color)
			for k in den.vaults.size():
				var door:Vector2=den.vaults[k].point
				if not den.opened(k) or (sim.hero_point.distance_squared_to(door)>16 and not Sense.detects(sim.hero,sim.hero_point,door)):continue
				var at:Vector2=offset+(door-v.center)*px
				layer.draw_circle(at,px*1.4,Color("152f3dc9"))
				layer.draw_arc(at,px*1.4,0,TAU,48,JADE,2,true)
				for j in 6:
					layer.draw_circle(at+Vector2.from_angle(j*TAU/6+now*0.32)*px*1.4,3.0,GOLD)
				label(layer,at-Vector2(0,px*1.4+10),x.TITLES[k],JADE)
			for i in den.nursery:
				var point:Vector2=den.sites[i].point
				if sim.hero_point.distance_squared_to(point)<=900:
					var pos:Vector2=offset+(point-v.center)*px
					var kind:int=den.species(i)
					animal(v,pos,kind,0,now,false,INF,Vector2.DOWN,GOLD)
					label(layer,pos-Vector2(0,px*1.1),Bond.NAMES[kind][0],GOLD)
		for i in x.sites.size():
			var cub:Vector2 = x.cub(i)
			if x.nursery.has(i) and sim.hero_point.distance_squared_to(cub) <= 900:
				var pos:Vector2 = offset+(cub-v.center)*px
				var kind:int = x.species(i)
				animal(v,pos,kind,0,now,false,INF,Vector2.DOWN,GOLD)
				label(layer,pos-Vector2(0,px*1.1),Bond.NAMES[kind][0],GOLD)
			var door:Vector2 = x.door(i)
			if not x.open(i,day) or (sim.hero_point.distance_squared_to(door)>16 and not Sense.detects(sim.hero,sim.hero_point,door)):
				continue
			var at:Vector2 = offset+(door-v.center)*px
			if x.trials.has(x.HERO) and x.trials[x.HERO].site == i:
				chamber(v,x,i,x.trials[x.HERO],at,px,now)
				continue
			var r := px*1.45
			var ink := GOLD if x.trials.has(x.HERO) else JADE
			layer.draw_circle(at,r,Color("152f3dc9"))
			layer.draw_arc(at,r,0,TAU,48,ink,2,true)
			for k in 6:
				var u := Vector2.from_angle(k*TAU/6+now*0.32)*r
				layer.draw_line(at+u,at+u.rotated(TAU/3),ink,1.3,true)
				layer.draw_circle(at+u,3.0,GOLD)
			label(layer,at-Vector2(0,r+10),x.TITLES[i%3],ink)
	follower(v,sim.hero,sim.hero_point,v.walking,now,JADE)
	for p in v.visible_residents:
		if p.cultivation != null and v.resident_sprites[p].visible:
			follower(v,p.cultivation,p.point,p.moving,now,GOLD)

static func technique(layer:Node2D,foot:Vector2,a:Dictionary,offset:Vector2,center:Vector2,px:float,now:float) -> void:
	var age:float=now-a.get("skill_at",-INF)
	var origin:=foot-Vector2(0,px*0.68)
	if now<a.get("ward_until",0.0) and a.get("ward",0.0)>0:
		var radius:=px*(1.12+0.035*sin(5.0*now))
		layer.draw_circle(origin,radius,Color("d9a04e27"))
		for k in 6:
			var theta:=TAU*k/6+now*0.42
			layer.draw_arc(origin,radius,theta,theta+0.92,10,GOLD,2.4,true)
			layer.draw_circle(origin+Vector2.from_angle(theta)*radius,2.5,Color("fff0bc"))
	if age<0 or age>=0.8 or not a.has("aim"):
		return
	var end:Vector2=offset+(a.aim-center)*px-Vector2(0,px*0.5)
	var progress:=age/0.8
	var fade:=1.0-progress
	match a.beast.species:
		0:
			var angle:=origin.angle_to(end)
			for k in 3:
				var at:=end+Vector2.from_angle(angle+PI/2)*(k-1)*px*0.26
				layer.draw_arc(at,px*(0.5+progress),angle-1.0,angle+0.55,20,Color(Color("96e4ff"),fade),4.0*fade+1,true)
		2:
			for k in 3:
				var t:=clampf(progress*1.6-k*0.1,0.0,1.0)
				var at:=origin.lerp(end,t)+Vector2.UP*sin(PI*t)*(k+1)*px*0.58
				layer.draw_circle(at,px*0.4,Color(Color("ff4a49"),0.35*fade))
				layer.draw_circle(at,px*0.21,Color(Color("ff9f4e"),fade))
				layer.draw_circle(at,px*0.11,Color(Color("fff3be"),fade))
	label(layer,origin-Vector2(0,px*(2.5+progress)),Battles.SKILLS[a.beast.species],Color(GOLD,fade))

static func crown(layer:Node2D,at:Vector2,px:float,now:float) -> void:
	var r := clampf(px*0.36,9,24)
	at.y += 1.5*sin(now*2)
	layer.draw_set_transform(at,0,Vector2.ONE*r)
	var path:=PackedVector2Array([Vector2(-1,-0.65),Vector2(-0.4,-0.17),Vector2(0,-1),Vector2(0.4,-0.17),Vector2(1,-0.65),Vector2(0.72,0.22),Vector2(-0.72,0.22)])
	layer.draw_colored_polygon(path,GOLD)
	path.append(path[0])
	layer.draw_polyline(path,INK,2.0/r,true)
	layer.draw_circle(Vector2(0,-0.2),0.17,Color("be482c"))
	layer.draw_set_transform(Vector2.ZERO)

static func hare(layer:Node2D,at:Vector2,px:float,now:float) -> void:
	var fur:=Color("d5bd98")
	var pale:=Color("fff0d6")
	var tilt:=0.12*sin(now*3.1)
	layer.draw_set_transform(at,0,Vector2(-1 if sin(now*0.41)<0 else 1,1)*px)
	layer.draw_circle(Vector2(0,-0.02),0.16,Color("14222762"))
	layer.draw_circle(Vector2(-0.2,-0.12),0.058,pale)
	layer.draw_circle(Vector2(-0.05,-0.135),0.155,INK)
	layer.draw_circle(Vector2(-0.05,-0.135),0.133,fur)
	for direction in [-1,1]:
		var root:=Vector2(0.07,-0.25)
		var tip:=root+Vector2.UP.rotated(-0.25+tilt+0.25*direction)*0.22
		layer.draw_line(root,tip,INK,0.075,true)
		layer.draw_line(root,tip,pale,0.044,true)
	layer.draw_circle(Vector2(0.1,-0.225),0.118,INK)
	layer.draw_circle(Vector2(0.1,-0.225),0.1,pale)
	layer.draw_circle(Vector2(0.143,-0.235),0.027,INK)
	layer.draw_set_transform(Vector2.ZERO)

static func follower(v,c,point:Vector2,moving:bool,now:float,ink:Color) -> void:
	draw_follower(v,c,c.companion,point,moving,now,ink,-1)
	if c.second_companion.species >= 0:
		draw_follower(v,c,c.second_companion,point,moving,now,ink,1)

static func draw_follower(v,c,b:Bond,point:Vector2,moving:bool,now:float,ink:Color,side:int) -> void:
	if b.species < 0:
		return
	var age := now - b.ready + Bond.COOLDOWN
	var shift := Vector2(side*1.05,0.44)
	if age < Sprites.ATTACK_DURATION:
		shift = shift.lerp(b.direction*1.6,sin(clampf(age/Sprites.ATTACK_DURATION,0,1)*PI))
	var at:Vector2 = v.area.size*0.5+(point-v.center+shift)*v.display_tile()
	animal(v,at,b.species,b.stage(c.rank),now,moving,age,b.direction if age < Sprites.ATTACK_DURATION else Vector2.RIGHT,ink)

static func animal(v,at:Vector2,kind:int,stage:int,now:float,moving:bool,age:float,facing:Vector2,ink:Color) -> void:
	var layer:Node2D = v.spirit_layer
	var key:String = Bond.KINDS[kind]
	var px:float = v.display_tile()
	var size:float = 0.60+0.20*stage
	var color := ink.lerp(Color("dbb0ff"),stage*0.36)
	layer.draw_circle(at,0.57*px*size,Color(color,0.22))
	layer.draw_arc(at,0.57*px*size,0,TAU,32,color,1.4,true)
	if not v.wildlife_sprites.frames.has(key):
		return
	var dir := 1 if absf(facing.x)>absf(facing.y) else (2 if facing.y < 0 else 0)
	var frame := Sprites.frame_index(now,kind,key,moving,age)
	var sheet:Array = v.wildlife_sprites.frames[key]
	var ppm:float = Sprites.PIXELS_PER_METER[key]
	var feet := Sprites.FEET_Y
	if stage>0:
		var form:String = Sprites.FORMS[key][stage-1]
		if v.wildlife_sprites.forms.has(form):
			sheet = v.wildlife_sprites.forms[form]
			ppm = Sprites.FORM_SCALE[key]
			feet = Sprites.FORM_FEET
	var art:Texture2D = sheet[dir][frame]
	var scale:float = px*size/ppm
	layer.draw_set_transform(at,0,Vector2(-1 if facing.x < 0 else 1,1)*scale)
	layer.draw_texture(art,Vector2(-art.get_width()*0.5,-feet),Color.WHITE.lerp(color,0.16))
	layer.draw_set_transform(Vector2.ZERO)

static func label(layer:Node2D,at:Vector2,title:String,ink:Color) -> void:
	var start := at-Vector2(165,0)
	layer.draw_string_outline(ThemeDB.fallback_font,start,title,HORIZONTAL_ALIGNMENT_CENTER,330,17,5,INK)
	layer.draw_string(ThemeDB.fallback_font,start,title,HORIZONTAL_ALIGNMENT_CENTER,330,17,ink)

# The halls are projected onto the slope. Everyone walks on the same terrain
# and can see competitors and incoming threats throughout the trial.
static func chamber(v,x,i:int,t:Dictionary,gate:Vector2,px:float,now:float) -> void:
	var layer:Node2D = v.spirit_layer
	var center := gate + Vector2(0,5)*px
	var r := 9.0*px
	var ink:Color = [JADE,Color("d4aeff"),Color("88cdff")][i%3]
	layer.draw_circle(center,r,Color("11163255"))
	for radius in [r,r-5]:
		layer.draw_arc(center,radius,0,TAU,96,ink,1.4,true)
	for k in 36:
		var ray := Vector2.from_angle(k*TAU/36+now*0.06)
		layer.draw_line(center+ray*(r-5),center+ray*(r-(16 if k%3==0 else 9)),ink,2,true)
	label(layer,gate-Vector2(0,px*0.8),x.TITLES[i%3],ink)
	if t.room == 1:
		var kind:int=x.challenge(i)
		if kind==2:
			var width:=3.6*px
			layer.draw_circle(center,px*1.6,Color("221c25aa"))
			animal(v,center+Vector2.DOWN*px*0.55,1,1,now,false,INF,Vector2.DOWN,Color("bbbdc4"))
			var bar:=Rect2(center+Vector2(-width/2,-1.7*px),Vector2(width,8))
			layer.draw_rect(bar.grow(2),INK)
			bar.size.x*=clampf(t.guard/(600.0+120*i),0,1)
			layer.draw_rect(bar,Color("fcab76"))
			label(layer,bar.position+Vector2(width/2,-8),"Каменный страж · %d"%t.guard,GOLD)
			return
		for n in 3:
			var mark:Vector2 = gate + (x.seal(i,n)-x.door(i))*px
			var selected:bool = x.standing_on(i,v.hero_position)==n
			var tint := GOLD if selected else ink
			if kind==1:
				layer.draw_rect(Rect2(mark-Vector2.ONE*1.25*px,Vector2.ONE*2.5*px),Color("62221e99"))
				for k in 8:
					var v0:=Vector2.from_angle(k*TAU/8)
					var tip:=mark+v0*1.42*px
					var span:=v0.orthogonal()*0.13*px
					layer.draw_colored_polygon(PackedVector2Array([tip-span,tip+span,tip-v0*(0.32+0.12*sin(now*5))*px]),Color("ef8c63"))
			if kind==3:
				var pos:=mark-Vector2.DOWN*0.4*px
				layer.draw_arc(pos,1.44*px,0,TAU,48,Color("c69cff"),2,true)
				layer.draw_circle(pos,1.44*px,Color("45268d88"))
				if n==x.rune(i) and Sense.power(v.simulation.hero)>=8:
					layer.draw_arc(pos,1.65*px,0,TAU,48,GOLD,3,true)
			layer.draw_line(gate,mark,Color(tint,0.65),1.6,true)
			layer.draw_circle(mark,px*1.2,Color("152033bc"))
			layer.draw_arc(mark,px*1.20,0,TAU,48,tint,2,true)
			for k in 4:
				layer.draw_circle(mark+Vector2.from_angle(k*PI/2+now*0.42)*px*1.2,3,tint)
			animal(v,mark+Vector2(0,px*0.42),n,0,now,false,INF,Vector2.DOWN,tint)
			label(layer,mark+Vector2(0,px*1.2+20),x.RUNES[n],tint)
	else:
		var sarcophagus:Vector2 = gate+(x.tomb(i)-x.door(i))*px
		var stone := Rect2(sarcophagus-Vector2(1.65,0.82)*px,Vector2(3.3,1.64)*px)
		layer.draw_line(gate,sarcophagus,ink,2,true)
		layer.draw_rect(stone.grow(4),INK)
		layer.draw_rect(stone,Color("644634"))
		var lid := stone
		if t.ready <= now:
			lid.position.y -= px*0.5
			layer.draw_rect(stone,GOLD)
		layer.draw_rect(lid,Color("3d4d52"))
		layer.draw_rect(lid,GOLD,false,2,true)
		layer.draw_rect(lid.grow(-5),ink,false,1,true)
		var jewel := lid.get_center()
		layer.draw_colored_polygon(PackedVector2Array([jewel+Vector2.UP*9,jewel+Vector2.RIGHT*16,jewel+Vector2.DOWN*9,jewel+Vector2.LEFT*16]),GOLD)
		label(layer,sarcophagus+Vector2(0,px+23),"Саркофаг",GOLD)

static func identity(layer:Node2D,foot:Vector2,a:Dictionary,px:float,now:float,lord:bool,fighting:bool,role:String,tint:Color) -> void:
	var above := foot - Vector2(0,(1.5+0.46*a.beast.stage())*px)
	if lord:
		crown(layer,above,px,now)
		above.y-=maxf(17,0.5*px)
	if fighting or a.get("wounds",0.0)>0:
		var w:=clampf(px*2.0,64,104)
		var start:=above-Vector2(w*0.5,5)
		layer.draw_rect(Rect2(start-Vector2.ONE*2,Vector2(w+4,10)),INK)
		layer.draw_rect(Rect2(start,Vector2(w*Battles.health(a)/Battles.maximum(a.beast),6)),Color("ff8970"))
		above.y-=12
	label(layer,above,a.beast.title(0)+" · "+role,tint)

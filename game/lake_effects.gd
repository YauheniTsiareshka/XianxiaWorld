extends RefCounted

# Draw in metres so the hero and NPCs share silhouettes at every zoom.
const C=preload("res://cultivation_state.gd")
const GOLD=Color("ffe5a0")
const ICE=Color("efffff")
const SHADE=Color("142b38")

static func lightning(v,a:Vector2,b:Vector2,hue:Color,t:float) -> void:
	var points:=PackedVector2Array([a])
	var axis:=a.direction_to(b).orthogonal()
	var width:=minf(0.52,a.distance_to(b)*0.115)
	for i in range(1,10):
		var p:=a.lerp(b,i*0.1)+axis*width*sin(i*8.6+floorf(t*17)*3.1)
		points.append(p)
		if i%4==0:
			v.draw_line(p,p+axis*width*2+(b-a)*0.13,hue,0.045,true)
	points.append(b)
	v.draw_polyline(points,Color(hue,hue.a*0.4),0.34,true)
	v.draw_polyline(points,hue,0.15,true)
	v.draw_polyline(points,Color(ICE,hue.a),0.061,true)

static func leaf(v,p:Vector2,dir:Vector2,size:float,hue:Color) -> void:
	var tip:=dir*size
	var blade:=tip.orthogonal()*0.22
	v.draw_colored_polygon(PackedVector2Array([p-tip*0.5,p+blade,p+tip,p-blade]),hue)
	v.draw_line(p-tip*0.7,p+tip*0.72,Color(ICE,hue.a),0.035,true)

static func wings(v,p:Vector2,t:float,size:float,hue:Color) -> void:
	for side in [-1,1]:
		for i in 7:
			var dir:=Vector2(side,-0.75+i*0.205+sin(t*6)*0.35).normalized()
			var wing:=p+Vector2(side*0.48,-0.25)*size
			v.draw_line(p,wing,Color(ICE,hue.a),size*0.12,true)
			leaf(v,wing+dir*size*0.35,dir,(1.02-i*0.062)*size,hue)

static func shield(v,p:Vector2,s:float,hue:Color) -> void:
	var rim:=PackedVector2Array()
	for q:Vector2 in [Vector2(0,-0.65),Vector2(0.5,-0.42),Vector2(0.39,0.24),Vector2(0,0.73),Vector2(-0.39,0.24),Vector2(-0.5,-0.42),Vector2(0,-0.65)]:
		rim.append(p+q*s)
	v.draw_colored_polygon(rim,Color(SHADE,hue.a*0.78))
	v.draw_polyline(rim,hue,0.072*s,true)
	v.draw_line(p+Vector2.UP*s*0.48,p+Vector2.DOWN*s*0.48,hue,0.065*s,true)
	v.draw_circle(p,0.14*s,Color(GOLD,hue.a))

static func warrior(v,p:Vector2,s:float,hue:Color,side:int) -> void:
	var up:=Vector2.UP*s
	var right:=Vector2.RIGHT*side*s
	v.draw_colored_polygon(PackedVector2Array([p-right*0.44,p+up*1.6,p+right*0.43]),Color(hue,0.52*hue.a))
	v.draw_circle(p+up*1.64,s*0.26,Color(SHADE,hue.a))
	v.draw_arc(p+up*1.64,s*0.26,PI,TAU,14,hue,s*0.11,true)
	v.draw_line(p+up*1.6,p+up*2.08,hue,s*0.07,true)
	shield(v,p+up*0.91-right*0.26,0.75*s,hue)
	var hand:=p+right*0.45+up
	leaf(v,hand+up*0.52,Vector2.UP,0.71*s,hue)
	v.draw_line(hand-right*0.26,hand+right*0.26,Color(GOLD,hue.a),s*0.09,true)

static func smoke(v,p:Vector2,t:float,hue:Color) -> void:
	for i in 14:
		var life:=fposmod(i*0.347+t*0.56,1)
		var at:=p+Vector2(sin(i*2.4+t*3)*(1.08-life*0.32),-life*2.4)
		v.draw_circle(at,0.15+life*0.41,Color(hue,hue.a*(1-life)*0.44))
		v.draw_arc(at,0.13+life*0.35,t+i,t+i+PI,12,Color(hue,hue.a*(1-life)*0.8),0.044,true)

static func antlers(v,p:Vector2,s:float,hue:Color) -> void:
	for side in [-1,1]:
		var stem:=Vector2(side,-0.84)*s
		v.draw_polyline(PackedVector2Array([p,p+stem*0.48,p+stem*Vector2(0.85,0.6),p+stem]),hue,0.10*s,true)
		v.draw_line(p+stem*0.48,p+stem*Vector2(0.43,0.93),hue,s*0.085,true)
		v.draw_line(p+stem*0.18,p+stem*Vector2(0.13,0.83),hue,s*0.07,true)

static func cast(v,feet:Vector2,target:Vector2,id:int,t:float) -> void:
	var school:=C.ability_manual(id)
	var kind:=C.ability_kind(id)
	var hue:Color=v.TINTS[school]
	var start:=feet+Vector2.UP
	var tip:=start
	if kind==C.AbilityType.ATTACK:
		tip=start.lerp(target,smoothstep(0.15,1,t))
		var dir:=start.direction_to(tip)
		match school:
			C.BOGATYR:
				warrior(v,feet-dir*0.62,1.52,Color(hue,t),1 if dir.x>=0 else -1)
				v.draw_arc(tip,0.74,dir.angle()-1.6,dir.angle()+1.6,24,GOLD,0.13,true)
			C.FALCON:
				wings(v,tip,t,0.83,hue)
				leaf(v,tip,dir,0.96,ICE)
			C.OAK:
				var handle:=start+Vector2(0,-1).rotated(t*dir.x*2)
				v.draw_line(handle,tip,GOLD,0.14,true)
				v.draw_circle(tip,0.44,hue)
				for i in 6:
					leaf(v,tip,Vector2.from_angle(i*TAU/6+t*3),0.64,GOLD)
			C.LESHY:
				for i in 9:
					var root:=start.lerp(tip,i/8.0)
					var thorn:=Vector2.from_angle(-PI*0.5+sin(i*3.6)*0.72)
					v.draw_line(root+Vector2.DOWN,root,hue,0.09,true)
					leaf(v,root,thorn,0.55,hue)
			C.PERUN: lightning(v,start,tip,hue,t)
			C.VELES:
				antlers(v,tip,0.78,hue)
				smoke(v,tip,t,hue)
	elif kind in [C.AbilityType.AREA,C.AbilityType.RITUAL]:
		var r:float=C.ability_definition(id).range
		v.draw_circle(feet,r,Color(hue,0.08*t))
		v.draw_arc(feet,r,-PI/2,-PI/2+TAU*t,88,Color(hue,0.94),0.15,true)
		if school==C.PERUN and kind==C.AbilityType.RITUAL:
			for i in 13:
				var cloud:=feet+Vector2((i-6)*1.48,-6+sin(i*3.45+t*6))
				v.draw_circle(cloud,2.1,Color("263458",0.58*t))
				if i%4==0:
					lightning(v,cloud,cloud+Vector2(1,3)*t,hue,t)
	for i in 6:
		var axis:=Vector2.from_angle(t*4.5+TAU*i/6.0)
		leaf(v,tip+axis*(0.94-t*0.6),axis.orthogonal(),0.34,Color(hue,0.86))

static func impact(v,p:Vector2,id:int,fade:float) -> void:
	var school:=C.ability_manual(id)
	var kind:=C.ability_kind(id)
	var hue:=Color(v.TINTS[school],fade)
	var t:=1-fade
	var wide:=kind in [C.AbilityType.AREA,C.AbilityType.RITUAL]
	var radius:float=C.ability_definition(id).range if wide else 1.3
	v.draw_circle(p,radius,Color(hue,fade*0.17))
	v.draw_arc(p,radius*(0.25+0.75*t),0,TAU,48,hue,0.12,true)
	match school:
		C.PERUN:
			var count:=12 if kind==C.AbilityType.RITUAL else 5 if wide else 1
			var prev:=p
			for i in count:
				var at:=p+Vector2.from_angle(i*2.4)*radius*sqrt((i+0.35)/count)*0.94
				lightning(v,prev if count==5 else at+Vector2(0.65,-7),at,hue,t)
				prev=at
		C.VELES:
			antlers(v,p,2.8 if wide else 1.0,hue)
			smoke(v,p,t,hue)
		C.OAK:
			for i in (12 if wide else 4):
				shield(v,p+Vector2.from_angle(TAU*i/(12 if wide else 4))*radius*(0.5+0.5*t),1.6 if wide else 0.6,hue)
		_:
			for i in (64 if wide else 10):
				var dir:=Vector2.from_angle(i*2.4+t*0.65)
				var at:=p+dir*radius*sqrt((i+1.0)/(64 if wide else 10))*(0.54+0.46*t)
				leaf(v,at,dir.rotated(t*1.5),0.85 if wide else 0.48,hue)

static func guard(v,p:Vector2,id:int,t:float) -> void:
	var school:=C.ability_manual(id)
	var hue:Color=v.TINTS[school]
	v.draw_circle(p,1.12,Color(hue,0.12))
	match school:
		C.FALCON: wings(v,p,t*0.5,1.12,hue)
		C.VELES:
			antlers(v,p+Vector2.UP*0.56,0.74,hue)
			smoke(v,p+Vector2.DOWN,t,hue)
		C.OAK:
			for i in 4:
				shield(v,p+Vector2.from_angle(t*1.9+i*PI/2)*Vector2(1,0.68),0.77,hue)
		_:
			for i in 14:
				var dir:=Vector2.from_angle(i*TAU/14+t*1.7)
				var at:=p+dir
				if school==C.PERUN:
					lightning(v,at,p+dir.rotated(TAU/14),hue,t)
				elif school==C.LESHY:
					leaf(v,at,dir.orthogonal(),0.53,hue)
				else:
					v.draw_arc(at,0.28,0,TAU,16,hue,0.065,true)

static func travel(v,a:Vector2,b:Vector2,id:int,fade:float) -> void:
	var school:=C.ability_manual(id)
	var hue:=Color(v.TINTS[school],fade)
	var t:=1-fade
	var dir:=a.direction_to(b)
	if school==C.PERUN:
		lightning(v,a,b,hue,t)
	elif school==C.FALCON:
		wings(v,a.lerp(b,t)+Vector2.UP*sin(t*PI)*2,t,1.75,hue)
	elif school==C.OAK:
		shield(v,a.lerp(b,t),1.9,hue)
	elif school==C.VELES:
		smoke(v,a,t,hue)
		smoke(v,b,t,hue)
	for i in 24:
		var at:=a.lerp(b,i/24.0)+dir.orthogonal()*sin(i*2.6+t*6)*0.6
		leaf(v,at,dir,0.6,hue)
	v.draw_arc(b,0.5+t*1.9,0,TAU,30,hue,0.096,true)
	if C.ability_kind(id)==C.AbilityType.ESCAPE:
		v.draw_arc(a,0.5+t*4,0,TAU,30,hue,0.12,true)

static func fields(v,feet:Vector2,effect) -> void:
	if effect.bastion_time>0 and effect.bastion>0:
		shield(v,feet+Vector2.UP,1.85,Color(GOLD,0.72+0.2*sin(effect.bastion_time*6)))
	if effect.wall>0:
		var center:Vector2=effect.wall_point-v.origin
		v.draw_arc(center,10,0,TAU,80,GOLD,0.105,true)
		for i in 12:
			shield(v,center+Vector2.from_angle(i*TAU/12)*10,1.24+0.08*sin(effect.wall*5),GOLD)
	if effect.decoy>0:
		var at:Vector2=effect.decoy_point-v.origin
		v.draw_line(at,at+Vector2.UP*1.59,Color("834526"),0.4)
		for i in 9:
			leaf(v,at+Vector2.UP*1.3,Vector2.from_angle(i*TAU/9+effect.decoy*0.4),0.8,Color("94e351"))
	if effect.smoke>0:
		smoke(v,feet,effect.smoke,Color("9ff9dd"))
	if effect.ancestors>0:
		for side in [-1,1]:
			warrior(v,feet+Vector2(side*(1.38+0.28*sin(effect.ancestors*TAU)),0.13),1.23,Color("77ffd2"),side)
	if effect.gate>0:
		var gate:Vector2=effect.gate_point-v.origin
		var hue:=Color("52ffc5")
		v.draw_circle(gate,11,Color(hue,0.12))
		v.draw_arc(gate,11,0,TAU,80,hue,0.105,true)
		for i in 20:
			var dir:=Vector2.from_angle(i*2.4+effect.gate)
			leaf(v,gate+dir*(1.6+9.4*fposmod(effect.gate+i*0.387,1)),-dir,0.76,hue)
		v.draw_arc(gate,2.6,PI,TAU,40,hue,0.25,true)
		antlers(v,gate+Vector2.UP*2.4,2.0,hue)
	if effect.stun>0:
		for i in 3:
			var axis:=Vector2.from_angle(i*TAU/3+effect.stun*5)
			leaf(v,feet+Vector2.UP*2+axis*Vector2(0.56,0.18),axis,0.23,GOLD)

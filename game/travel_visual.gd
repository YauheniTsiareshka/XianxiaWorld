extends Node2D

const T = preload("res://road_transport.gd")
const INK := Color("392923")
const GOLD := Color("e8bb67")
const SORREL := Color("a96139")
const TEAL := Color("287778")
var carts := 0
var mode := T.Mode.FOOT
var crane := false
var mirror := false
var phase := 0.0
var moving := false

# Sprite origins are at the feet. Draw in world metres, independent of atlas scale.
func pose(sprite: Sprite2D, ride: int, elapsed: float, walking: bool, west: bool, bird: bool, count := 0) -> void:
	carts = count if ride == T.Mode.FREIGHT else 0
	mode = ride
	crane = bird
	moving = walking
	phase = elapsed * (10.0 if moving else 2.0)
	var lift := 0.49 + sin(phase) * 0.025
	if mode == T.Mode.FLIGHT:
		lift = 0.65 + sin(elapsed*3.0)*0.07
	sprite.position.y -= lift
	position = Vector2(0,lift) / sprite.scale
	scale = Vector2(-1 if west else 1,1) / sprite.scale
	show_behind_parent = true
	queue_redraw()

func shape(points: PackedVector2Array, fill: Color, outline := INK) -> void:
	draw_colored_polygon(points,fill)
	points.append(points[0])
	draw_polyline(points,outline,0.038,true)

func stroke(a: Vector2, b: Vector2, color: Color, width: float) -> void:
	draw_line(a,b,INK,width+0.055,true)
	draw_line(a,b,color,width,true)

func _draw() -> void:
	var wagon := mode in [T.Mode.WAGON,T.Mode.FREIGHT]
	draw_set_transform(Vector2(0.5 if wagon else 0.0,0),0,Vector2(2.0 if wagon else 1.0,0.21))
	draw_circle(Vector2.ZERO,1.05,Color("28241e50"))
	draw_set_transform(Vector2.ZERO)
	if mode == T.Mode.FLIGHT:
		draw_flight()
		return
	if wagon:
		for i in range(carts-1,0,-1):
			var offset := Vector2(-4.05*i,-0.18*i)
			draw_set_transform(offset)
			draw_wagon()
			draw_set_transform(offset+Vector2(1.67,0.0),0,Vector2.ONE*0.88)
			draw_horse()
		draw_set_transform(Vector2.ZERO)
		draw_wagon()
		draw_set_transform(Vector2(1.67,0.0),0,Vector2.ONE*0.88)
	draw_horse()

func draw_horse() -> void:
	var trot := sin(phase) * 0.22 if moving else 0.0
	for i in 4:
		var hip := Vector2([-0.57,0.35,-0.43,0.51][i],-0.8)
		var step := trot if i in [0,3] else -trot
		var knee := hip + Vector2(step*0.55 + (0.09 if i%2 else -0.07),0.38)
		var foot := Vector2(hip.x+step,-0.05-absf(step)*0.3)
		var tint := SORREL if i >= 2 else Color("75402f")
		stroke(hip,knee,tint,0.14)
		stroke(knee,foot,tint,0.09)
		draw_circle(foot,0.083,INK)
	shape([Vector2(-0.57,-1.06),Vector2(-0.98,-0.98),Vector2(-1.22,-0.35+trot),Vector2(-0.88,-0.54),Vector2(-0.66,-0.89)],INK)
	shape([Vector2(-0.78,-0.91),Vector2(-0.62,-1.18),Vector2(0.34,-1.19),Vector2(0.61,-1.66),Vector2(0.97,-1.65),Vector2(1.27,-1.21),Vector2(1.13,-1.07),Vector2(0.84,-1.2),Vector2(0.64,-0.74),Vector2(0.35,-0.61),Vector2(-0.55,-0.66)],SORREL)
	shape([Vector2(0.25,-1.14),Vector2(0.6,-1.72),Vector2(0.79,-1.64),Vector2(0.53,-1.21)],INK)
	shape([Vector2(0.73,-1.61),Vector2(0.77,-1.91),Vector2(0.94,-1.63)],SORREL)
	draw_circle(Vector2(0.95,-1.49),0.05,INK)
	draw_polyline([Vector2(1.0,-1.13),Vector2(0.69,-1.02),Vector2(0.31,-1.21)],GOLD,0.04,true)
	shape([Vector2(-0.46,-1.19),Vector2(0.26,-1.19),Vector2(0.23,-0.79),Vector2(-0.32,-0.79)],TEAL,GOLD)

func draw_wagon() -> void:
	stroke(Vector2(-1.06,-0.68),Vector2(1.84,-0.68),GOLD,0.1)
	draw_rect(Rect2(-1,-1.83,1.84,1.1),INK)
	draw_rect(Rect2(-0.86,-1.73,1.55,0.72),Color("835539"))
	shape([Vector2(-1.23,-1.7),Vector2(-0.86,-2.14),Vector2(0.67,-2.14),Vector2(1.06,-1.7)],TEAL,GOLD)
	if mode == T.Mode.FREIGHT:
		for x in [-0.71,0.55]:
			var center := Vector2(x,-1.28)
			draw_rect(Rect2(center-Vector2(0.27,0.33),Vector2(0.54,0.68)),Color("c68a49"))
			draw_line(center-Vector2(0.23,0.3),center+Vector2(0.23,0.3),INK,0.05)
			draw_line(center-Vector2(-0.23,0.3),center+Vector2(-0.23,0.3),INK,0.05)
		draw_line(Vector2(-1.0,-1.72),Vector2(0.9,-1.72),Color("bb4932"),0.12)
	draw_rect(Rect2(-1.01,-1.03,1.9,0.42),SORREL)
	for x in [-0.66,0.53]:
		var hub := Vector2(x,-0.35)
		draw_circle(hub,0.37,INK)
		draw_arc(hub,0.30,0,TAU,24,GOLD,0.045,true)
		for i in 4:
			var spoke := Vector2.from_angle(phase*0.55+i*PI/4)*0.3
			draw_line(hub-spoke,hub+spoke,GOLD,0.032,true)

func draw_flight() -> void:
	draw_set_transform(Vector2(0,-position.y*absf(get_parent().scale.y)))
	var glow := Color("78f3eb")
	var trail := -2.6 if moving else -1.25
	for i in [-1,0,1]:
		draw_line(Vector2(trail+abs(i)*0.35,i*0.10),Vector2(0.9,0.0),Color("99fff780"),0.08,true)
	if mirror:
		draw_set_transform(Vector2(0,-position.y*absf(get_parent().scale.y)),0,Vector2(1,0.27))
		draw_circle(Vector2.ZERO,1.02,Color("34678e"))
		draw_arc(Vector2.ZERO,1.02,0,TAU,48,GOLD,0.09,true)
		draw_arc(Vector2.ZERO,0.85,0,TAU,48,glow,0.05,true)
		for i in 6:
			draw_line(Vector2.ZERO,Vector2.from_angle(phase*0.25+i*TAU/6)*0.84,Color("bdeeff"),0.08,true)
	elif crane:
		var wing := -0.63+sin(phase)*0.29
		shape([Vector2(-1,wing),Vector2(0.18,-0.08),Vector2(0.73,-0.07),Vector2(0.95,-0.5),Vector2(1.4,-0.48),Vector2(1.02,-0.38),Vector2(0.79,0.12),Vector2(-0.8,0.14),Vector2(-0.52,-0.08)],Color.WHITE,TEAL)
		draw_circle(Vector2(0.99,-0.52),0.08,Color("c34436"))
	else:
		shape([Vector2(-0.72,-0.08),Vector2(0.87,-0.08),Vector2(1.33,0),Vector2(0.87,0.1),Vector2(-0.72,0.1)],Color.WHITE,glow)
		stroke(Vector2(-1.15,0),Vector2(-0.72,0),TEAL,0.1)
		stroke(Vector2(-0.72,-0.2),Vector2(-0.72,0.2),GOLD,0.06)

extends SceneTree

const Generator = preload("res://world_generator.gd")
const Sim = preload("res://world_simulation.gd")
const Detail = preload("res://terrain_view.gd")
var failed := false

func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL: ",message)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var world: Dictionary = JSON.parse_string(JSON.stringify(Generator.generate(41723)))
	var sim := Sim.new()
	sim.load_map(world)
	var initial := sim.save_state()
	var link := sim.crossing
	var north: Sim.Province = sim.provinces[1]
	check(link!=null and sim.relations.hostile(1,17),"initial hostility")
	check(link.RUIN.distance_to(Sim.Town.NORTH_GATE)>900 and not sim.town.is_street(link.RUIN,350),"formation away from gates and roads")
	check(not link.nearby(Sim.Town.RUINS+Vector2(5,0)).is_finite(),"crossroads are no longer a landing")
	for i in 32:
		var step := Vector2.from_angle(i*TAU/32)
		check(sim.is_regional_land(link.RUIN+step*4.5) and sim.is_regional_land(link.RUIN+step*26),"clear landing and patrol perimeter")
	check(not sim.town.route_crossed(Sim.Town.NORTH_GATE+Vector2.UP*16,link.RUIN),"clear path to formation")
	for point: Vector2 in [link.south_gate,link.north_gate,link.RUIN,link.palace]:
		check(sim.is_regional_land(point+Vector2.DOWN*2.5) and sim.is_regional_land(point+Vector2.RIGHT*2.5),"landings")
	sim.wares[1]=1
	sim.hero_point=link.RUIN
	check(not link.cross(sim,link.RUIN) and sim.wares[1]==1 and not link.active(),"insufficient stones")
	sim.wares[1]=2
	check(not link.cross(sim,link.palace) and sim.wares[1]==2,"remote access")
	sim.hero_meditating=true
	check(link.cross(sim,link.RUIN) and link.active() and sim.wares[1]==0,"repair")
	check(north.land.contains(sim.hero_point) and not sim.hero_meditating and not link.nearby(sim.hero_point).is_finite(),"arrived")
	var state := bytes_to_var(var_to_bytes(sim.save_state())) as Dictionary
	check(sim.restore_state(state) and sim.hero_point==link.Routes.WINTER_EXIT+Vector2.DOWN*2.5,"hero saved on northern side")
	link=sim.crossing
	check(not link.cross(sim,link.palace),"cannot go back through an exit")
	sim.hero_point=link.palace
	check(sim.hero_terrain_bonus()==0.5,"practice at entrance")
	check(link.cross(sim,link.palace) and sim.wares[1]==0 and sim.hero_point.distance_to(link.Routes.CRANE_EXIT)<4,"return without stones")
	check(not link.cross(sim,link.RUIN) and not link.nearby(sim.hero_point).is_finite(),"both exits one way")
	sim.hero_point=link.south_gate
	sim.silver=link.fare-1
	var before := sim.society.treasuries[0]
	check(not link.cross(sim,link.south_gate) and sim.silver==link.fare-1,"reject insufficient fare")
	sim.silver=link.fare
	check(link.cross(sim,link.south_gate) and sim.silver==0 and link.return_seal,"ticket paid")
	check(sim.society.treasuries[0]-before==roundi(link.fare*0.9),"treasury")
	check(sim.restore_state(bytes_to_var(var_to_bytes(sim.save_state()))),"ticket persists")
	link=sim.crossing
	check(link.cross(sim,link.north_gate) and not link.return_seal and sim.silver==0,"seal used once")
	check(sim.restore_state(initial),"new journey")
	sim.elapsed=7.1*Sim.SECONDS_PER_DAY
	sim.advance_regions()
	north=sim.provinces[1]
	link=sim.crossing
	check(link.active() and link.explorers.size()>1 and link.reserve==0 and link.south_visits>1,"simultaneous arrivals only repair once")
	var first := []
	var places := []
	for id in link.explorers:
		if link.explorers[id]!=6:
			continue
		first.append(id)
		var point := north.position(north.people[id],7.1)
		check(point.distance_to(link.Routes.CRANE_EXIT)<4 and point not in places,"separate visitors in Crane")
		places.append(point)
	check(first.size()>1,"several northern travellers arrive together")
	state=sim.save_state()
	var broken := state.duplicate(true)
	broken.provinces[1].crossing.explorers[9999]=6
	check(not sim.restore_state(broken) and sim.crossing==link,"reject corrupt explorer atomically")
	check(sim.restore_state(bytes_to_var(var_to_bytes(state))),"restore trip")
	sim.elapsed=14.1*Sim.SECONDS_PER_DAY
	sim.advance_regions()
	for id in first:
		check(not sim.crossing.explorers.has(id) and sim.crossing.south_ready.has(id),"independent return after reload")
	check(not sim.crossing.explorers.is_empty() and sim.crossing.active(),"later departures continue")
	check(sim.restore_state(initial),"reset for southern pilgrim")
	link=sim.crossing
	var pilgrim := sim.society.new_traveler(link.south_gate+Vector2(0,2))
	pilgrim.cultivation=Sim.Cultivation.new(5)
	pilgrim.home_city=0
	pilgrim.task=&"idle"
	pilgrim.silver=link.fare
	sim.society.add_person(pilgrim)
	var id := sim.society.all_people.find(pilgrim)
	var companion := sim.society.new_traveler(link.south_gate+Vector2(2,0))
	companion.cultivation=Sim.Cultivation.new(4)
	companion.home_city=0
	companion.task=&"idle"
	companion.silver=link.fare+50
	sim.society.add_person(companion)
	var other := sim.society.all_people.find(companion)
	sim.elapsed=Sim.SECONDS_PER_DAY
	sim.advance_regions()
	before=sim.society.treasuries[0]
	link.crane_tick(sim,1,null)
	link.crane_tick(sim,1,null)
	check(link.visitors.has(id) and pilgrim.task==link.VISIT and pilgrim.silver==0 and not link.active(),"NPC takes paid route")
	check(link.visitors.has(other) and companion.task==link.VISIT and companion.silver==50,"independent second fare")
	check(companion.point.distance_to(pilgrim.point)>0.7 and sim.society.treasuries[0]-before==roundi(link.fare*1.8),"distinct landings and correct total")
	sim.elapsed=2*Sim.SECONDS_PER_DAY
	sim.advance_regions()
	var later := sim.society.new_traveler(link.south_gate+Vector2(0,2))
	later.cultivation=Sim.Cultivation.new(3)
	later.home_city=0
	later.task=&"idle"
	later.wares[1]=2
	sim.society.add_person(later)
	var late_id := sim.society.all_people.find(later)
	link.crane_tick(sim,2,null)
	check(later.task==link.WALK,"new departure while others meditate")
	link.set_location(sim.society,later,link.RUIN)
	link.crane_tick(sim,2,null)
	check(link.active() and later.task==link.VISIT and later.wares[1]==0,"independent repair with active paid journeys")
	state=sim.save_state()
	broken=state.duplicate(true)
	broken.provinces[1].crossing.visitors[late_id].phase_day=99
	check(not sim.restore_state(broken) and sim.crossing==link,"reject a single invalid journey atomically")
	check(sim.restore_state(bytes_to_var(var_to_bytes(state))),"restore overlapping journeys")
	pilgrim=sim.society.all_people[id]
	companion=sim.society.all_people[other]
	later=sim.society.all_people[late_id]
	link=sim.crossing
	link.crane_tick(sim,3,null)
	check(pilgrim.task==link.HOME and pilgrim.point.distance_to(link.south_gate)<=link.REACH and pilgrim.silver==0,"same NPC returned")
	check(companion.task==link.HOME and later.task==link.VISIT,"different return dates")
	sim.elapsed=4*Sim.SECONDS_PER_DAY
	link.crane_tick(sim,4,null)
	check(later.task==link.VISIT and later.point.distance_to(link.palace)<4,"walk from northern exit")
	sim.elapsed=6*Sim.SECONDS_PER_DAY
	link.crane_tick(sim,6,null)
	check(later.task==link.HOME and later.point.distance_to(link.Routes.CRANE_EXIT)<=link.REACH,"return via own route")
	check(sim.restore_state(initial),"reset for UI")
	var detail := Detail.new()
	detail.simulation=sim
	root.add_child(detail)
	detail.size=Vector2(1280,720)
	link=sim.crossing
	sim.hero_point=link.RUIN
	sim.wares[1]=2
	detail.show_location(world,sim.hero_point,"Журавль",true)
	await process_frame
	detail.show_crossing()
	check(detail.travel_dialog.visible and detail.chosen_gate==link.RUIN,"confirmation")
	detail.travel_dialog.hide()
	detail.confirm_crossing()
	await process_frame
	check(detail.hero.visible and detail.winter_view.visible and detail.center==sim.hero_point,"hero in winter")
	var from := sim.hero_point
	detail.advance_hero(Vector2.LEFT,0.2)
	check(sim.hero_point!=from and detail.hero_position==sim.hero_point,"can walk on snow")
	detail.toggle_survey_map()
	await process_frame
	check(detail.winter_view.atlas and detail.winter_view.with_hero,"atlas")
	var click := InputEventMouseButton.new()
	click.button_index=MOUSE_BUTTON_LEFT
	click.pressed=true
	click.position=detail.winter_view.project(link.north_gate)
	detail.winter_view._gui_input(click)
	check(detail.center==sim.hero_point and detail.winter_view.atlas,"no atlas teleport")
	detail.toggle_survey_map()
	detail.show_crossing()
	check(not detail.travel_dialog.get_ok_button().visible,"no activation at arrival point")
	detail.travel_dialog.hide()
	sim.hero_point=link.palace
	detail.hero_position=link.palace
	detail.show_crossing()
	detail.travel_dialog.hide()
	detail.confirm_crossing()
	await process_frame
	check(not detail.winter_view.visible and detail.hero_position.distance_to(link.Routes.CRANE_EXIT)<4,"Crane view restored")
	detail.queue_free()
	await process_frame
	if not failed:
		print("PASS: interregional travel, repair, payment, expedition, save, walking and return")
	quit(1 if failed else 0)

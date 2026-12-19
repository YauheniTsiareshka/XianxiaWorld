extends "res://tests/check_hundred_days.gd"

const Belo=preload("res://belozerye_art.gd")
const Detail=preload("res://terrain_view.gd")
const Lake=Sim.Terrain.Lake

func run() -> void:
	var world: Dictionary=JSON.parse_string(JSON.stringify(Generator.generate(41723)))
	sim.load_map(world)
	var area: Sim.Province=sim.provinces[Lake.ID]
	var land: Lake=area.land
	check(area.population==175 and sim.relations.hostile(17,Lake.ID) and sim.relations.hostile(1,Lake.ID),"new population and diplomacy")
	var names:={}
	for p in area.people:
		check(p.name==Lake.local_name(p.id) and not names.has(p.name),"local name "+p.name)
		names[p.name]=true
	for site in land.sites+land.places:
		if site.kind=="lake":
			check(not sim.terrain.is_land_tile(Vector2i(site.point)),site.name)
			for road in land.roads:
				var nearest:=Geometry2D.get_closest_point_to_segment(site.point,road[0],road[1])
				check(nearest.distance_to(site.point)>site.radius+14,"lake near road "+site.name)
			continue
		check(land.contains(site.point) and sim.terrain.is_land_tile(Vector2i(site.point)),site.name)
	for point in [Lake.BIRCH,Lake.PINES]:
		var expected:=Sim.Terrain.Feature.BIRCH if point==Lake.BIRCH else Sim.Terrain.Feature.PINE
		var seen:=false
		for i in 200:
			var tree:=sim.terrain.feature_at(Vector2i(point)+Vector2i(i,0),Sim.Terrain.Ground.FOREST)
			if tree>=0:
				check(tree==expected,"forest type")
				seen=true
		check(seen,"forest populated")
	for i in land.sites.size():
		check(not land.graph.get_point_path(i,0).is_empty(),"road to capital")
	for road in land.roads:
		for i in 41:
			var point:=road[0].lerp(road[1],i/40.0)
			check(land.contains(point) and sim.terrain.is_land_tile(Vector2i(point)),"lake road")
	var link:=sim.crossing
	var detail:=Detail.new()
	detail.simulation=sim
	root.add_child(detail)
	detail.size=Vector2(1280,720)
	sim.hero_point=link.RUIN
	sim.wares[1]=2
	detail.show_location(world,sim.hero_point,"Журавль",true)
	await process_frame
	detail.show_crossing()
	check(detail.lake_button.visible,"lake link visible")
	detail.travel_dialog.hide()
	detail.confirm_crossing(false,true)
	await process_frame
	check(land.contains(sim.hero_point) and detail.winter_view.province==area,"arrival")
	for site in land.sites:
		sim.hero_point=site.point
		detail.apply_teleport(site.point)
		await process_frame
	sim.hero_point=Lake.GATE+Vector2.DOWN*2.5
	detail.apply_teleport(sim.hero_point)
	await process_frame
	for key in ["kremlin","terem","gate","watch","izba","sloboda","dvor"]:
		check(Belo.building(key)!=null,"sprite "+key)
	detail.toggle_survey_map()
	await process_frame
	check(detail.winter_view.atlas,"map")
	var atlas=detail.winter_view
	var click:=InputEventMouseButton.new()
	click.button_index=MOUSE_BUTTON_LEFT
	click.pressed=true
	for i in Lake.Legends.PLACES.size():
		click.position=atlas.project(Lake.Legends.PLACES[i][1])
		atlas._gui_input(click)
		check(atlas.trail==i,"select shrine "+str(i))
	detail.toggle_survey_map()
	for i in Lake.Legends.PLACES.size():
		var shrine:Vector2=Lake.Legends.PLACES[i][1]
		sim.hero_point=shrine+Vector2.DOWN*3
		detail.apply_teleport(sim.hero_point)
		await process_frame
		check(detail.world_interaction_hint().contains("уже изучено" if i==5 else "исследовать"),"shrine hint "+str(i))
		if i==2:
			detail.interact_world()
			check(sim.hero.manual_levels[Sim.Cultivation.LESHY]==1,"E learns Leshy")
	sim.hero_point=Lake.GATE+Vector2.DOWN*2.5
	detail.apply_teleport(sim.hero_point)
	detail.toggle_survey_map()
	await process_frame
	for skin in Belo.OUTFITS:
		var frames:=Belo.frames(skin)
		check(frames.size()==12,"walk sheet "+str(skin))
		for frame in frames:
			check(frame.get_height()>280 and frame.get_height()<360 and frame.get_width()<240,"trimmed sprite "+str(skin))
		var original:=detail.winter_view.actors[skin].get_size()
		check(absf(original.aspect()-frames[0].get_size().aspect())<0.10,"matching sprite proportions "+str(skin))
	check(Belo.outfit("Лада Соколова · 41",0)==1,"female traveller")
	check(Belo.outfit("Иван Соколов",2)==2,"guard")
	var gait:=Belo.Gait.new()
	var pos:=Vector2.ZERO
	var t:=0.0
	check(gait.follow(pos,t)==0,"standing")
	for dir in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
		var row:=4 if dir.x!=0 else (8 if dir.y<0 else 0)
		for col in [2,3,2,1]:
			pos+=dir*0.25
			t+=0.25
			var pose:=gait.follow(pos,t)
			check(pose==row+col and gait.follow(pos,t)==pose,"distance cycle and pause")
			check((gait.facing==Belo.Resident.Facing.WEST)==(dir.x<0),"mirror west")
		t+=0.1
		check(gait.follow(pos,t)==row,"stop")
	var guard=area.people.filter(func(p):return p.role=="Стражник").front()
	var resident=area.people.filter(func(p):return p.role=="Житель").front()
	var stop:=false
	var step:=false
	for tick in 80:
		var at:=tick*0.25/Lake.DAY
		var later:=at+0.25/Lake.DAY
		var dist:=area.position(resident,at).distance_to(area.position(resident,later))
		stop=stop or dist==0
		step=step or dist>0.24
		check(area.position(guard,at).distance_to(area.position(guard,later))>0.24,"patrol")
	check(stop and step,"walk and rest")
	detail.toggle_survey_map()
	detail.show_crossing()
	check(not detail.lake_button.visible and detail.travel_dialog.get_ok_button().visible,"return")
	detail.travel_dialog.hide()
	detail.confirm_crossing()
	await process_frame
	check(not land.contains(sim.hero_point),"left lake")
	var traveller:=sim.migration.passenger(Lake.ID,0)
	check(traveller.name.begins_with(Lake.local_name(traveller.key+200)),"migrant name")
	sim.migration.recruit(sim.society,traveller)
	var newcomer=sim.society.all_people.back()
	check(newcomer.origin_region==Lake.ID and newcomer.person_name==traveller.name,"migrant from Belozerye")
	var native_id:int=newcomer.social_id
	var migrant_sprite:=Sprite2D.new()
	newcomer.facing=Belo.Resident.Facing.WEST
	newcomer.moving=true
	newcomer.walk_distance=0.25
	detail.position_resident_pose(newcomer,migrant_sprite)
	var skin:=Belo.outfit(newcomer.person_name,0)
	check(migrant_sprite.texture==Belo.frames(skin)[6] and migrant_sprite.flip_h,"emigrant walks west")
	migrant_sprite.free()
	detail.queue_free()
	await process_frame
	check(sim.restore_state(bytes_to_var(var_to_bytes(sim.save_state()))),"world restored")
	check(sim.society.all_people[native_id].origin_region==Lake.ID,"origin saved")
	area=sim.provinces[Lake.ID]
	area.advance(40)
	var copy:=Sim.Province.new(land,40)
	check(area.deliveries>0 and copy.restore(area.save_state()),"production and conserved silver")
	area.advance(200)
	copy.advance(200)
	check(copy.save_state()==area.save_state(),"repeatable logistics")
	for i in area.accounts.size():
		area.accounts[i].living+=area.room(i)
	var moves:=sim.migration
	for i in 12:
		moves.send_volunteer(sim,Lake.ID)
	check(moves.ships[Lake.ID]==0 and not area.emigrants.is_empty(),"overland migration only")
	check(moves.road.any(func(m):return m.origin==Lake.ID and moves.valid_route(m,moves.day)),"native road")
	if not failed: print("PASS: Belozerye, %d residents, %d deliveries" % [copy.population,copy.deliveries])
	quit(int(failed))

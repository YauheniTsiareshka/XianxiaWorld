extends "res://tests/check_hundred_days.gd"

const Detail=preload("res://terrain_view.gd")
const Sands=Sim.Terrain.Sands

func run() -> void:
	var world: Dictionary=JSON.parse_string(JSON.stringify(Generator.generate(41723)))
	sim.load_map(world)
	var area: Sim.Province=sim.provinces[Sands.ID]
	var land: Sands=area.land
	check(area.population==154 and sim.relations.hostile(17,15) and sim.relations.hostile(1,15),"new population and diplomacy")
	for site in land.sites+land.places:
		check(land.contains(site.point) and sim.terrain.is_land_tile(Vector2i(site.point)),site.name)
	for i in land.sites.size():
		check(not land.graph.get_point_path(i,0).is_empty(),"road to capital")
	for road in land.roads:
		for i in 41:
			var point:=road[0].lerp(road[1],i/40.0)
			check(land.contains(point) and sim.terrain.is_land_tile(Vector2i(point)),"desert road")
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
	check(detail.sand_button.visible,"sand link visible")
	detail.travel_dialog.hide()
	detail.confirm_crossing(true)
	await process_frame
	check(land.contains(sim.hero_point) and detail.winter_view.province==area,"arrival")
	detail.toggle_survey_map()
	await process_frame
	check(detail.winter_view.atlas,"map")
	detail.toggle_survey_map()
	detail.show_crossing()
	check(not detail.sand_button.visible and detail.travel_dialog.get_ok_button().visible,"return")
	detail.travel_dialog.hide()
	detail.confirm_crossing()
	await process_frame
	check(not land.contains(sim.hero_point),"left desert")
	detail.queue_free()
	await process_frame
	sim.hero_point=land.mines[5]
	var before:=sim.ore.duplicate()
	check(sim.interact_region() and sim.mining_site>=0,"start mining")
	sim.advance(5.1)
	check(sim.ore!=before and not sim.sand_mine_ready(),"new ore and shift limit")
	check(sim.restore_state(bytes_to_var(var_to_bytes(sim.save_state()))) and not sim.sand_mine_ready(),"mining saved")
	area=sim.provinces[15]
	area.advance(40)
	var copy:=Sim.Province.new(land,40)
	check(area.deliveries>0 and area.sand.sold>0 and area.sand.mined>0 and copy.restore(area.save_state()),"production and conserved silver")
	area.advance(1000)
	copy.advance(1000)
	check(copy.save_state()==area.save_state(),"repeatable logistics")
	var bad:=area.save_state()
	bad.accounts[0].silver+=1
	check(not Sim.Province.new(land,1000).restore(bad),"forged silver rejected")
	if not failed: print("PASS: desert towns, UI, travel, extraction and 1000 days of local production")
	quit(int(failed))

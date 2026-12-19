extends "res://tests/check_hundred_days.gd"

func run() -> void:
	var scene = preload("res://main.tscn").instantiate()
	scene.persistence_enabled = false
	scene.show_title_menu = false
	root.add_child(scene)
	await process_frame
	scene.set_physics_process(false)
	var view = scene.terrain_view
	view.set_physics_process(false)
	sim = scene.simulation
	var x := sim.society.expeditions
	var art = view.wildlife_sprites
	check(art.forms.size()==6,"all six evolved forms loaded")
	for key in art.forms:
		check(art.forms[key].size()==3,"all directions "+key)
		for frames in art.forms[key]:
			check(frames.size()==12,"idle, movement and attack "+key)
			for frame in frames:
				check(frame.get_size()==Vector2(256,224),"frame alignment "+key)
	var panel = view.path_panel
	for i in x.sites.size():
		for point in [x.door(i),x.cub(i),x.seal(i,0),x.seal(i,1),x.seal(i,2),x.tomb(i)]:
			check(view.has_solid_ground(point),"dry landmark %d %s" % [i,point])
	sim.hero.learn_manual(0)
	view.apply_teleport(x.cub(0))
	await process_frame
	view.interact_world()
	check(panel.visible and panel.page == 4 and panel.actions.get_child_count()==1,"cub interaction")
	panel.actions.get_child(0).pressed.emit()
	check(sim.hero.companion.species==0,"bound via UI")
	panel.hide()
	sim.advance(0.1)
	x.sites[0].opened = 0
	view.apply_teleport(x.door(0))
	await process_frame
	view.interact_world()
	panel.actions.get_child(0).pressed.emit()
	check(not panel.visible and x.trials.has(-1),"formation does not pause while waiting")
	sim.advance(6.2)
	view.apply_teleport(x.seal(0,x.rune(0)))
	await process_frame
	view.interact_world()
	check(panel.visible and panel.text.text.contains("Зал печатей"),"seal chamber")
	panel.actions.get_child(0).pressed.emit()
	sim.advance(5.2)
	view.apply_teleport(x.tomb(0))
	await process_frame
	view.interact_world()
	check(panel.visible and panel.actions.get_child_count()==1,"tomb reachable")
	panel.actions.get_child(0).pressed.emit()
	check(sim.scrolls[Sim.Cultivation.PACT]==1,"loot via UI")
	panel.hide()
	# Exercise the three skill overlays and the pack indicator on the real map.
	x.grow_litters(4)
	var r:=x.lives.ranges
	for i in [1,2,3]:
		var g:Dictionary=r.grounds[i]
		var a:Dictionary=x.lives.free[i+1]
		a.beast.spirit=a.beast.FINAL
		a.beast.hunts=10
		g.ruler=i+1
		g.since=0
		g.lord=true
		var guard:Dictionary=x.lives.free[i+4]
		guard.point=g.point+Vector2.RIGHT
		guard.beast.hunts=1
		r.war.muster(x.lives.free,g,i,11)
		sim.hero_point=g.point+Vector2.DOWN
		view.apply_teleport(sim.hero_point)
		r.war.begin(sim.society,i,g,r.war.HERO)
		r.war.swing(sim.society,r,i,g,a,sim.hero_point,sim.elapsed)
		a.wounds=1000.0
		view.spirit_layer.queue_redraw()
		await process_frame
		view.minimap.sync(sim,sim.hero_point,0,-1,Rect2(g.point-Vector2.ONE*4,Vector2.ONE*8))
		var enemy=view.minimap.dots[view.minimap.Side.ENEMY]
		check(enemy.has(a.point) and enemy.has(guard.point),"leader and follower appear as threats")
		check(x.status(sim).contains(r.war.SKILLS[a.beast.species]),"path page shows the leader's skill")
		check(x.actions(sim).is_empty(),"no contract during combat")
	if not failed: print("PASS: terrain, packs and hero interactions")
	quit(int(failed))

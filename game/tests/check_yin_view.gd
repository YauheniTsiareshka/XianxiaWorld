extends "res://tests/check_save.gd"

func run() -> void:
	var directory=OS.get_cmdline_user_args()[0].trim_prefix("--scratch=")
	DirAccess.make_dir_recursive_absolute(directory)
	if not write_map(directory,41723):
		fail("Map")
		return
	var game=await open_world(directory,false)
	game.get_node("TitleMenu").new_game_button.pressed.emit()
	await process_frame
	var view=game.terrain_view
	var s=game.simulation
	var y=s.Yin.branch(s).yin
	s.hero=Cultivation.new(21)
	s.hero_point=y.point
	view.apply_teleport(y.point)
	var key=InputEventKey.new()
	key.physical_keycode=KEY_Y
	key.pressed=true
	view._unhandled_key_input(key)
	var panel=view.yin_panel
	await process_frame
	if not panel.visible:
		fail("Missing Y panel")
		return
	panel.perform("oath",Vector2.INF)
	view.position_hero()
	var scroll=view.character_panel.scroll
	scroll.refresh_attributes(s.hero)
	scroll.selected_technique=Cultivation.YIN
	scroll.refresh_techniques(s.hero)
	if y.hero.is_empty() or not scroll.active_text.text.contains("Трупа Инь"):
		fail("Joining and technique")
		return
	var b=s.Yin.branch(s).bodies
	var id=b.fallen("test","Странник",Cultivation.new(10),1,y.point,0,"бой")
	b.ground[id].right="договор"
	panel.refresh()
	panel.perform("take",y.point)
	panel.perform("prepare",Vector2.INF)
	var m=y.hero
	if not s.Yin.Art.seal(m,s.hero,1,0):
		fail("Ritual")
		return
	panel.perform("call",Vector2.INF)
	view._unhandled_key_input(key)
	view.update_field_markers()
	view.winter_view.queue_redraw()
	await process_frame
	await process_frame
	if not panel.visible or m.puppet.is_empty() or not m.puppet.awake:
		fail("Summon")
		return
	var spirit:Dictionary=m.puppet
	spirit.level=31
	y.escape(m,y.point,0)
	y.ThreadArt.bind(s.hero,{})
	spirit.memory.fragments=3
	spirit.intent="культивация"
	y.freedom.uncover(spirit,y.freedom.lives[id],1)
	y.archive.tablets[m.cell].secret=2
	panel.refresh()
	view.spirit_layer.queue_redraw()
	await process_frame
	await process_frame
	var visible_form:=false
	for label in panel.list.get_children():
		if label is Label and "Странник" in label.text and "человек" in label.text:visible_form=true
	if not visible_form or not s.Yin.targets(s,y.point,4.0).is_empty():
		fail("Human identity and neutral status")
		return
	game.queue_free()
	await process_frame
	print("PASS: school, panel, controls, outfit and scroll")
	quit()

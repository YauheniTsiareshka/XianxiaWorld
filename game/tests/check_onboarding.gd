extends SceneTree

const Main = preload("res://main.tscn")
const Town = preload("res://region17_town.gd")
const Dialogue = preload("res://town_dialogue.gd")

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)

func run() -> void:
	var view = Main.instantiate()
	view.persistence_enabled = false
	view.show_title_menu = false
	root.add_child(view)
	await process_frame
	var detail = view.terrain_view
	var sim = view.simulation
	view.set_physics_process(false)
	detail.set_physics_process(false)
	sim.study_scroll(0)
	detail.refresh_character()
	check(detail.hero_activity.text.contains("1") and detail.hero_activity.text.contains("мишен"), "Show the assigned training key after studying the starter book.")
	sim.abilities.assign_slot(sim.hero, 4, 0)
	sim.hero_notice = "Ты прошёл через портал."
	detail.refresh_character()
	check(detail.hero_activity.text.contains("5") and detail.hero_activity.text.contains(sim.hero_notice), "Training hint must follow a moved skill without hiding the latest event.")
	sim.abilities.clear_slot(4)
	detail.refresh_character()
	check(detail.hero_activity.text.contains("K"), "An empty bar must explain how to assign a skill.")
	var answer: String = Dialogue.LINES["Ло Вэнь"][1][0][1].to_lower()
	for herb in ["кроволист", "лунная мята", "нефритовый корень"]:
		check(answer.contains(herb), "The herbalist must name a real contract ingredient: " + herb)

	for dimensions in [Vector2i(1040, 790), Vector2i(640, 580)]:
		root.size = dimensions
		await process_frame
		var font := ThemeDB.fallback_font
		var available: float = detail.facing_button.position.x - 40
		var font_size: int = detail.heading_font_size(font, detail.caption, available)
		check(font.get_string_size(detail.caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= available, "Coast title clipped.")
		sim.hero_greeted = false
		detail.apply_teleport(Town.GATE + Vector2(0, 2))
		detail.greet_at_gate()
		await process_frame
		await process_frame
		var dialog = detail.conversation
		check(dialog.visible and dialog.answers.get_child_count() == 3, "Missing first guard conversation.")
		var last = dialog.answers.get_child(2)
		for panel in [detail.ability_bar, detail.dock]:
			check(not panel.visible or not panel.get_global_rect().intersects(last.get_global_rect()), "Last reply obscured at " + str(dimensions))
		var point: Vector2 = last.get_global_rect().get_center()
		for down in [true, false]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.position = point
			click.global_position = point
			click.pressed = down
			root.push_input(click)
		check(dialog.choices.is_empty(), "A click on the last answer must reach the guard.")
		dialog.dismiss()
		check(detail.ability_bar.visible and detail.dock.visible, "Restore both panels after dialogue.")
		sim.hero_greeted = false
		detail.greet_at_gate()
		var key := InputEventKey.new()
		key.physical_keycode = KEY_3
		key.pressed = true
		root.push_input(key)
		key.pressed = false
		root.push_input(key)
		check(dialog.visible and dialog.choices.is_empty() and dialog.line.text.contains("культиватор"), "Key 3 must select the cultivator reply.")
		dialog.dismiss()
	var portal = get_nodes_in_group(&"travel_gates")[0]
	detail.apply_teleport(detail.town.portals[0])
	check(portal.modulate.a < 0.6, "Reveal player behind the portal.")
	detail.apply_teleport(detail.town.portals[0] + Vector2.DOWN * 4)
	check(portal.modulate.a == 1.0, "Restore portal after walking away.")
	sim.explore(detail.town.buildings[Town.ALCHEMIST].foot)
	sim.explore(detail.hero_position)
	detail.toggle_survey_map()
	var chart = detail.survey_map
	check(not detail.hero_status.visible, "The map must not leave the cropped portrait visible.")
	check(view.time_controls.visible and not view.time_controls.get_global_rect().intersects(chart.get_global_rect()), "The map must leave time controls accessible.")
	var toggle = chart.get_node_or_null("LocalMap")
	check(toggle != null and toggle.visible, "Missing local map switch.")
	if toggle != null:
		toggle.pressed.emit()
		check(chart.local_view and chart.local_landmarks().has("Лавка алхимика"), "Discovered shop should appear on the local map.")
		var occupied := PackedVector2Array([Vector2(200, 200), Vector2(200, 180)])
		var marker: Vector2 = chart.marker_position(Vector2(200, 196), occupied)
		for other in occupied:
			check(marker.distance_to(other) >= 21.0, "Local markers overlap.")
		chart.cells = {}
		check(chart.local_landmarks().is_empty(), "Do not reveal unexplored buildings.")
		toggle.pressed.emit()
		check(not chart.local_view, "Switch back to the regional map.")
	detail.toggle_survey_map()
	check(detail.hero_status.visible, "Restore portrait on closing the map.")
	if failures == 0:
		print("PASS: training hints, herbs, clickable dialogue, portal visibility and local map fog")
	quit(1 if failures else 0)

extends Node2D

const Simulation = preload("res://world_simulation.gd")
const Cultivation = preload("res://cultivation_state.gd")
const HeroAbilities = preload("res://hero_abilities.gd")
const TINTS := [Color("89e0ad"), Color("94d9ff"), Color("f5cb6b")]

var simulation: Simulation
var origin := Vector2.ZERO
var show_target := false

func _draw() -> void:
	if simulation == null:
		return
	var combat := simulation.abilities
	if show_target:
		draw_target(HeroAbilities.TARGET_POINT - origin, combat)
	if combat.beam_remaining > 0.0:
		var from := combat.beam_from - origin - Vector2(0.0, 0.9)
		var to := combat.beam_to - origin - Vector2(0.0, 0.9)
		var tint: Color = Color("f29d72") if combat.beam_ability < 0 else TINTS[Cultivation.ability_manual(combat.beam_ability)]
		tint.a = combat.beam_remaining / HeroAbilities.BEAM_DURATION
		draw_line(from, to, Color(tint, tint.a * 0.35), 0.3, true)
		draw_line(from, to, tint, 0.08, true)
		draw_circle(to, 0.20, tint, false, 0.07, true)
	var hero := simulation.hero_point - origin
	if combat.guard_remaining > 0.0:
		var tint: Color = TINTS[Cultivation.ability_manual(combat.guard_ability)]
		draw_circle(hero - Vector2(0.0, 0.83), 0.97, Color(tint, 0.14), true, -1.0, true)
		draw_arc(hero - Vector2(0.0, 0.83), 0.97, 0.0, TAU, 28, Color(tint, 0.82), 0.065, true)
	if combat.casting >= 0:
		var tint: Color = TINTS[Cultivation.ability_manual(combat.casting)]
		var fraction := clampf(1.0 - combat.cast_remaining / simulation.hero.ability_prepare_time(combat.casting), 0.0, 1.0)
		draw_arc(hero, 0.58, 0.0, TAU, 24, Color(tint, 0.32), 0.045, true)
		draw_arc(hero, 0.58, -PI * 0.5, TAU * fraction - PI * 0.5, 24, tint, 0.075, true)

func draw_target(point: Vector2, combat: HeroAbilities) -> void:
	var pole := Color("493426")
	var wood := Color("a57547") if combat.target_hp > 0.0 else Color("705c4b")
	draw_circle(point, 0.49, Color("221a156c"))
	draw_rect(Rect2(point + Vector2(-0.15, -1.72), Vector2(0.30, 1.72)), pole)
	var head := point - Vector2(0.0, 1.10)
	draw_circle(head, 0.57, pole, true, -1.0, true)
	draw_circle(head, 0.49, wood, true, -1.0, true)
	draw_arc(head, 0.34, 0.0, TAU, 20, Color("e1a97b"), 0.09, true)
	draw_circle(head, 0.13, Color("713d32"), true, -1.0, true)
	if combat.response_remaining > 0.0:
		draw_arc(head, 0.63, -PI * 0.5, TAU * combat.response_remaining - PI * 0.5, 22, Color("f4b77a"), 0.07, true)
	var zoom := maxf(scale.x, 1.0)
	draw_set_transform(point - Vector2(0.0, 1.92), 0.0, Vector2.ONE / zoom)
	var font := ThemeDB.fallback_font
	var caption := "Учебная мишень" if combat.target_hp > 0.0 else "Мишень восстанавливается"
	var width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	var baseline := Vector2(-width * 0.5, -12.0)
	draw_string_outline(font, baseline, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 5, Color("17242c"))
	draw_string(font, baseline, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("f0e2c6"))
	draw_rect(Rect2(-24.0, -6.0, 48.0, 4.0), Color("36231d"))
	draw_rect(Rect2(-24.0, -6.0, 48.0 * combat.target_hp / HeroAbilities.TARGET_HP, 4.0), Color("e49d6e"))
	draw_set_transform(Vector2.ZERO)

extends SceneTree

const Wildlife = preload("res://region_wildlife.gd")
const Schedule = preload("res://npc_schedule.gd")
const Resident = preload("res://town_resident.gd")

var failed := false

func check(value: bool, label: String) -> void:
	if not value:
		printerr("FAIL ", label)
		failed = true

func _initialize() -> void:
	for rank in range(51):
		var expected: float = [30.0, 15.0, 7.5, 3.75, 1.5, 0.75][ceili(rank / 10.0)]
		check(Schedule.plan_interval(rank) == expected, "rank %d" % rank)
	var calendar := Schedule.new()
	var p := Resident.new("Test", "", "", Vector2.ZERO, 0)
	p.social_id = 0
	p.task = &"idle"
	check(calendar.plan_due(p, 0.0), "initial plan")
	check(not calendar.plan_due(p, 29.99), "quiet mortal")
	calendar.release(30.0)
	check(p.plan_at == 0.0, "queue releases due plans")
	check(calendar.plan_due(p, 30.0), "mortal due")
	p.hurt_at = 30.1
	check(calendar.plan_due(p, 30.1), "damage wakes")
	p.task = &"craft"
	check(calendar.plan_due(p, 45.0), "work never postponed")
	p.task = &"idle"
	check(calendar.plan_due(p, 61.0), "wake after shift")
	p.task = &"sect"
	p.social_id = 13
	check(calendar.plan_due(p, 62.0) and p.plan_at != 90.0, "staggered deadlines")
	calendar.release(90.0)
	check(p.plan_at > 90.0, "old deadline cannot wake new plan")
	var pupil := Resident.new("Pupil", "", "", Vector2.ZERO, 0, -1, Resident.BEGINNER)
	pupil.managed = true
	pupil.task = &"settlement_wait"
	pupil.meditating = true
	pupil.plan_at = 110.0
	pupil.pending_practice = 10.0
	var copy := Resident.new("", "", "", Vector2.ZERO, 0)
	check(copy.restore_state(pupil.save_state()), "load deferred training")
	check(copy.plan_at == pupil.plan_at and copy.pending_practice == 10.0, "preserve deadlines and credit")
	var c := pupil.cultivation
	var rate := c.manual_knowledge_rate(1.0, 0.0)
	c.manual_progress[c.active_manual] = c.knowledge_target() - 0.5 * rate / Schedule.DAY
	check(is_equal_approx(Schedule.practice_span(pupil, 0.0), 0.5), "stop at next level")
	for radius in [120, 121, 500, 501, 2000, 2001]:
		var expected := 1 if radius <= 120 else (2 if radius <= 500 else (4 if radius <= 2000 else 8))
		check(Schedule.distance_factor(radius * radius) == expected, "distance tier")
	p.plan_at = 0.0
	p.hurt_at = -INF
	p.task = &"idle"
	p.social_id = 0
	check(calendar.plan_due(p, 0.0, Vector2(2200, 0)) and p.plan_at == 240.0, "distant plan")
	Schedule.approach(p, Vector2(10, 0))
	check(p.plan_at == 0.0, "near player wakes plan")
	var seeded := Resident.new("Boundary", "", "", Vector2.ZERO, 0)
	seeded.cultivation = Resident.Cultivation.new(10)
	var book := 1
	seeded.cultivation.manual_levels[book] = 10
	seeded.cultivation.select_manual(book)
	seeded.cultivation.breakthrough = Resident.Cultivation.BREAKTHROUGH_TARGET - 0.001
	seeded.plan_at = 115.0
	seeded.practice(0.01, 0.0)
	check(seeded.cultivation.ready_for_pill() and seeded.plan_at == 0.0, "readiness wakes planning")
	check_wildlife()
	if not failed:
		print("PASS cadence")
	quit(1 if failed else 0)

func check_wildlife() -> void:
	var w := Wildlife.new()
	var b := Wildlife.Beast.new()
	b.kind = "wolf"
	b.point = Vector2(30, 30)
	b.rank = 1
	var den := Wildlife.Den.new()
	den.point = b.point
	den.beasts.append(b)
	check(Wildlife.Patrol.rest_time(b, den.point, 0) == 30.0, "recover in den")
	b.qi = b.max_qi()
	check(Wildlife.Patrol.rest_time(b, den.point, 400) == 60.0, "night rest")
	w._cities = PackedVector2Array([Vector2(1000,30)])
	w.open_area = func(_at, _radius): return true
	den.raid_city = 0
	den.route = w._cities
	var start := b.point
	check(w.march(b, den, {}, Vector2.INF, 5.0), "open raid leg")
	check(is_equal_approx(b.point.distance_to(start), 5.0 * b.speed()), "march distance")
	check(not w.march(b, den, {Vector2i.ZERO:true}, Vector2.INF, 5.0), "observer prevents batching")
	check(not w.march(b, den, {}, b.point, 5.0), "player prevents batching")
	w.open_area = func(_at, _radius): return false
	check(not w.march(b, den, {}, Vector2.INF, 5.0), "no shortcuts through obstacles")
	var hits := [0]
	b.target = &"hero"
	b.resting = true
	b.patrol_at = 40
	var target := b.point + Vector2.UP
	w.set_combat(Callable(), func(_who): return target,
		func(_who, _damage, _from): hits[0] += 1, Callable())
	w._advance_beast(b, den)
	check(not b.resting and b.patrol_at == 0 and hits[0] == 0, "wake and wind up")
	w._clock += Wildlife.ATTACK_WINDUP
	w._advance_beast(b, den)
	check(hits[0] == 1, "full combat cadence")

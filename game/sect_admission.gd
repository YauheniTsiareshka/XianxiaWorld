extends RefCounted

const Cultivation = preload("res://cultivation_state.gd")
const Traits = preload("res://spiritual_traits.gd")
const Town = preload("res://region17_town.gd")

var branch := -1
# A technique can be taught by different schools.
var school := -1
var joined := false
var progress := 0.0

func pending() -> bool:
	return branch >= 0 and not joined

static func default_side(choice: int) -> int:
	return Town.Roster.CRIMSON if choice == Cultivation.CRIMSON else Town.Roster.BRANCHES

static func manuals(side_id: int) -> Array:
	if not Town.Roster.sect(side_id):
		return []
	if side_id == Town.Roster.BRANCHES:
		return Cultivation.BRANCHES
	if side_id == Town.Roster.CRIMSON:
		return [Cultivation.CRIMSON]
	return Town.Roster.SECTS[side_id-Town.Roster.CITY_COUNT].manuals

func side() -> int:
	return default_side(branch) if school < 0 else school

func crimson() -> bool:
	return side() == Town.Roster.CRIMSON

func three_branches_member() -> bool:
	return joined and side() == Town.Roster.BRANCHES

func sect_name() -> String:
	return Town.Roster.sect_names[side()-Town.Roster.CITY_COUNT]

func at_trial(point: Vector2) -> bool:
	return point.distance_squared_to(Town.Roster.court(side())) <= Town.COURT_RADIUS * Town.COURT_RADIUS

func apply(choice: int, target := -1) -> bool:
	if target == -1:
		target = default_side(choice)
	if joined or not Town.Roster.sect(target) or choice not in manuals(target):
		return false
	school = target
	branch = choice
	progress = 0.0
	return true

static func duration(choice: int, traits: Traits) -> float:
	return 6.0 / (1.0 + traits.practice_bonus(choice, false) / 100.0)

static func on_mosaic(point: Vector2, choice := -1) -> bool:
	var center := Town.CRIMSON_COURT if choice == Cultivation.CRIMSON else Town.SECT_COURT
	return point.distance_squared_to(center) <= Town.COURT_RADIUS * Town.COURT_RADIUS

func advance(delta: float, traits: Traits, point: Vector2, meditating: bool) -> bool:
	if not pending():
		return false
	if not meditating or not at_trial(point):
		progress = 0.0
		return false
	progress += delta
	if progress < duration(branch, traits):
		return false
	progress = 0.0
	joined = true
	return true

func save_state() -> Dictionary:
	return {"school": school, "branch": branch, "joined": joined, "progress": progress}

func restore_state(data: Variant) -> bool:
	if not data is Dictionary or not data.get("branch") is int or not data.get("joined") is bool:
		return false
	var target: Variant = data.get("school",-1)
	if not target is int or (target != -1 and (not Town.Roster.sect(target) or data.branch < 0)):
		return false
	if data.branch != -1 and data.branch not in manuals(default_side(data.branch) if target == -1 else target):
		return false
	if not data.get("progress") is float or not (data.progress >= 0.0 and data.progress < 6.0):
		return false
	if (data.joined and data.branch == -1) or ((data.joined or data.branch == -1) and data.progress != 0.0):
		return false
	school = target
	branch = data.branch
	joined = data.joined
	progress = data.progress
	return true

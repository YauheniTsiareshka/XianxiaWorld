extends RefCounted

const Cultivation = preload("res://cultivation_state.gd")
const Traits = preload("res://spiritual_traits.gd")
const Town = preload("res://region17_town.gd")

var branch := -1
var joined := false
var progress := 0.0

func pending() -> bool:
	return branch >= 0 and not joined

func crimson() -> bool:
	return branch == Cultivation.CRIMSON

func three_branches_member() -> bool:
	return joined and not crimson()

func sect_name() -> String:
	return Town.CRIMSON_NAME if crimson() else Town.SECT_NAME

func at_trial(point: Vector2) -> bool:
	return on_mosaic(point, branch)

func apply(choice: int) -> bool:
	if joined or (choice != Cultivation.CRIMSON and choice not in Cultivation.BRANCHES):
		return false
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
	return {"branch": branch, "joined": joined, "progress": progress}

func restore_state(data: Variant) -> bool:
	if not data is Dictionary or not data.get("branch") is int or not data.get("joined") is bool:
		return false
	if data.branch != -1 and data.branch != Cultivation.CRIMSON and data.branch not in Cultivation.BRANCHES:
		return false
	if not data.get("progress") is float or not (data.progress >= 0.0 and data.progress < 6.0):
		return false
	if (data.joined and data.branch == -1) or ((data.joined or data.branch == -1) and data.progress != 0.0):
		return false
	branch = data.branch
	joined = data.joined
	progress = data.progress
	return true

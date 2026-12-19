extends RefCounted

# Both professions use the same difficulty scale, but separate progress.
const MIN_LEVEL := [1,5,10,20,30]
const MAX_SKILL := 100
var skill: int
var experience := 0
var _minimum_skill: int

func _init(starting_skill := 1) -> void:
	_minimum_skill = starting_skill
	skill = starting_skill

static func target(level: int) -> int:
	return 3 + floori(level / 5.0)

func save_state() -> Dictionary:
	return {"skill":skill,"experience":experience}

func restore(data: Variant) -> bool:
	if not data is Dictionary or not data.get("skill") is int or not data.get("experience") is int:
		return false
	if data.skill < _minimum_skill or data.skill > MAX_SKILL or data.experience < 0 or data.experience >= target(data.skill):
		return false
	skill = data.skill
	experience = data.experience
	return true

func success_percent(grade: int,mastery: int) -> int:
	if grade < 1 or grade > MIN_LEVEL.size() or mastery < MIN_LEVEL[grade-1]:
		return 0
	return clampi(60-20*(grade-1)+2*mastery+skill,1,100)

func resolve(grade: int,mastery: int,roll: int) -> bool:
	if roll < 0 or roll >= success_percent(grade,mastery):
		return false
	if skill < MAX_SKILL:
		experience += grade
		while skill < MAX_SKILL and experience >= target(skill):
			experience -= target(skill)
			skill += 1
		if skill == MAX_SKILL:
			experience = 0
	return true

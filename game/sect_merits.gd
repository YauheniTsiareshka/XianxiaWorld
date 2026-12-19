extends RefCounted

const Town = preload("res://region17_town.gd")
const Admission = preload("res://sect_admission.gd")
const Market = preload("res://region_market.gd")

enum Task { COURT, PATROL, HERBS, BAND }
const TASKS := [
	{"name": "Поддержать формацию", "reward": 20, "hint": "Медитируй на мозаике 20 с (M). Можно делать перерывы."},
	{"name": "Дозор у руин", "reward": 30, "hint": "Посети руины в 100 м по дороге на восток от секты."},
	{"name": "Сбор для лазарета", "reward": 50, "hint": "Принеси кроволист, лунную мяту и нефритовый корень. Нужно по одному растению."},
	{"name": "Разгромить шайку", "reward": 80, "hint": "Победи хотя бы одного участника и добейся распада шайки. Доложи в секте."},
]
const BAND_DEFEATED := 2.0
const INNER_THRESHOLD := 100
const PRACTICE_TIME := 20.0
const MEDICINE_COSTS := {0:15, 1:20, 4:60}
const BOOK_COST := 80

var earned := 0
var balance := 0
var task := -1
var band := ""
var joint := false
var progress := 0.0
var claimed := PackedInt32Array([-1, -1, -1])

func inner() -> bool:
	return earned >= INNER_THRESHOLD

func title() -> String:
	return "Внутренний ученик" if inner() else "Внешний ученик"

func available(index: int, day: int) -> bool:
	return task == -1 and index >= 0 and index < claimed.size() and claimed[index] < day

func accept(index: int, day: int) -> bool:
	if not available(index, day):
		return false
	task = index
	progress = 0.0
	return true

# A regional order belongs to the whole sect. Only daily tasks use claimed.
func accept_order(target: String, with_party := false) -> bool:
	if task != -1 or target.is_empty():
		return false
	task = Task.BAND
	band = target
	joint = with_party
	progress = 0.0
	return true

func credit_defeat(faction: StringName) -> void:
	if task == Task.BAND and band == faction and progress == 0.0:
		progress = 1.0

# Called once when the last active member leaves the gang.
func resolve_order() -> bool:
	if task != Task.BAND:
		return false
	if progress == 0.0:
		cancel()
		return false
	progress = BAND_DEFEATED
	return true

func cancel() -> void:
	band = ""
	joint = false
	task = -1
	progress = 0.0

func advance(delta: float, point: Vector2, meditating: bool) -> bool:
	match task:
		Task.COURT:
			if progress < PRACTICE_TIME and meditating and Admission.on_mosaic(point):
				progress = minf(progress + delta, PRACTICE_TIME)
				return progress >= PRACTICE_TIME
		Task.PATROL:
			if progress == 0.0 and point.distance_to(Town.RUINS) <= 4.0:
				progress = 1.0
				return true
	return false

func ready(herbs: PackedInt32Array) -> bool:
	match task:
		Task.COURT: return progress >= PRACTICE_TIME
		Task.PATROL: return progress == 1.0
		Task.BAND: return progress == BAND_DEFEATED
		Task.HERBS: return herbs[0] > 0 and herbs[1] > 0 and herbs[2] > 0
	return false

func objective(herbs: PackedInt32Array) -> String:
	if task == -1:
		return "Поручения выдают наставники, старейшины и глава секты."
	if ready(herbs):
		return "Готово · сдай поручение наставнику, старейшине или главе."
	if task == Task.BAND:
		if joint:
			return "«%s» · %s" % [band, "Завершите разгром шайки." if progress > 0 else "Держись рядом с отрядом в бою."]
		return "«%s» · %s" % [band, "Заверши разгром шайки." if progress > 0 else TASKS[task].hint]
	if task == Task.HERBS:
		var list := PackedStringArray()
		for i in 3:
			list.append("%s %d/1" % [Market.HERB_NAMES[i], mini(1, herbs[i])])
		return ", ".join(list)
	if task == Task.COURT:
		return "Медитация на мозаике (M) · %d из %d с" % [floori(progress), int(PRACTICE_TIME)]
	return TASKS[task].hint

func submit(herbs: PackedInt32Array, day: int) -> int:
	if not ready(herbs) or (task != Task.BAND and claimed[task] >= day):
		return 0
	if task == Task.HERBS:
		for i in 3:
			herbs[i] -= 1
	var amount: int = TASKS[task].reward
	if task != Task.BAND:
		claimed[task] = day
	earned += amount
	balance += amount
	cancel()
	return amount

func save_state() -> Dictionary:
	return {"earned": earned, "balance": balance, "task": task, "band": band, "joint": joint, "progress": progress, "claimed": claimed.duplicate()}

func restore_state(data: Variant, day: int) -> bool:
	if not data is Dictionary or not data.get("earned") is int or not data.get("balance") is int:
		return false
	if data.balance < 0 or data.balance > data.earned or not data.get("task") is int or data.task < -1 or data.task >= TASKS.size():
		return false
	if not data.get("claimed") is PackedInt32Array or data.claimed.size() != claimed.size():
		return false
	for stamp in data.claimed:
		if stamp < -1 or stamp > day:
			return false
	if not data.get("joint", false) is bool or (data.get("joint", false) and data.task != Task.BAND):
		return false
	if not data.get("band", "") is String or (data.task == Task.BAND) != (data.get("band", "") != ""):
		return false
	if data.task >= 0 and data.task != Task.BAND and data.claimed[data.task] >= day:
		return false
	if not data.get("progress") is float or not is_finite(data.progress) or data.progress < 0:
		return false
	match data.task:
		Task.BAND:
			if data.progress not in [0.0, 1.0, BAND_DEFEATED]:
				return false
		Task.COURT:
			if data.progress > PRACTICE_TIME:
				return false
		Task.PATROL:
			if data.progress not in [0.0, 1.0]:
				return false
		_:
			if data.progress != 0.0:
				return false
	earned = data.earned
	balance = data.balance
	task = data.task
	band = data.get("band", "")
	joint = data.get("joint", false)
	progress = data.progress
	claimed = data.claimed.duplicate()
	return true

extends RefCounted

const Snapshot = preload("res://snapshot_fields.gd")
const FIELDS := ["first_day", "last_day", "visits", "ferry", "duel"]
const GIFT := 50
const LESSON_GAIN := 10.0

enum Ferry { NONE, WAITING, HELPED, DECLINED, OFFENDED, APOLOGIZED, LESSON }
enum Duel { NONE, HERO_WON, RESIDENT_WON, FORFEIT }

var first_day := 0
var last_day := 0
var visits := 0
var ferry := Ferry.NONE
var duel := Duel.NONE

func meet(day: int) -> void:
	if day <= last_day:
		return
	if first_day == 0:
		first_day = day
	last_day = day
	visits += 1

func attitude() -> String:
	match ferry:
		Ferry.HELPED: return "Благодарность"
		Ferry.OFFENDED: return "Обида"
		Ferry.APOLOGIZED: return "Примирение"
		Ferry.LESSON: return "Дружба"
	if duel != Duel.NONE:
		return "Соперничество"
	return "Приятельство" if visits >= 3 else "Знакомство"

func duel_greeting() -> String:
	match duel:
		Duel.HERO_WON: return "Помню, как ты одолел меня на арене."
		Duel.RESIDENT_WON: return "В прошлый раз на арене победа досталась мне."
		Duel.FORFEIT: return "В прошлый раз ты покинул арену до конца боя."
	return ""

func history() -> String:
	var lines := PackedStringArray()
	match ferry:
		Ferry.HELPED, Ferry.LESSON:
			lines.append("У пристани ты дал %d серебра на лечебную пилюлю." % GIFT)
			if ferry == Ferry.LESSON:
				lines.append("В благодарность попутчик провёл для тебя урок.")
		Ferry.DECLINED: lines.append("У пристани ты отказал в помощи.")
		Ferry.OFFENDED: lines.append("Ты обидел попутчика у пристани.")
		Ferry.APOLOGIZED: lines.append("Попутчик принял твои извинения за грубость.")
	if duel != Duel.NONE:
		lines.append("«%s»" % duel_greeting())
	return "\n".join(lines)

func save_state() -> Dictionary:
	return Snapshot.capture(self, FIELDS)

func restore_state(data: Variant) -> bool:
	if not Snapshot.valid(self, data, FIELDS) or not data.ferry in Ferry.values() or not data.duel in Duel.values():
		return false
	if data.visits == 0:
		if data.first_day != 0 or data.last_day != 0 or data.duel != Duel.NONE or not data.ferry in [Ferry.NONE, Ferry.WAITING]:
			return false
	elif data.first_day < 1 or data.visits < 1 or data.visits > data.last_day - data.first_day + 1:
		return false
	Snapshot.apply(self, data, FIELDS)
	return true

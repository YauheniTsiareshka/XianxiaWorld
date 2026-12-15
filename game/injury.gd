extends RefCounted

enum Severity { NONE, LIGHT, HEAVY }
const LIGHT_DAYS := 0.5

var severity := Severity.NONE
var days_left := 0.0

func suffer(level: Severity) -> void:
	if level < severity:
		return
	severity = level
	days_left = LIGHT_DAYS if level == Severity.LIGHT else 0.0

func after_hit(hp: float, maximum: float) -> void:
	if hp <= maximum * 0.30:
		suffer(Severity.HEAVY)
	elif hp <= maximum * 0.70:
		suffer(Severity.LIGHT)

func advance(days: float) -> bool:
	if severity != Severity.LIGHT:
		return false
	days_left -= days
	if days_left > 0.000000001:
		return false
	heal()
	return true

func heal() -> void:
	severity = Severity.NONE
	days_left = 0.0

func capacity_multiplier() -> float:
	match severity:
		Severity.LIGHT: return 0.75
		Severity.HEAVY: return 0.45
	return 1.0

func description() -> String:
	match severity:
		Severity.LIGHT: return "Лёгкая травма · ещё %d ч %02d мин" % [floori(ceili(days_left * 1440.0) / 60.0), ceili(days_left * 1440.0) % 60]
		Severity.HEAVY: return "Тяжёлая травма · нужна пилюля или алхимик"
	return ""

func save_state() -> Dictionary:
	return {"severity": int(severity), "days_left": days_left}

func restore_state(data: Variant) -> bool:
	if not data is Dictionary or not data.get("severity") is int or not data.severity in Severity.values():
		return false
	if not data.get("days_left") is float or not is_finite(data.days_left) or data.days_left < 0.0 or data.days_left > LIGHT_DAYS:
		return false
	if (data.severity == Severity.LIGHT) != (data.days_left > 0.0):
		return false
	severity = data.severity
	days_left = data.days_left
	return true

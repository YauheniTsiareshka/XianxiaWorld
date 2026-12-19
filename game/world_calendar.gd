extends RefCounted

const SEASONS := ["Весна", "Лето", "Осень", "Зима"]
const DAYS_PER_SEASON := 15
const DAYS_PER_YEAR := DAYS_PER_SEASON * 4

# Campaign deadlines always use elapsed days, never a date within the year.
static func date_text(elapsed_days: int) -> String:
	@warning_ignore("integer_division")
	var year := elapsed_days / DAYS_PER_YEAR + 1
	@warning_ignore("integer_division")
	var season := (elapsed_days % DAYS_PER_YEAR) / DAYS_PER_SEASON
	return "Год %d · %s %d/%d" % [year, SEASONS[season], elapsed_days % DAYS_PER_SEASON + 1, DAYS_PER_SEASON]

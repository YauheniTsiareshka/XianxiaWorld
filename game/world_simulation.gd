extends RefCounted

const Terrain = preload("res://terrain_generator.gd")
const Town = preload("res://region17_town.gd")
const TownResident = preload("res://town_resident.gd")
const Cultivation = preload("res://cultivation_state.gd")
const HeroAbilities = preload("res://hero_abilities.gd")
const SECONDS_PER_DAY := 60.0

var seed := ""
var terrain: Terrain
var town: Town
var residents: Array[TownResident] = []
var elapsed := 20.0
var hero := Cultivation.new()
var abilities := HeroAbilities.new()
var hero_point := Vector2(Town.SPAWN)
var hero_meditating := false
var meditation_ability := -1
var hero_greeted := false
var hero_notice := ""
var scrolls := PackedInt32Array([0, 0, 0])
var rng := RandomNumberGenerator.new()

func load_map(world: Dictionary) -> void:
	terrain = Terrain.new(world)
	town = Town.from_world(world, terrain) as Town
	if seed == world.seed:
		return
	seed = world.seed
	rng.seed = int(seed)
	elapsed = 20.0
	hero = Cultivation.new()
	abilities = HeroAbilities.new()
	hero_point = Vector2(Town.SPAWN)
	hero_meditating = false
	meditation_ability = -1
	hero_greeted = false
	hero_notice = ""
	scrolls = PackedInt32Array([0, 0, 0])
	residents = []
	if town != null:
		residents.assign(TownResident.populate())

func advance(delta: float, talking_to: TownResident = null) -> void:
	elapsed += delta
	var hour := fposmod(elapsed, SECONDS_PER_DAY) * 24.0 / SECONDS_PER_DAY
	var days := delta / SECONDS_PER_DAY
	var day := int(elapsed / SECONDS_PER_DAY)
	var ability_notice := abilities.advance(delta, hero, hero_point, has_training_target())
	if abilities.hit_hero:
		stop_hero_meditation("")
	if not ability_notice.is_empty():
		hero_notice = ability_notice
	if hero_meditating:
		if meditation_ability >= 0:
			hero.practice_ability(meditation_ability, days, 1.0)
		else:
			hero.practice(days, 1.0)
	for resident in residents:
		if resident == talking_to:
			resident.meditating = false
			continue
		resident.advance(delta, hour, days, day)
		if resident.home_room >= 0 and not resident.route.is_empty():
			resident.room = town.building_at(resident.point, 0.0)

func clock_text() -> String:
	var day := int(elapsed / SECONDS_PER_DAY) + 1
	var minutes := int(fposmod(elapsed, SECONDS_PER_DAY) * 1440.0 / SECONDS_PER_DAY)
	@warning_ignore("integer_division")
	return "День %d · %02d:%02d" % [day, minutes / 60, minutes % 60]

func toggle_hero_meditation() -> void:
	cancel_cast("")
	hero_meditating = not hero_meditating
	meditation_ability = -1
	hero_notice = ""

func meditate_on_ability(id: int) -> void:
	if not hero.knows_ability(id) or hero.hp <= 0.0:
		return
	cancel_cast("")
	hero_meditating = not (hero_meditating and meditation_ability == id)
	meditation_ability = id if hero_meditating else -1
	hero_notice = ""

func stop_hero_meditation(reason: String) -> void:
	if hero_meditating:
		hero_meditating = false
		meditation_ability = -1
		hero_notice = reason

func meditation_label() -> String:
	if hero_meditating and meditation_ability >= 0:
		return "Практика: " + Cultivation.ability_definition(meditation_ability).name
	return "Медитация"

func has_training_target() -> bool:
	return town != null and town.building_at(hero_point, 0.0) == -1

func cast_requirement(id: int) -> String:
	if abilities.casting >= 0:
		return "Умение уже готовится."
	return abilities.cast_requirement(hero, id, hero_point, has_training_target())

func begin_ability(id: int) -> bool:
	var reason := abilities.begin(hero, id, hero_point, has_training_target())
	if not reason.is_empty():
		hero_notice = reason
		return false
	stop_hero_meditation("")
	hero_notice = ""
	return true

func cancel_cast(reason: String) -> void:
	if abilities.cancel():
		hero_notice = reason

func give_pill() -> void:
	if hero.ready_for_pill() and hero.pills[hero.realm()] == 0:
		hero.pills[hero.realm()] = 1
		hero_notice = "Получена обычная пилюля. Её можно применить при прорыве."

func give_manual(index: int) -> void:
	if hero.manual_levels[index] == 0 and scrolls[index] == 0:
		scrolls[index] = 1
		hero_notice = "Мануал в рюкзаке. Его можно изучить."

func study_scroll(index: int) -> bool:
	if scrolls[index] > 0 and hero.learn_manual(index):
		scrolls[index] -= 1
		hero_notice = "Мануал изучен. Выбери его для медитации."
		return true
	return false

func heal_hero() -> void:
	if hero.injured:
		hero.injured = false
		hero_notice = "Ло Вэнь вылечила травму."

func break_through() -> void:
	if not hero.can_break_through():
		return
	stop_hero_meditation("")
	cancel_cast("")
	var result := hero.attempt_breakthrough(rng.randf(), rng.randf())
	if result == Cultivation.Transition.SUCCEEDED:
		hero_notice = "Прорыв удался. " + hero.title()
	elif hero.injured:
		hero_notice = "Прорыв не удался. Ло Вэнь может помочь с травмой."
	else:
		hero_notice = "Прорыв не удался. Продолжи медитацию, чтобы подготовиться заново."

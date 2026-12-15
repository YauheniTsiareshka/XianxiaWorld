extends PanelContainer

const Cultivation = preload("res://cultivation_state.gd")
const HudStyle = preload("res://hud_dock.gd")
const LEVEL_DETAIL_GAP := 5

var labels: Array[Label] = []
var displayed := PackedStringArray()

func _ready() -> void:
	name = "TargetInspection"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var face := HudStyle.dock_face()
	face.set_content_margin_all(8)
	add_theme_stylebox_override("panel", face)
	var rows := VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override("separation", 2)
	add_child(rows)
	for index in 6:
		var row := Label.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_font_size_override("font_size", 15 if index == 0 else 13)
		row.add_theme_color_override("font_color", Color("e4cda2") if index == 0 else Color("d5e0dc"))
		rows.add_child(row)
		labels.append(row)
	hide()

func present(target: Dictionary, observer_rank: int, cursor: Vector2, bounds: Rect2) -> void:
	var lines := lines_for(target, observer_rank)
	if lines.is_empty():
		hide()
		return
	if displayed != lines:
		displayed = lines
		for index in labels.size():
			labels[index].visible = index < lines.size()
			if labels[index].visible:
				labels[index].text = lines[index]
		size = get_combined_minimum_size()
	show()
	var proposed := cursor + Vector2(15, 17)
	if proposed.x + size.x > bounds.end.x:
		proposed.x = cursor.x - size.x - 12.0
	if proposed.y + size.y > bounds.end.y:
		proposed.y = cursor.y - size.y - 12.0
	position = proposed.clamp(bounds.position, (bounds.end - size).max(bounds.position))

static func lines_for(target: Dictionary, observer_rank: int) -> PackedStringArray:
	var name: String = target.get("label", "")
	if name.is_empty():
		return PackedStringArray()
	var lines := PackedStringArray([name])
	var dead: bool = target.get("type") == "corpse"
	if dead:
		lines.append("Погиб")
	var rank: int = target.get("rank", -1)
	if rank < 0:
		return lines
	if rank == 0:
		lines.append("Не культивирует")
		if not dead:
			append_resources(lines, target, true)
		return lines
	if observer_rank < 1:
		return lines
	var target_realm := Cultivation.realm_of(rank)
	var realm_gap := target_realm - Cultivation.realm_of(observer_rank)
	if realm_gap >= 2:
		return lines
	if realm_gap == 1:
		lines.append(Cultivation.STAGES[target_realm])
		return lines
	if rank - observer_rank > LEVEL_DETAIL_GAP:
		var technique: String = target.get("technique", "")
		lines.append(technique if not technique.is_empty() else Cultivation.STAGES[target_realm])
		return lines
	lines.append(Cultivation.rank_title(rank))
	if not dead:
		append_resources(lines, target, rank <= observer_rank)
	return lines

static func append_resources(lines: PackedStringArray, target: Dictionary, exact: bool) -> void:
	var max_hp: float = target.get("max_hp", 0.0)
	if max_hp > 0.0:
		lines.append("Здоровье  " + resource_text(target.hp, max_hp, exact))
	var max_qi: float = target.get("max_qi", 0.0)
	if max_qi > 0.0:
		lines.append("Ци  " + resource_text(target.qi, max_qi, exact))
	if target.has("injury"):
		lines.append(target.injury)
	if target.has("escort"):
		lines.append("Охрана · " + target.escort)

static func resource_text(current: float, maximum: float, exact: bool) -> String:
	return "%.0f / %.0f" % [current, maximum] if exact else "%d%%" % roundi(clampf(current / maximum, 0.0, 1.0) * 100.0)

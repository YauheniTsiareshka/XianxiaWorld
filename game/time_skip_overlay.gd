extends Control

const FADE_SECONDS := 0.30
const BACKGROUND := Color("0d1315")
const LIGHT := Color("eee5ce")
const DARK := Color("233639")
const PROGRESS_FOOTER := 64.0

var darkness := 0.0
var revealing := false
var progress_box := VBoxContainer.new()
var progress_caption := Label.new()
var progress_bar := ProgressBar.new()

func _ready() -> void:
	name = "TimeSkipOverlay"
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(queue_redraw)
	progress_box.name = "SkipProgress"
	progress_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	progress_box.add_theme_constant_override("separation", 6)
	add_child(progress_box)
	progress_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	progress_box.offset_left = -180.0
	progress_box.offset_right = 180.0
	progress_box.offset_top = -56.0
	progress_box.offset_bottom = -18.0
	progress_caption.name = "Caption"
	progress_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	progress_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	progress_caption.add_theme_color_override("font_color", LIGHT)
	progress_box.add_child(progress_caption)
	progress_bar.name = "Bar"
	progress_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	progress_bar.show_percentage = false
	progress_bar.step = 0.0
	progress_bar.custom_minimum_size.y = 8.0
	progress_bar.add_theme_stylebox_override("background", meter_style(DARK))
	progress_bar.add_theme_stylebox_override("fill", meter_style(LIGHT))
	progress_box.add_child(progress_bar)
	hide()

func cover(planned_minutes: float) -> void:
	darkness = 0.0
	revealing = false
	progress_box.modulate.a = 0.0
	progress_bar.max_value = planned_minutes
	update_progress(0.0)
	show()
	queue_redraw()

func update_progress(simulated_minutes: float) -> void:
	progress_bar.value = simulated_minutes
	progress_caption.text = "%s / %s" % [
		game_duration(floori(progress_bar.value + 0.000001)),
		game_duration(roundi(progress_bar.max_value)),
	]

static func game_duration(total_minutes: int) -> String:
	@warning_ignore_start("integer_division")
	var days := total_minutes / 1440
	var hours := (total_minutes % 1440) / 60
	@warning_ignore_restore("integer_division")
	var minutes := total_minutes % 60
	if days == 0:
		return "%d ч %02d мин" % [hours, minutes]
	if hours == 0 and minutes == 0:
		return "%d д" % days
	return "%d д %02d ч %02d мин" % [days, hours, minutes]

static func meter_style(tint: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = tint
	style.set_corner_radius_all(4)
	return style

func reveal() -> void:
	revealing = true

func advance_fade(delta: float) -> void:
	darkness = move_toward(darkness, 0.0 if revealing else 1.0, delta / FADE_SECONDS)
	progress_box.modulate.a = smoothstep(0.0, 1.0, darkness)
	if revealing and darkness == 0.0:
		hide()
	queue_redraw()

func _draw() -> void:
	var opacity := smoothstep(0.0, 1.0, darkness)
	draw_rect(Rect2(Vector2.ZERO, size), Color(BACKGROUND, opacity))
	var symbol_area := Vector2(size.x, maxf(0.0, size.y - PROGRESS_FOOTER))
	var center := symbol_area * 0.5
	var radius := minf(symbol_area.x, symbol_area.y) * 0.43
	var half := radius * 0.5
	var light := Color(LIGHT, opacity)
	var dark := Color(DARK, opacity)
	draw_circle(center, radius, dark, true, -1.0, true)
	var left := PackedVector2Array()
	for index in 65:
		left.append(center + Vector2.from_angle(-PI * 0.5 - PI * index / 64.0) * radius)
	draw_colored_polygon(left, light)
	var top := center - Vector2(0, half)
	var bottom := center + Vector2(0, half)
	draw_circle(top, half, dark, true, -1.0, true)
	draw_circle(bottom, half, light, true, -1.0, true)
	draw_circle(top, radius * 0.105, light, true, -1.0, true)
	draw_circle(bottom, radius * 0.105, dark, true, -1.0, true)

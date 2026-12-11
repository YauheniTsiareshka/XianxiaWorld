extends PanelContainer

const WindowLayout = preload("res://window_layout.gd")

var header := HBoxContainer.new()
var title_label := Label.new()
var body := VBoxContainer.new()
var layout: WindowLayout
var id: StringName
var caption: String
var width: float
var default_offset: Vector2
var workspace := Rect2()
var dragging := false
var drag_origin := Vector2.ZERO
var position_at_press := Vector2.ZERO
var center_in_workspace := false

func _init(key: StringName, title: String, preferred_width: float, offset: Vector2, preferences: WindowLayout) -> void:
	id = key
	caption = title
	width = preferred_width
	default_offset = offset
	layout = preferences

func _ready() -> void:
	hide()
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color("17242cfa")
	frame.border_color = Color("ad946c")
	frame.set_border_width_all(1)
	frame.set_content_margin_all(10)
	frame.set_corner_radius_all(4)
	add_theme_stylebox_override("panel", frame)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 7)
	add_child(content)
	header.mouse_filter = Control.MOUSE_FILTER_STOP
	header.mouse_default_cursor_shape = Control.CURSOR_MOVE
	header.gui_input.connect(drag_header)
	content.add_child(header)
	title_label.text = caption
	title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.add_theme_color_override("font_color", Color("e4cda2"))
	header.add_child(title_label)
	var close := Button.new()
	close.text = "×"
	close.tooltip_text = "Закрыть"
	close.focus_mode = Control.FOCUS_NONE
	close.custom_minimum_size = Vector2(26, 24)
	close.pressed.connect(hide)
	header.add_child(close)
	content.add_child(HSeparator.new())
	body.add_theme_constant_override("separation", 7)
	content.add_child(body)
	minimum_size_changed.connect(fit_to_workspace)
	visibility_changed.connect(stop_hidden_drag)

func open() -> void:
	show()
	fit_to_workspace()
	bring_to_front()

func bring_to_front() -> void:
	get_parent().move_child(self, -1)

func set_workspace(bounds: Rect2) -> void:
	if workspace != bounds:
		workspace = bounds
		fit_to_workspace()

func fit_to_workspace() -> void:
	if not visible or not workspace.has_area():
		return
	size = Vector2(minf(width, workspace.size.x), get_combined_minimum_size().y)
	var preferred := position if dragging else layout.position_for(id, default_position())
	position = clamped_position(preferred)

func default_position() -> Vector2:
	return workspace.get_center() - size * 0.5 if center_in_workspace else workspace.end + default_offset

func clamped_position(point: Vector2) -> Vector2:
	return point.clamp(workspace.position, (workspace.end - size).max(workspace.position))

func drag_header(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			bring_to_front()
			dragging = true
			drag_origin = event.global_position
			position_at_press = position
		elif dragging:
			finish_drag()
		accept_event()
	elif event is InputEventMouseMotion and dragging:
		position = clamped_position(position_at_press + event.global_position - drag_origin)
		accept_event()

func finish_drag() -> void:
	dragging = false
	if position != position_at_press:
		layout.save_position(id, position)

func stop_hidden_drag() -> void:
	if not visible and dragging:
		finish_drag()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and dragging:
		finish_drag()

func _exit_tree() -> void:
	if dragging:
		finish_drag()

extends HBoxContainer

signal pause_requested
signal speed_requested(speed: int)
signal skip_requested

var pause_button := Button.new()
var speed_buttons: Array[Button] = []
var skip_button := Button.new()

func _ready() -> void:
	name = "TimeControls"
	add_theme_constant_override("separation", 3)
	theme = Theme.new()
	theme.set_stylebox(&"normal", &"Button", button_style(Color("192a2e"), Color("486263")))
	theme.set_stylebox(&"hover", &"Button", button_style(Color("2a4143"), Color("748f86")))
	theme.set_stylebox(&"pressed", &"Button", button_style(Color("3a5853"), Color("a6c4ac")))
	theme.set_color(&"font_color", &"Button", Color("e6e9dc"))
	theme.set_color(&"font_pressed_color", &"Button", Color("fff3d4"))
	configure_button(pause_button, "Пауза", true)
	pause_button.tooltip_text = "Пауза / продолжить · Пробел"
	pause_button.pressed.connect(pause_requested.emit)
	for speed in range(1, 4):
		var button := Button.new()
		configure_button(button, "×%d" % speed, true)
		button.custom_minimum_size.x = 34.0
		button.pressed.connect(speed_requested.emit.bind(speed))
		speed_buttons.append(button)
	configure_button(skip_button, "Пропустить сутки", false)
	skip_button.tooltip_text = "Прожить 24 игровых часа. Бой в радиусе 50 м прервёт пропуск."
	skip_button.pressed.connect(skip_requested.emit)

func configure_button(button: Button, caption: String, toggle: bool) -> void:
	button.text = caption
	button.toggle_mode = toggle
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.y = 31.0
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	add_child(button)

func button_style(fill: Color, outline: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = outline
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	style.content_margin_left = 7.0
	style.content_margin_right = 7.0
	style.content_margin_top = 3.0
	style.content_margin_bottom = 3.0
	return style

func refresh(paused: bool, speed: int, can_skip: bool) -> void:
	pause_button.set_pressed_no_signal(paused)
	for index in speed_buttons.size():
		speed_buttons[index].set_pressed_no_signal(not paused and index + 1 == speed)
	skip_button.disabled = not can_skip

extends Control
## Redeem a code for coins. Type the code, then tap REDEEM. Each code works once per profile.
## Emits closed when BACK is pressed; whoever opened it frees it.

signal closed

var _input: LineEdit
var _message: Label
var _coins_label: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = UIKit.BG
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var pad: Vector4 = UIKit.safe_padding()
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", int(pad.x))
	margin.add_theme_constant_override("margin_top", int(pad.y))
	margin.add_theme_constant_override("margin_right", int(pad.z))
	margin.add_theme_constant_override("margin_bottom", int(pad.w))
	add_child(margin)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	margin.add_child(v)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	v.add_child(header)
	var head_text := VBoxContainer.new()
	head_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head_text.add_child(UIKit.eyebrow("Redeem"))
	head_text.add_child(UIKit.label("Enter a code", 34, UIKit.TEXT))
	header.add_child(head_text)
	_coins_label = UIKit.label("", 22, UIKit.ACCENT_HI, HORIZONTAL_ALIGNMENT_RIGHT)
	header.add_child(_coins_label)
	var back := UIKit.button("BACK", "ghost", 52.0, false)
	back.custom_minimum_size = Vector2(150, 52)
	back.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_tap")
		closed.emit()
	)
	header.add_child(back)

	var center := CenterContainer.new()
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(center)

	var card := UIKit.card(24)
	card.custom_minimum_size = Vector2(620, 0)
	center.add_child(card)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 16)
	card.add_child(cv)
	cv.add_child(UIKit.eyebrow("Code"))
	cv.add_child(UIKit.label("Type the code exactly as it was given to you. Upper and lower case both work.", 16, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT, true))

	_input = LineEdit.new()
	_input.placeholder_text = "ENTER CODE"
	_input.max_length = 24
	_input.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_input.custom_minimum_size = Vector2(0, 64)
	_input.add_theme_font_size_override("font_size", 26)
	_input.add_theme_color_override("font_color", UIKit.TEXT)
	_input.add_theme_color_override("font_placeholder_color", UIKit.TEXT_DIM)
	_input.add_theme_stylebox_override("normal", UIKit.box(UIKit.SURFACE_HI, 14, UIKit.EDGE, 1, 14))
	_input.add_theme_stylebox_override("focus", UIKit.box(UIKit.SURFACE_HI, 14, UIKit.ACCENT, 2, 14))
	_input.text_submitted.connect(func(_text: String) -> void:
		_on_redeem()
	)
	cv.add_child(_input)

	var go := UIKit.button("REDEEM", "primary", 64.0)
	go.pressed.connect(_on_redeem)
	cv.add_child(go)

	_message = UIKit.label("", 16, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT, true)
	cv.add_child(_message)

	_refresh()


func _refresh() -> void:
	_coins_label.text = "%d COINS" % GameManager.coins


func _on_redeem() -> void:
	AudioManager.play_sfx("ui_tap")
	var result: Dictionary = GameManager.redeem_code(_input.text)
	var ok: bool = bool(result["ok"])
	_set_message(String(result["message"]), not ok)
	if ok:
		_input.text = ""
	_refresh()


func _set_message(text: String, is_error: bool) -> void:
	_message.text = text
	var col: Color = UIKit.DANGER if is_error else UIKit.GOOD
	_message.add_theme_color_override("font_color", col)

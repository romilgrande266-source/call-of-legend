extends Control
## Log in or register. It opens over the online lobby the first time a player tries to join a match while logged out.
## It emits finished(true) once the player is logged in, and finished(false) when the player backs out. The lobby then
## carries on with the match the player asked for, or drops it.

signal finished(ok: bool)

var _name_edit: LineEdit
var _pass_edit: LineEdit
var _status: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	UIKit.overlay(self, Color(0.0, 0.0, 0.0, 0.72))
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var card := UIKit.card(24)
	card.custom_minimum_size = Vector2(560, 0)
	center.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	card.add_child(v)
	v.add_child(UIKit.eyebrow("Online play"))
	v.add_child(UIKit.label("Log in to join a match. New here? Register once. Your profile is saved on the server, so reinstalls keep it.",
			15, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT, true))
	_name_edit = LineEdit.new()
	_name_edit.text = GameManager.profile_name
	_name_edit.max_length = GameManager.PROFILE_NAME_MAX
	_name_edit.placeholder_text = "Name (3 to 14 characters)"
	_name_edit.custom_minimum_size = Vector2(0, 56)
	v.add_child(_name_edit)
	_pass_edit = LineEdit.new()
	_pass_edit.secret = true
	_pass_edit.placeholder_text = "Password (at least 6 characters)"
	_pass_edit.custom_minimum_size = Vector2(0, 56)
	v.add_child(_pass_edit)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	var reg := UIKit.button("REGISTER", "secondary", 56.0)
	reg.pressed.connect(_on_register)
	row.add_child(reg)
	var login := UIKit.button("LOG IN", "primary", 56.0)
	login.pressed.connect(_on_login)
	row.add_child(login)
	_status = UIKit.label("", 14, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT, true)
	v.add_child(_status)
	var back := UIKit.button("NOT NOW", "ghost", 48.0)
	back.pressed.connect(_on_back)
	v.add_child(back)
	Account.op_finished.connect(_on_op_finished)


func _on_register() -> void:
	AudioManager.play_sfx("ui_tap")
	_status.text = "Creating the account..."
	Account.register(_name_edit.text, _pass_edit.text)


func _on_login() -> void:
	AudioManager.play_sfx("ui_tap")
	_status.text = "Logging in..."
	Account.login(_name_edit.text, _pass_edit.text)


func _on_back() -> void:
	AudioManager.play_sfx("ui_tap")
	_finish(false)


func _on_op_finished(ok: bool, text: String) -> void:
	_status.text = text
	if ok and Account.logged_in():
		_finish(true)


func _finish(ok: bool) -> void:
	if Account.op_finished.is_connected(_on_op_finished):
		Account.op_finished.disconnect(_on_op_finished)
	finished.emit(ok)
	queue_free()

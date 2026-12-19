extends HBoxContainer
## One line in the online lobby. Logged out: a LOG IN button that opens the log in or register screen over the lobby.
## Logged in: who is logged in, and a LOG OUT button. Nothing here blocks the lobby.

signal login_requested

var _who: Label
var _button: Button


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_who = UIKit.label("", 14, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT, true)
	_who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_who)
	_button = UIKit.button("", "ghost", 44.0, false)
	_button.custom_minimum_size = Vector2(150, 44)
	_button.pressed.connect(_on_pressed)
	add_child(_button)
	Account.changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	if Account.logged_in():
		_who.text = "Logged in as %s (%s). Your profile is saved on the server." % [Account.username, Account.role_label()]
		_button.text = "LOG OUT"
	else:
		_who.text = "Not logged in. You log in or register when you join a match."
		_button.text = "LOG IN"


func _on_pressed() -> void:
	AudioManager.play_sfx("ui_tap")
	if Account.logged_in():
		Account.logout()
	else:
		login_requested.emit()

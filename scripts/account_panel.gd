extends VBoxContainer
## The account box on the online lobby: register a new account, or log in to one, with a name and a password.
## While logged in, the profile is saved on the server. Logging in replaces this phone's profile with the saved one.

var _who: Label
var _name_edit: LineEdit
var _pass_edit: LineEdit
var _login_row: HBoxContainer
var _logout_btn: Button
var _status: Label


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(UIKit.eyebrow("Account"))
	_who = UIKit.label("", 15, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT, true)
	add_child(_who)
	_name_edit = LineEdit.new()
	_name_edit.text = GameManager.profile_name
	_name_edit.max_length = GameManager.PROFILE_NAME_MAX
	_name_edit.placeholder_text = "Account name (3 to 14 characters)"
	_name_edit.custom_minimum_size = Vector2(0, 56)
	add_child(_name_edit)
	_pass_edit = LineEdit.new()
	_pass_edit.secret = true
	_pass_edit.placeholder_text = "Password (at least 6 characters)"
	_pass_edit.custom_minimum_size = Vector2(0, 56)
	add_child(_pass_edit)
	_login_row = HBoxContainer.new()
	_login_row.add_theme_constant_override("separation", 12)
	add_child(_login_row)
	var reg := UIKit.button("REGISTER", "secondary", 52.0)
	reg.pressed.connect(_on_register)
	_login_row.add_child(reg)
	var login := UIKit.button("LOG IN", "primary", 52.0)
	login.pressed.connect(_on_login)
	_login_row.add_child(login)
	_logout_btn = UIKit.button("LOG OUT", "ghost", 48.0)
	_logout_btn.pressed.connect(_on_logout)
	add_child(_logout_btn)
	_status = UIKit.label("", 13, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT, true)
	add_child(_status)
	Account.changed.connect(_refresh)
	Account.op_finished.connect(_on_op_finished)
	_refresh()


func _refresh() -> void:
	var on: bool = Account.logged_in()
	if on:
		_who.text = "Logged in as %s. Your profile is saved on the server." % Account.username
	else:
		_who.text = "Not logged in. Logging in replaces this phone's profile with the saved one."
	_name_edit.visible = not on
	_pass_edit.visible = not on
	_login_row.visible = not on
	_logout_btn.visible = on


func _on_register() -> void:
	AudioManager.play_sfx("ui_tap")
	_status.text = "Creating the account..."
	Account.register(_name_edit.text, _pass_edit.text)


func _on_login() -> void:
	AudioManager.play_sfx("ui_tap")
	_status.text = "Logging in..."
	Account.login(_name_edit.text, _pass_edit.text)


func _on_logout() -> void:
	AudioManager.play_sfx("ui_tap")
	Account.logout()


func _on_op_finished(ok: bool, text: String) -> void:
	_status.text = text
	if ok:
		_pass_edit.text = ""

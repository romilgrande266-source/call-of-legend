extends HBoxContainer
## One line in the online lobby: who is logged in, and a LOG OUT button. Registering and logging in happen on the
## online gate screen, before the lobby opens.

var _who: Label


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_who = UIKit.label("Logged in as %s. Your profile is saved on the server." % Account.username, 14,
			UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT, true)
	_who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_who)
	var out := UIKit.button("LOG OUT", "ghost", 44.0, false)
	out.pressed.connect(_on_logout)
	add_child(out)


func _on_logout() -> void:
	AudioManager.play_sfx("ui_tap")
	Account.logout()
	get_tree().change_scene_to_file("res://scenes/online_lobby.tscn")

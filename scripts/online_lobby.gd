extends Control
## Online lobby. Anyone can open it. The first time a player tries to join a match (queue, make a room, or join a
## room), the log in or register screen opens over it, then the match carries on. Friends are saved on this phone by
## name, and an invite sends a friend the room code. Private rooms are not ranked.

const FRIENDS_PATH: String = "user://online_friends.cfg"

var _status: Label
var _queue_label: Label
var _address_edit: LineEdit
var _name_edit: LineEdit
var _find_1v1: Button
var _find_ffa: Button
var _cancel_btn: Button
var _mode_btn: Button
var _values: Dictionary = {}
var _code_edit: LineEdit
var _room_card: Control
var _room_text: Label
var _room_start: Button
var _friend_edit: LineEdit
var _friend_list: VBoxContainer
var _invite_row: HBoxContainer
var _invite_text: Label
var _invite_code: String = ""
var _friends: Array = []
var _mode: int = 0
var _minutes: int = 5
var _kills: int = 5
var _chat_text: Label
var _chat_edit: LineEdit
var _chat_lines: Array = []
var _request_box: VBoxContainer
var _gate: Control = null
var _pending: Callable = Callable()


func _ready() -> void:
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    var backdrop := Control.new()
    backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
    backdrop.draw.connect(UIKit.draw_backdrop.bind(backdrop))
    backdrop.resized.connect(backdrop.queue_redraw)
    add_child(backdrop)

    var pad: Vector4 = UIKit.safe_padding()
    var margin := MarginContainer.new()
    margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    margin.add_theme_constant_override("margin_left", int(pad.x) + 16)
    margin.add_theme_constant_override("margin_top", int(pad.y))
    margin.add_theme_constant_override("margin_right", int(pad.z))
    margin.add_theme_constant_override("margin_bottom", int(pad.w))
    add_child(margin)

    var scroll := ScrollContainer.new()
    scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    margin.add_child(scroll)
    var v := VBoxContainer.new()
    v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    v.add_theme_constant_override("separation", 16)
    scroll.add_child(v)

    var head := HBoxContainer.new()
    var head_text := VBoxContainer.new()
    head_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    head_text.add_child(UIKit.eyebrow("Multiplayer  ·  Online"))
    head_text.add_child(UIKit.label("Online Match", 34, UIKit.TEXT))
    head.add_child(head_text)
    var back := UIKit.button("BACK", "ghost", 52.0, false)
    back.custom_minimum_size = Vector2(150, 52)
    back.pressed.connect(_on_back)
    head.add_child(back)
    v.add_child(head)

    _status = UIKit.label("Pick a mode to find a match, or make a private room.", 16, UIKit.ACCENT, HORIZONTAL_ALIGNMENT_LEFT, true)
    v.add_child(_status)

    v.add_child(_build_account_card())

    var cols := HBoxContainer.new()
    cols.add_theme_constant_override("separation", 16)
    v.add_child(cols)
    cols.add_child(_build_find_card())
    cols.add_child(_build_private_card())

    _room_card = _build_room_card()
    v.add_child(_room_card)
    v.add_child(_build_friends_card())
    v.add_child(_build_advanced())

    LanNet.status_changed.connect(_on_status)
    Account.changed.connect(_sync_name_field)
    LanNet.queue_changed.connect(_on_queue)
    LanNet.private_changed.connect(_on_private)
    LanNet.lobby_notice.connect(_on_notice)
    LanNet.invite_received.connect(_on_invite)
    LanNet.chat_received.connect(_on_chat)
    LanNet.friend_request_received.connect(_on_request)
    LanNet.friend_accepted.connect(_on_friend_accepted)
    tree_exiting.connect(_on_exit)
    _load_friends()
    _rebuild_friends()
    for nm in LanNet.pending_requests:
        _on_request(String(nm))
    _refresh()


func _build_server_card() -> Control:
    var card := UIKit.card(18)
    card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    var v := VBoxContainer.new()
    v.add_theme_constant_override("separation", 12)
    card.add_child(v)
    v.add_child(UIKit.eyebrow("Server address"))
    _address_edit = LineEdit.new()
    _address_edit.placeholder_text = "wss://your-service.onrender.com"
    _address_edit.text = OnlineConfig.SERVER_ADDRESS
    _address_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _address_edit.custom_minimum_size = Vector2(0, 56)
    v.add_child(_address_edit)
    v.add_child(UIKit.label("Render: wss://NAME.onrender.com  ·  Own server: ws://IP:%d" % OnlineConfig.SERVER_PORT, 13, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT, true))
    v.add_child(UIKit.eyebrow("Your name"))
    _name_edit = LineEdit.new()
    _name_edit.text = GameManager.profile_name
    _name_edit.max_length = GameManager.PROFILE_NAME_MAX
    _name_edit.placeholder_text = "Friends find you by this name"
    _name_edit.custom_minimum_size = Vector2(0, 56)
    v.add_child(_name_edit)
    var save := UIKit.button("SAVE NAME", "secondary", 52.0)
    save.pressed.connect(_on_save_name)
    v.add_child(save)
    return card


func _build_account_card() -> Control:
    var card := UIKit.card(18)
    card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    var panel = load("res://scripts/account_panel.gd").new()
    panel.login_requested.connect(func() -> void: _open_gate(Callable()))
    card.add_child(panel)
    return card


func _sync_name_field() -> void:
    if is_instance_valid(_name_edit):
        _name_edit.text = GameManager.profile_name


func _build_find_card() -> Control:
    var card := UIKit.card(18)
    card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    var v := VBoxContainer.new()
    v.add_theme_constant_override("separation", 12)
    card.add_child(v)
    v.add_child(UIKit.eyebrow("Find a match"))
    _find_1v1 = UIKit.button("1V1  ·  FIRST TO %d KILLS" % int(LanNet.ONLINE_RULES[0]["kills"]), "primary", 60.0)
    _find_1v1.pressed.connect(_on_find.bind(0))
    v.add_child(_find_1v1)
    _find_ffa = UIKit.button("FREE FOR ALL  ·  UP TO %d PLAYERS" % int(LanNet.ONLINE_RULES[1]["max"]), "secondary", 60.0)
    _find_ffa.pressed.connect(_on_find.bind(1))
    v.add_child(_find_ffa)
    _queue_label = UIKit.label("", 18, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
    v.add_child(_queue_label)
    _cancel_btn = UIKit.button("CANCEL SEARCH", "ghost", 52.0)
    _cancel_btn.pressed.connect(_on_cancel)
    v.add_child(_cancel_btn)
    return card


## One card for private rooms: make one with the default settings, or join one with a code. The settings are folded
## away until a player opens them.
func _build_private_card() -> Control:
    var card := UIKit.card(18)
    card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    var v := VBoxContainer.new()
    v.add_theme_constant_override("separation", 12)
    card.add_child(v)
    v.add_child(UIKit.eyebrow("Private room"))
    var create := UIKit.button("CREATE ROOM", "secondary", 56.0)
    create.pressed.connect(_on_create_room)
    v.add_child(create)

    var settings := VBoxContainer.new()
    settings.add_theme_constant_override("separation", 10)
    settings.visible = false
    _mode_btn = UIKit.button("", "secondary", 52.0)
    _mode_btn.pressed.connect(_on_cycle_mode)
    settings.add_child(_mode_btn)
    settings.add_child(UIKit.label("Time limit", 13, UIKit.TEXT_DIM))
    settings.add_child(_stepper("minutes"))
    settings.add_child(UIKit.label("Kill target", 13, UIKit.TEXT_DIM))
    settings.add_child(_stepper("kills"))
    v.add_child(_toggle("ROOM SETTINGS", settings))
    v.add_child(settings)

    v.add_child(UIKit.divider())
    v.add_child(UIKit.eyebrow("Join with a code"))
    var row := HBoxContainer.new()
    row.add_theme_constant_override("separation", 10)
    _code_edit = LineEdit.new()
    _code_edit.placeholder_text = "4-digit code"
    _code_edit.max_length = 4
    _code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _code_edit.custom_minimum_size = Vector2(0, 56)
    row.add_child(_code_edit)
    var join := UIKit.button("JOIN", "secondary", 56.0, false)
    join.custom_minimum_size = Vector2(120, 56)
    join.pressed.connect(_on_join_room)
    row.add_child(join)
    v.add_child(row)
    v.add_child(UIKit.label("Private rooms are not ranked. Kill target 0 means no kill limit, so the time decides.", 13, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT, true))
    return card


func _stepper(which: String) -> HBoxContainer:
    var row := HBoxContainer.new()
    row.add_theme_constant_override("separation", 10)
    var minus := UIKit.button("-", "ghost", 52.0)
    minus.custom_minimum_size = Vector2(64, 52)
    minus.pressed.connect(_on_step.bind(which, -1))
    row.add_child(minus)
    var value := UIKit.label("", 18, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
    value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    row.add_child(value)
    _values[which] = value
    var plus := UIKit.button("+", "ghost", 52.0)
    plus.custom_minimum_size = Vector2(64, 52)
    plus.pressed.connect(_on_step.bind(which, 1))
    row.add_child(plus)
    return row


## The server address and the player name, folded away: most players never need them.
func _build_advanced() -> Control:
    var v := VBoxContainer.new()
    v.add_theme_constant_override("separation", 12)
    var body := VBoxContainer.new()
    body.visible = false
    body.add_child(_build_server_card())
    v.add_child(_toggle("SERVER & NAME", body))
    v.add_child(body)
    return v


## A button that shows or hides a block below it.
func _toggle(text: String, body: Control) -> Button:
    var b := UIKit.button(text, "ghost", 48.0)
    b.pressed.connect(func() -> void: body.visible = not body.visible)
    return b


func _build_room_card() -> Control:
    var card := UIKit.card(18)
    card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    var v := VBoxContainer.new()
    v.add_theme_constant_override("separation", 12)
    card.add_child(v)
    v.add_child(UIKit.eyebrow("Your room"))
    _room_text = UIKit.label("", 16, UIKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, true)
    v.add_child(_room_text)
    _room_start = UIKit.button("START MATCH", "primary", 60.0)
    _room_start.pressed.connect(_on_room_start)
    v.add_child(_room_start)
    var leave := UIKit.button("LEAVE ROOM", "ghost", 52.0)
    leave.pressed.connect(_on_room_leave)
    v.add_child(leave)
    v.add_child(UIKit.eyebrow("Room chat"))
    _chat_text = UIKit.label("", 14, UIKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, true)
    v.add_child(_chat_text)
    var chat_row := HBoxContainer.new()
    chat_row.add_theme_constant_override("separation", 10)
    _chat_edit = LineEdit.new()
    _chat_edit.placeholder_text = "Type a message"
    _chat_edit.max_length = 120
    _chat_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _chat_edit.custom_minimum_size = Vector2(0, 52)
    _chat_edit.text_submitted.connect(_on_chat_send.unbind(1))
    chat_row.add_child(_chat_edit)
    var send := UIKit.button("SEND", "secondary", 52.0, false)
    send.custom_minimum_size = Vector2(120, 52)
    send.pressed.connect(_on_chat_send)
    chat_row.add_child(send)
    v.add_child(chat_row)
    return card


func _build_friends_card() -> Control:
    var card := UIKit.card(18)
    card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    var v := VBoxContainer.new()
    v.add_theme_constant_override("separation", 12)
    card.add_child(v)
    v.add_child(UIKit.eyebrow("Friends"))
    v.add_child(UIKit.label("Add a friend by name. Friends are saved on this phone. Invite a friend who is online to your room.", 13, UIKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT, true))
    var add_row := HBoxContainer.new()
    add_row.add_theme_constant_override("separation", 10)
    _friend_edit = LineEdit.new()
    _friend_edit.placeholder_text = "Friend's name"
    _friend_edit.max_length = GameManager.PROFILE_NAME_MAX
    _friend_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _friend_edit.custom_minimum_size = Vector2(0, 56)
    add_row.add_child(_friend_edit)
    var add := UIKit.button("ADD", "secondary", 56.0, false)
    add.custom_minimum_size = Vector2(120, 56)
    add.pressed.connect(_on_add_friend)
    add_row.add_child(add)
    v.add_child(add_row)
    _invite_row = HBoxContainer.new()
    _invite_row.add_theme_constant_override("separation", 10)
    _invite_row.visible = false
    _invite_text = UIKit.label("", 15, UIKit.ACCENT, HORIZONTAL_ALIGNMENT_LEFT, true)
    _invite_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _invite_row.add_child(_invite_text)
    var accept := UIKit.button("JOIN", "primary", 48.0, false)
    accept.custom_minimum_size = Vector2(120, 48)
    accept.pressed.connect(_on_accept_invite)
    _invite_row.add_child(accept)
    v.add_child(_invite_row)
    _request_box = VBoxContainer.new()
    _request_box.add_theme_constant_override("separation", 8)
    v.add_child(_request_box)
    _friend_list = VBoxContainer.new()
    _friend_list.add_theme_constant_override("separation", 8)
    v.add_child(_friend_list)
    return card


## Runs action now when someone is logged in. When nobody is, the log in or register screen opens over the lobby, and
## action runs once the player has logged in. Backing out of that screen drops the action.
func _require_login(action: Callable) -> void:
    if Account.logged_in():
        action.call()
        return
    _open_gate(action)


func _open_gate(action: Callable) -> void:
    if is_instance_valid(_gate):
        return
    _pending = action
    _gate = load("res://scripts/online_gate.gd").new()
    _gate.connect("finished", _on_gate_finished)
    add_child(_gate)


func _on_gate_finished(ok: bool) -> void:
    _gate = null
    var action: Callable = _pending
    _pending = Callable()
    if ok:
        _status.text = "Logged in as %s." % Account.username
        if action.is_valid():
            action.call()
    _refresh()


func _on_find(mode: int) -> void:
    AudioManager.play_sfx("ui_tap")
    _require_login(func() -> void:
        LanNet.find_online_match(mode, _address_edit.text)
        _refresh()
    )


func _on_cancel() -> void:
    AudioManager.play_sfx("ui_tap")
    LanNet.cancel_online_search()
    _refresh()


func _on_back() -> void:
    AudioManager.play_sfx("ui_tap")
    LanNet.leave_online()
    get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


func _on_save_name() -> void:
    AudioManager.play_sfx("ui_tap")
    if Account.logged_in():
        _name_edit.text = GameManager.profile_name
        _status.text = "Your name is your account name: %s" % Account.username
        return
    LanNet.set_online_name(_name_edit.text)
    _name_edit.text = GameManager.profile_name
    _status.text = "Name saved as %s." % LanNet.my_name()


func _on_step(which: String, dir: int) -> void:
    AudioManager.play_sfx("ui_tap")
    if which == "minutes":
        _minutes = clampi(_minutes + dir, LanNet.CUSTOM_MINUTES_MIN, LanNet.CUSTOM_MINUTES_MAX)
    else:
        _kills = clampi(_kills + dir, 0, LanNet.CUSTOM_KILLS_MAX)
    _refresh_custom()


func _on_cycle_mode() -> void:
    AudioManager.play_sfx("ui_tap")
    _mode = 1 - _mode
    _refresh_custom()


func _on_create_room() -> void:
    AudioManager.play_sfx("ui_tap")
    _require_login(func() -> void:
        LanNet.create_private_room(_address_edit.text, _mode, _minutes, _kills)
        _status.text = "Making a room..."
    )


func _on_join_room() -> void:
    AudioManager.play_sfx("ui_tap")
    var code: String = _code_edit.text.strip_edges()
    if code.length() != 4:
        _status.text = "Type the 4-digit room code."
        return
    _require_login(func() -> void:
        LanNet.join_private_room(_address_edit.text, code)
        _status.text = "Joining room %s..." % code
    )


func _on_room_start() -> void:
    AudioManager.play_sfx("ui_tap")
    LanNet.start_private_room()


func _on_room_leave() -> void:
    AudioManager.play_sfx("ui_tap")
    LanNet.leave_private_room()


func _on_add_friend() -> void:
    var nm: String = _friend_edit.text.strip_edges()
    if nm == "" or nm.to_lower() == LanNet.my_name().to_lower() or _has_friend(nm):
        return
    AudioManager.play_sfx("ui_tap")
    LanNet.send_friend_request(nm)
    _friend_edit.text = ""


func _on_remove_friend(nm: String) -> void:
    AudioManager.play_sfx("ui_tap")
    var kept: Array = []
    for f in _friends:
        if String(f).to_lower() != nm.to_lower():
            kept.append(f)
    _friends = kept
    _save_friends()
    _rebuild_friends()


func _on_invite_friend(nm: String) -> void:
    AudioManager.play_sfx("ui_tap")
    if LanNet.private_room.is_empty():
        _status.text = "Make a room or join one first, then invite your friend."
        return
    LanNet.invite_friend(nm)


func _on_invite(from_name: String, code: String) -> void:
    _invite_code = code
    _invite_text.text = "%s invited you to room %s." % [from_name, code]
    _invite_row.visible = true


func _on_accept_invite() -> void:
    AudioManager.play_sfx("ui_tap")
    var code: String = _invite_code
    _require_login(func() -> void:
        _invite_row.visible = false
        LanNet.join_private_room(_address_edit.text, code)
    )


func _has_friend(nm: String) -> bool:
    for f in _friends:
        if String(f).to_lower() == nm.to_lower():
            return true
    return false


func _rebuild_friends() -> void:
    for child in _friend_list.get_children():
        child.queue_free()
    for f in _friends:
        var row := HBoxContainer.new()
        row.add_theme_constant_override("separation", 8)
        var nm := UIKit.label(String(f), 17, UIKit.TEXT)
        nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        row.add_child(nm)
        var inv := UIKit.button("INVITE", "secondary", 48.0, false)
        inv.custom_minimum_size = Vector2(120, 48)
        inv.pressed.connect(_on_invite_friend.bind(String(f)))
        row.add_child(inv)
        var rm := UIKit.button("X", "ghost", 48.0, false)
        rm.custom_minimum_size = Vector2(64, 48)
        rm.pressed.connect(_on_remove_friend.bind(String(f)))
        row.add_child(rm)
        _friend_list.add_child(row)


func _load_friends() -> void:
    var cfg := ConfigFile.new()
    if cfg.load(FRIENDS_PATH) == OK:
        _friends = cfg.get_value("friends", "names", [])


func _save_friends() -> void:
    var cfg := ConfigFile.new()
    cfg.set_value("friends", "names", _friends)
    cfg.save(FRIENDS_PATH)


func _on_status(text: String) -> void:
    _status.text = text
    _refresh()


func _on_notice(text: String) -> void:
    _status.text = text


func _on_queue(count: int, need: int) -> void:
    _queue_label.text = ("SEARCHING  ·  %d / %d PLAYERS" % [count, need]) if count > 0 else ""
    _refresh()


func _on_private(_state: Dictionary) -> void:
    _refresh()


func _refresh() -> void:
    var searching: bool = LanNet.searching()
    _find_1v1.disabled = searching
    _find_ffa.disabled = searching
    _cancel_btn.visible = searching
    _address_edit.editable = not searching
    _refresh_custom()
    _refresh_room()


func _refresh_custom() -> void:
    _mode_btn.text = "MODE:  1V1 (2 PLAYERS)" if _mode == 0 else "MODE:  FREE FOR ALL (UP TO 6)"
    _values["minutes"].text = "%d MIN" % _minutes
    _values["kills"].text = ("%d KILLS" % _kills) if _kills > 0 else "NO KILL LIMIT"


func _refresh_room() -> void:
    var room: Dictionary = LanNet.private_room
    _room_card.visible = not room.is_empty()
    if room.is_empty():
        _chat_lines = []
        _chat_text.text = ""
        return
    var names: Dictionary = room["names"]
    var lines: Array = []
    for pid in names.keys():
        var tag: String = "  (host)" if int(pid) == int(room["host"]) else ""
        lines.append(String(names[pid]) + tag)
    var kills: int = int(room["kill_target"])
    var rule: String = "%s  ·  %d MIN  ·  %s" % [LanNet.mode_name(int(room["mode"])), int(room["minutes"]), ("%d KILLS" % kills) if kills > 0 else "NO KILL LIMIT"]
    _room_text.text = "ROOM CODE  %s\n%s\n%d IN ROOM: %s\nShare the code, or invite a friend below." % [String(room["code"]), rule, names.size(), ", ".join(PackedStringArray(lines))]
    _room_start.visible = LanNet.private_is_host()
    _room_start.disabled = names.size() < 2


func _on_exit() -> void:
    _disconnect(LanNet.status_changed, _on_status)
    _disconnect(LanNet.queue_changed, _on_queue)
    _disconnect(LanNet.private_changed, _on_private)
    _disconnect(LanNet.lobby_notice, _on_notice)
    _disconnect(LanNet.invite_received, _on_invite)
    _disconnect(LanNet.chat_received, _on_chat)
    _disconnect(LanNet.friend_request_received, _on_request)
    _disconnect(LanNet.friend_accepted, _on_friend_accepted)


func _disconnect(sig: Signal, fn: Callable) -> void:
    if sig.is_connected(fn):
        sig.disconnect(fn)


func _on_chat(from_name: String, text: String) -> void:
    _chat_lines.append("%s: %s" % [from_name, text])
    while _chat_lines.size() > 12:
        _chat_lines.pop_front()
    _chat_text.text = "\n".join(PackedStringArray(_chat_lines))


func _on_chat_send() -> void:
    var t: String = _chat_edit.text.strip_edges()
    if t == "":
        return
    AudioManager.play_sfx("ui_tap")
    LanNet.send_chat(t)
    _chat_edit.text = ""


func _on_request(from_name: String) -> void:
    var row := HBoxContainer.new()
    row.add_theme_constant_override("separation", 10)
    var lbl := UIKit.label("%s wants to be your friend." % from_name, 15, UIKit.ACCENT, HORIZONTAL_ALIGNMENT_LEFT, true)
    lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    row.add_child(lbl)
    var yes := UIKit.button("ACCEPT", "primary", 48.0, false)
    yes.custom_minimum_size = Vector2(120, 48)
    yes.pressed.connect(_on_answer_request.bind(from_name, true, row))
    row.add_child(yes)
    var no := UIKit.button("DECLINE", "ghost", 48.0, false)
    no.custom_minimum_size = Vector2(120, 48)
    no.pressed.connect(_on_answer_request.bind(from_name, false, row))
    row.add_child(no)
    _request_box.add_child(row)


func _on_answer_request(from_name: String, accept: bool, row: Control) -> void:
    AudioManager.play_sfx("ui_tap")
    LanNet.answer_friend_request(from_name, accept)
    if accept:
        _add_friend_name(from_name)
    row.queue_free()


func _on_friend_accepted(by_name: String) -> void:
    _add_friend_name(by_name)
    _status.text = "%s accepted your friend request." % by_name


func _add_friend_name(nm: String) -> void:
    if nm == "" or _has_friend(nm):
        return
    _friends.append(nm)
    _save_friends()
    _rebuild_friends()

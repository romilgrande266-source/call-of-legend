extends Node
## Global multi-touch input bus decoupling touch_controls.gd from player_mobile.gd.

var move_vec: Vector2 = Vector2.ZERO
var look_delta: Vector2 = Vector2.ZERO
var is_firing: bool = false
var is_ads: bool = false
var is_sprinting: bool = false

var _jump_queued: bool = false
var _crouch_queued: bool = false
var _slide_queued: bool = false
var _reload_queued: bool = false
var _grenade_queued: bool = false
var _uav_queued: bool = false
var _weapon_queued: String = ""
var _switch_queued: bool = false

func reset_all() -> void:
	move_vec = Vector2.ZERO
	look_delta = Vector2.ZERO
	is_firing = false
	is_ads = false
	is_sprinting = false
	_jump_queued = false
	_crouch_queued = false
	_slide_queued = false
	_reload_queued = false
	_grenade_queued = false
	_uav_queued = false
	_weapon_queued = ""
	_switch_queued = false

func add_look(delta: Vector2) -> void:
	look_delta += delta

func consume_look() -> Vector2:
	var d: Vector2 = look_delta
	look_delta = Vector2.ZERO
	return d

func queue_jump() -> void:
	_jump_queued = true

func consume_jump() -> bool:
	var v: bool = _jump_queued
	_jump_queued = false
	return v

## Manual crouch: toggles crouching on and off.
func queue_crouch() -> void:
	_crouch_queued = true

func consume_crouch() -> bool:
	var v: bool = _crouch_queued
	_crouch_queued = false
	return v

## Slide: a short slide in the direction you are moving (or facing when standing still).
func queue_slide() -> void:
	_slide_queued = true

func consume_slide() -> bool:
	var v: bool = _slide_queued
	_slide_queued = false
	return v

func queue_reload() -> void:
	_reload_queued = true

func consume_reload() -> bool:
	var v: bool = _reload_queued
	_reload_queued = false
	return v

func queue_grenade() -> void:
	_grenade_queued = true

func consume_grenade() -> bool:
	var v: bool = _grenade_queued
	_grenade_queued = false
	return v

func queue_uav() -> void:
	_uav_queued = true

func consume_uav() -> bool:
	var v: bool = _uav_queued
	_uav_queued = false
	return v

func queue_weapon(wid: String) -> void:
	_weapon_queued = wid

func consume_weapon() -> String:
	var w: String = _weapon_queued
	_weapon_queued = ""
	return w

## SWITCH button: swaps between the current gun and the knife.
func queue_switch() -> void:
	_switch_queued = true

func consume_switch() -> bool:
	var v: bool = _switch_queued
	_switch_queued = false
	return v

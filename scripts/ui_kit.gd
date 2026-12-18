class_name UIKit
extends RefCounted
## Shared look for every screen: palette, cards, buttons, labels and small helpers.
## Build new screens from these so the whole game stays consistent.

const BG := Color("0b0e11")
const SURFACE := Color("151a20")
const SURFACE_HI := Color("1e252d")
const EDGE := Color("2b343f")
const ACCENT := Color("e3a13a")
const ACCENT_HI := Color("f2c357")
const TEXT := Color("f4f1ea")
const TEXT_DIM := Color("8e98a4")
const INK := Color("0b0e11")
const GOOD := Color("3ddc84")
const DANGER := Color("e5483a")


## A flat rounded box. A transparent edge draws no border.
static func box(bg: Color, radius: int = 14, edge: Color = Color(0, 0, 0, 0), edge_w: int = 1, margin: int = 14, shadow: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(margin)
	if edge.a > 0.0:
		sb.set_border_width_all(edge_w)
		sb.border_color = edge
	if shadow > 0:
		sb.shadow_size = shadow
		sb.shadow_color = Color(0, 0, 0, 0.45)
		sb.shadow_offset = Vector2(0, 4)
	return sb


## A raised card for a block of content.
static func card(margin: int = 18) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(SURFACE, 18, EDGE, 1, margin, 10))
	# PASS, not STOP: a touch on the card's own background must reach a parent ScrollContainer,
	# otherwise the card swallows the press and the list can't be dragged.
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	return p


## A translucent pill for in-match HUD elements.
static func pill(margin: int = 10) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(Color(0.03, 0.04, 0.05, 0.74), 14, Color(1, 1, 1, 0.08), 1, margin, 6))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


static func label(text: String, size: int, color: Color = TEXT, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Small gold capital line above a block: "Controls", "Your gun" and so on.
static func eyebrow(text: String) -> Label:
	return label(text.to_upper(), 13, ACCENT)


static func paint(b: Button, fill: Color, text_c: Color, edge: Color = Color(0, 0, 0, 0), radius: int = 14) -> void:
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(state, text_c)
	b.add_theme_color_override("font_disabled_color", TEXT_DIM)
	b.add_theme_stylebox_override("normal", box(fill, radius, edge, 1, 12))
	b.add_theme_stylebox_override("hover", box(fill.lightened(0.07), radius, edge, 1, 12))
	b.add_theme_stylebox_override("pressed", box(fill.darkened(0.14), radius, edge, 1, 12))
	b.add_theme_stylebox_override("disabled", box(SURFACE, radius, EDGE, 1, 12))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


## kind: "primary" (gold, main action), "secondary", "ghost" (outline) or "danger".
## Every UIKit button plays the tap sound when pressed.
static func _play_tap() -> void:
	AudioManager.play_sfx("ui_tap", -4.0)


static func button(text: String, kind: String = "secondary", height: float = 56.0, expand: bool = true) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, height)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL if expand else Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 19)
	match kind:
		"primary":
			b.add_theme_font_size_override("font_size", 24)
			paint(b, ACCENT, INK)
		"danger":
			paint(b, Color("2a1614"), Color("ff8f83"), Color("6e2e27"))
		"ghost":
			paint(b, Color(1.0, 1.0, 1.0, 0.03), TEXT_DIM, EDGE)
		_:
			paint(b, SURFACE_HI, TEXT, EDGE)
	b.pressed.connect(_play_tap)
	return b


## Marks a choice button (aim mode, map, mode) as on or off.
static func choice(b: Button, on: bool) -> void:
	paint(b, ACCENT if on else SURFACE_HI, INK if on else TEXT, Color(0, 0, 0, 0) if on else EDGE)


## A thin bar showing a 0 to 1 value, used for gun stats.
static func meter(value: float, color: Color = ACCENT) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.show_percentage = false
	pb.min_value = 0.0
	pb.max_value = 1.0
	pb.value = clampf(value, 0.0, 1.0)
	pb.custom_minimum_size = Vector2(0, 8)
	pb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pb.add_theme_stylebox_override("background", box(Color("232b35"), 4, Color(0, 0, 0, 0), 1, 0))
	pb.add_theme_stylebox_override("fill", box(color, 4, Color(0, 0, 0, 0), 1, 0))
	return pb


static func divider() -> ColorRect:
	var r := ColorRect.new()
	r.custom_minimum_size = Vector2(0, 1)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.color = EDGE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## A card with an eyebrow title. Returns the column to add rows to.
static func section(parent: Container, title: String) -> VBoxContainer:
	var p := card(16)
	parent.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	v.add_child(eyebrow(title))
	return v


## A full-screen dimmer that blocks taps behind it. Free the returned node to close.
static func overlay(host: Control, dim: Color = Color(0.0, 0.0, 0.0, 0.7)) -> Control:
	var o := Control.new()
	o.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	o.mouse_filter = Control.MOUSE_FILTER_STOP
	var d := ColorRect.new()
	d.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	d.color = dim
	d.mouse_filter = Control.MOUSE_FILTER_STOP
	o.add_child(d)
	host.add_child(o)
	return o


## Paints the menu backdrop: dark base, faint diagonal lines, gold edge.
static func draw_backdrop(c: Control) -> void:
	var sz: Vector2 = c.size
	c.draw_rect(Rect2(Vector2.ZERO, sz), BG, true)
	var step: float = 56.0
	var line_col: Color = Color(1.0, 1.0, 1.0, 0.03)
	var x: float = -sz.y
	while x < sz.x:
		c.draw_line(Vector2(x, sz.y), Vector2(x + sz.y, 0.0), line_col, 2.0)
		x += step
	c.draw_rect(Rect2(0.0, 0.0, 6.0, sz.y), ACCENT, true)


## Buttons and toggles inside a ScrollContainer pass touches through, so a finger that starts on one can
## still scroll the list. Sliders are left alone: a press on a slider sets its value, so a scroll that starts
## there would also move the slider.
static func let_drags_scroll(node: Node) -> void:
	if node is BaseButton:
		(node as BaseButton).mouse_filter = Control.MOUSE_FILTER_PASS
	for child in node.get_children():
		let_drags_scroll(child)


## Keeps menu content clear of phone notches and camera cutouts.
static func safe_padding() -> Vector4:
	var left: float = 56.0
	var top: float = 28.0
	var right: float = 56.0
	var bottom: float = 28.0
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	var screen: Vector2i = DisplayServer.screen_get_size()
	if safe.size.x > 0 and safe.size.y > 0 and screen.x > 0:
		left = clampf(maxf(left, float(safe.position.x)), 0.0, 160.0)
		top = clampf(maxf(top, float(safe.position.y)), 0.0, 160.0)
		right = clampf(maxf(right, float(screen.x - safe.end.x)), 0.0, 160.0)
		bottom = clampf(maxf(bottom, float(screen.y - safe.end.y)), 0.0, 160.0)
	return Vector4(left, top, right, bottom)

class_name ProfileAvatar
extends Control
## A round profile picture with a gold ring. Shows the operator's saved picture cropped to a circle, or the
## initials on a dark disc when no picture has been chosen yet.

const SHADER_SRC: String = """
shader_type canvas_item;
uniform vec4 ring_col : source_color = vec4(0.95, 0.63, 0.23, 1.0);
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	float mask = 1.0 - smoothstep(0.96, 1.0, d);
	float ring = smoothstep(0.90, 0.92, d) * (1.0 - smoothstep(0.95, 0.97, d));
	vec4 c = texture(TEXTURE, UV);
	vec4 out_col = vec4(c.rgb, c.a * mask);
	COLOR = mix(out_col, ring_col, ring);
}
"""

var _pic: TextureRect
var _initials: String = "OP"
## Emitted when the picture is tapped, while set_tappable(true) is on.
signal tapped


func _init() -> void:
	custom_minimum_size = Vector2(88.0, 88.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pic = TextureRect.new()
	_pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = SHADER_SRC
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("ring_col", UIKit.ACCENT)
	_pic.material = mat
	_pic.visible = false
	add_child(_pic)


## Shows the picture, or the initials when texture is null.
func set_picture(texture: Texture2D) -> void:
	_pic.texture = texture
	_pic.visible = texture != null
	queue_redraw()


## Sets the letters shown when there is no picture: the first letters of the name, or "OP" when it is empty.
func set_initials(name_text: String) -> void:
	var words: PackedStringArray = name_text.strip_edges().split(" ", false)
	if words.is_empty():
		_initials = "OP"
	elif words.size() == 1:
		_initials = words[0].substr(0, 2).to_upper()
	else:
		_initials = (words[0].substr(0, 1) + words[1].substr(0, 1)).to_upper()
	queue_redraw()


## Turns taps on the picture on or off. A tappable picture shows a hand cursor and emits tapped on a left click or touch.
func set_tappable(on: bool) -> void:
	# PASS, not STOP: a drag that starts on the picture still reaches a parent ScrollContainer.
	mouse_filter = Control.MOUSE_FILTER_PASS if on else Control.MOUSE_FILTER_IGNORE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if on else Control.CURSOR_ARROW


func _gui_input(event: InputEvent) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		tapped.emit()


func _draw() -> void:
	if _pic.visible:
		return
	var r: float = minf(size.x, size.y) * 0.5
	var center: Vector2 = size * 0.5
	draw_circle(center, r - 1.0, UIKit.SURFACE_HI)
	draw_arc(center, r - 2.0, 0.0, TAU, 64, UIKit.ACCENT, 3.0, true)
	var font: Font = get_theme_default_font()
	var fs: int = 30
	draw_string(font, Vector2(0.0, center.y + fs * 0.36), _initials, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, UIKit.ACCENT_HI)

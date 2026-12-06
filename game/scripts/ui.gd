class_name UI
## Хелперы интерфейса: цвета, панели, подписи.

const INK := Color("21263f")
const DARK := Color("3e3d4c")
const GREY := Color("5a5a63")
const STONE := Color("847f7f")
const SAND := Color("bcb19f")
const CREAM := Color("efe7ce")
const TAN := Color("cead73")
const BLOOD := Color("b3242b")
const BLOOD_D := Color("5a0f14")
const TEAL := Color("4f9a94")
const PINK := Color("c85a7c")
const BLUE := Color("4063b2")
const YELLOW := Color("e0c25a")
const GREEN := Color("84ad42")

static var font: Font
static var font_bold: Font
static var font_mono: Font

static func init_fonts() -> void:
	font = load("res://assets/fonts/PixelifySans-400.ttf")
	font_bold = load("res://assets/fonts/PixelifySans-700.ttf")
	font_mono = load("res://assets/fonts/PTMono.ttf")

static func make_theme() -> Theme:
	init_fonts()
	var th := Theme.new()
	th.default_font = font
	th.default_font_size = 9
	th.set_color("font_color", "Label", CREAM)
	th.set_color("default_color", "RichTextLabel", CREAM)
	th.set_font("bold_font", "RichTextLabel", font_bold)
	th.set_font("mono_font", "RichTextLabel", font_mono)
	var b := style(Color(INK, 0.92), STONE, 1)
	var bh := style(Color(DARK, 0.95), CREAM, 1)
	var bp := style(Color(BLOOD_D, 0.95), BLOOD, 1)
	for s in ["normal", "focus"]:
		th.set_stylebox(s, "Button", b)
	th.set_stylebox("hover", "Button", bh)
	th.set_stylebox("pressed", "Button", bp)
	th.set_stylebox("disabled", "Button", style(Color(INK, 0.6), DARK, 1))
	th.set_color("font_color", "Button", CREAM)
	th.set_color("font_hover_color", "Button", Color.WHITE)
	th.set_color("font_disabled_color", "Button", STONE)
	th.set_font_size("font_size", "Button", 9)
	th.set_stylebox("panel", "PanelContainer", style(Color(INK, 0.9), STONE, 1))
	th.set_stylebox("panel", "Panel", style(Color(INK, 0.9), STONE, 1))
	return th

static func style(bg: Color, border: Color, bw := 1, pad := 4) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.content_margin_left = pad; s.content_margin_right = pad
	s.content_margin_top = pad - 1; s.content_margin_bottom = pad - 1
	return s

static func label(text: String, size := 9, color := CREAM, bold := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if bold:
		l.add_theme_font_override("font", font_bold)
	return l

static func rich(text: String, size := 9) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.text = text
	r.add_theme_font_size_override("normal_font_size", size)
	r.add_theme_font_size_override("bold_font_size", size)
	return r

static func panel(bg := Color(INK, 0.92), border := STONE) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", style(bg, border, 1, 5))
	return p

static func button(text: String, cb: Callable, size := 9) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	b.pressed.connect(func():
		AudioMan.sfx("click", -6)
		cb.call()
		)
	b.focus_mode = Control.FOCUS_ALL
	b.focus_entered.connect(AudioMan.ui_hover)
	b.mouse_entered.connect(AudioMan.ui_hover)
	return b

static func full(c: Control) -> Control:
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.offset_left = 0; c.offset_top = 0; c.offset_right = 0; c.offset_bottom = 0
	return c

static func dim(alpha := 0.75) -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(0.03, 0.04, 0.08, alpha)
	full(r)
	r.mouse_filter = Control.MOUSE_FILTER_STOP
	return r

static func portrait(who: String) -> Texture2D:
	var p := "res://assets/portraits/%s.png" % who
	if ResourceLoader.exists(p):
		return load(p)
	return null

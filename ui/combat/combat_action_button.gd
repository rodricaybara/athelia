class_name CombatActionButton
extends Button

## CombatActionButton — Botón de acción con icono, tecla y motivo cuando está apagado (Spike 25c)
##
## Sin foco: Tab sigue cambiando de objetivo.

## Alto o ancho máximo del arte de un objeto, respecto del botón.
const ITEM_ART_RATIO: float = 0.68
## Opacidad del icono bajo el número de enfriamiento.
const COOLDOWN_ICON_ALPHA: float = 0.2

## Texture2D → Rect2 con la parte dibujada (se calcula una vez).
static var _used_regions: Dictionary = {}

var _slot: CombatHudViewModel.ActionSlotData = null


func _init() -> void:
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _ready() -> void:
	_apply_style(false)


func set_slot(slot: CombatHudViewModel.ActionSlotData) -> void:
	_slot = slot
	disabled = not slot.is_usable_now()
	_apply_style(not slot.is_empty and slot.slot_type == "consumable" and slot.quantity == 0)
	queue_redraw()


func _apply_style(no_units: bool) -> void:
	var radius: int = UITokens.BORDER_RADIUS_LG
	var normal: StyleBoxFlat = UITokens.make_stylebox(UITokens.COLOR_ACTION_BG, UITokens.COLOR_PRIMARY, UITokens.BORDER_WIDTH_FOCUS, radius)
	var hover: StyleBoxFlat = UITokens.make_stylebox(UITokens.COLOR_ACTION_BG.lightened(0.1), UITokens.COLOR_ACCENT, UITokens.BORDER_WIDTH_FOCUS, radius)
	var border_width: int = 0 if no_units else UITokens.BORDER_WIDTH_FOCUS
	var off: StyleBoxFlat = UITokens.make_stylebox(UITokens.COLOR_PANEL_ALT, UITokens.COLOR_BORDER, border_width, radius)
	add_theme_stylebox_override("normal", normal)
	add_theme_stylebox_override("hover", hover)
	add_theme_stylebox_override("pressed", hover)
	add_theme_stylebox_override("disabled", off)


func _draw() -> void:
	if _slot == null:
		return
	if _slot.is_empty:
		_draw_key()
		return
	var tint: Color = UITokens.COLOR_TEXT_MUTED if disabled else UITokens.COLOR_TEXT
	if _slot.icon != null:
		_draw_icon(tint)
	if _slot.slot_type == "consumable":
		_draw_corner_text("×%d" % _slot.quantity, UITokens.FONT_SIZE_SM, tint)
		if _slot.quantity == 0:
			_draw_dashed_border()
	if _slot.cooldown_remaining > 0:
		draw_rect(Rect2(Vector2.ZERO, size), UITokens.COLOR_SCRIM)
		_draw_centered(str(_slot.cooldown_remaining), size.y * 0.5, UITokens.FONT_SIZE_TITLE, UITokens.COLOR_TEXT)
	elif not _slot.short_key.is_empty():
		_draw_centered(tr(_slot.short_key), size.y - UITokens.SPACE_SM, UITokens.FONT_SIZE_XS, UITokens.ACCENT_DANGER)
	_draw_key()


## Los iconos propios son blancos y se tiñen; el arte de los objetos (el mismo del inventario)
## solo se atenúa, y se pinta sin su margen transparente para que no se vea diminuto.
func _draw_icon(tint: Color) -> void:
	var is_item_art: bool = _slot.slot_type == "consumable" and not _slot.has_glyph
	var color: Color = tint
	var region := Rect2(Vector2.ZERO, _slot.icon.get_size())
	var box: float = size.x * 0.5
	if is_item_art:
		color = UITokens.COLOR_TOKEN_DEFEATED if disabled else Color.WHITE
		region = _used_region(_slot.icon)
		box = size.x * ITEM_ART_RATIO
	if _slot.cooldown_remaining > 0:
		color.a *= COOLDOWN_ICON_ALPHA
	var target: Vector2 = region.size * minf(box / region.size.x, box / region.size.y)
	draw_texture_rect_region(_slot.icon, Rect2((size - target) * 0.5, target), region, color)


static func _used_region(texture: Texture2D) -> Rect2:
	if not _used_regions.has(texture):
		var region := Rect2(Vector2.ZERO, texture.get_size())
		var image: Image = texture.get_image()
		if image != null:
			if image.is_compressed():
				image.decompress()
			var used: Rect2i = image.get_used_rect()
			if used.has_area():
				region = Rect2(used)
		_used_regions[texture] = region
	return _used_regions[texture]


func _draw_key() -> void:
	if _slot.keybind_label.is_empty():
		return
	var font: Font = get_theme_default_font()
	var px: int = UITokens.FONT_SIZE_SM
	var text_size: Vector2 = font.get_string_size(_slot.keybind_label, HORIZONTAL_ALIGNMENT_LEFT, -1, px)
	var badge := Rect2(Vector2(3, 3), Vector2(text_size.x + UITokens.SPACE_SM, px + UITokens.SPACE_XS))
	draw_rect(badge, UITokens.COLOR_BG)
	draw_string(font, badge.position + Vector2(UITokens.SPACE_XS, font.get_ascent(px)), _slot.keybind_label,
		HORIZONTAL_ALIGNMENT_LEFT, -1, px, UITokens.COLOR_ACCENT)


func _draw_corner_text(caption: String, px: int, color: Color) -> void:
	var font: Font = get_theme_default_font()
	var text_size: Vector2 = font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, px)
	# Arriba a la derecha: abajo va el motivo del botón apagado.
	var origin := Vector2(size.x - text_size.x - UITokens.SPACE_XS, UITokens.SPACE_XS + font.get_ascent(px))
	draw_string_outline(font, origin, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, px, UITokens.TEXT_OUTLINE_SIZE, UITokens.COLOR_TEXT_OUTLINE)
	draw_string(font, origin, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


func _draw_centered(caption: String, baseline: float, px: int, color: Color) -> void:
	var font: Font = get_theme_default_font()
	var text_size: Vector2 = font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, px)
	var y: float = baseline if px < UITokens.FONT_SIZE_TITLE else baseline + px * 0.35
	var origin := Vector2((size.x - text_size.x) * 0.5, y)
	draw_string_outline(font, origin, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, px, UITokens.TEXT_OUTLINE_SIZE, UITokens.COLOR_TEXT_OUTLINE)
	draw_string(font, origin, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


func _draw_dashed_border() -> void:
	var rect: Rect2 = Rect2(Vector2.ZERO, size).grow(-1.0)
	var corners: Array[Vector2] = [
		rect.position, Vector2(rect.end.x, rect.position.y),
		rect.end, Vector2(rect.position.x, rect.end.y),
	]
	for i in range(corners.size()):
		draw_dashed_line(corners[i], corners[(i + 1) % corners.size()], UITokens.BORDER_PANEL, UITokens.BORDER_WIDTH_FOCUS, 6.0)

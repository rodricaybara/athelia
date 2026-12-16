extends Node
## UITokens - Tokens de diseño centralizados para Athelia
## Autoload recomendado: /root/UITokens
##
## REGLA: Ningún archivo de UI puede usar valores de color, spacing o
## tipografía hardcodeados. Siempre referenciar estas constantes.
##
## Uso:
##   panel.add_theme_color_override("bg_color", UITokens.COLOR_PANEL)
##   margin.add_theme_constant_override("margin_left", UITokens.SPACE_MD)
##
## VOCABULARIOS (Spike 15) — hay dos familias de nombres en este fichero:
##   · COLOR_*                    → marca, semánticos, recursos del personaje,
##                                  slots y la paleta base original.
##   · BG_* / BORDER_* / TEXT_* / ACCENT_* / RADIUS_*
##                                → vocabulario de superficies, bordes y texto
##                                  con más capas (VOID, BASE, PANEL, SURFACE,
##                                  RAISED, SELECTED). Nació en el árbol de
##                                  habilidades.
##
## REGLA DE USO:
##   · Código NUEVO: para superficies, bordes y texto usa BG_* / BORDER_* /
##     TEXT_*. Para marca, semánticos, recursos y slots usa COLOR_*.
##   · Nada se migra: los nombres antiguos siguen funcionando.
##   · Lo que existe en las dos familias con el mismo valor es UN alias, no dos
##     valores: los BG_* / BORDER_* / TEXT_* duplicados apuntan a su COLOR_*
##     (los alias siempre apuntan hacia ATRÁS, a una constante ya declarada).
##     Para cambiar el valor, se edita el COLOR_* de origen.
##
## ALIAS ENTRE FAMILIAS:
##   BG_BASE → COLOR_BG · BG_PANEL → COLOR_PANEL · BG_SURFACE → COLOR_PANEL_ALT
##   BORDER_DEFAULT → COLOR_BORDER · TEXT_PRIMARY → COLOR_TEXT
##   TEXT_MUTED → COLOR_TEXT_MUTED · COLOR_SLOT_OCCUPIED → COLOR_PANEL_ALT


# ============================================================
# COLORES — Paleta base
# ============================================================

## Fondo principal de la aplicación (el más oscuro)
const COLOR_BG          := Color("#1A1816")

## Fondo de paneles y ventanas
const COLOR_PANEL       := Color("#2E2A26")

## Fondo de paneles secundarios / anidados
const COLOR_PANEL_ALT   := Color("#252220")

## Borde sutil de paneles
const COLOR_BORDER      := Color("#3D3830")

## Borde destacado (slots seleccionados, hover)
const COLOR_BORDER_FOCUS := Color("#6B5A3E")


# ============================================================
# COLORES — Marca
# ============================================================

## Color primario — usado en elementos interactivos principales
const COLOR_PRIMARY     := Color("#8C6A3B")

## Color primario hover
const COLOR_PRIMARY_HOVER := Color("#A07A46")

## Color primario pressed
const COLOR_PRIMARY_PRESSED := Color("#735630")

## Color acento — highlights, selección activa, iconos importantes
const COLOR_ACCENT      := Color("#C9A96E")

## Color acento suave — para texto secundario importante
const COLOR_ACCENT_SOFT := Color("#B09060")


# ============================================================
# COLORES — Texto
# ============================================================

## Texto principal
const COLOR_TEXT        := Color("#E0D8C3")

## Texto secundario / muted
const COLOR_TEXT_MUTED  := Color("#9A8E78")  # Spike 15: antes #7A756A; ahora igual que TEXT_MUTED

## Texto deshabilitado
const COLOR_TEXT_DISABLED := Color("#4A4640")

## Texto sobre fondo primario (botones)
const COLOR_TEXT_ON_PRIMARY := Color("#F0E8D4")


# ============================================================
# COLORES — Semánticos
# ============================================================

## Peligro / error / vida baja
const COLOR_DANGER      := Color("#A13C2E")
const COLOR_DANGER_SOFT := Color("#C04535")

## Éxito / confirmación
const COLOR_SUCCESS     := Color("#6E8B3D")
const COLOR_SUCCESS_SOFT := Color("#85A84A")

## Advertencia
const COLOR_WARNING     := Color("#C9872E")

## Información / neutral
const COLOR_INFO        := Color("#4A7A9B")


# ============================================================
# COLORES — Recursos del personaje
# ============================================================

## Vida
const COLOR_HEALTH      := Color("#A13C2E")
const COLOR_HEALTH_BG   := Color("#3D1810")

## Stamina
const COLOR_STAMINA     := Color("#6E8B3D")
const COLOR_STAMINA_BG  := Color("#1E2D10")

## Oro
const COLOR_GOLD        := Color("#C9A96E")
const COLOR_GOLD_BG     := Color("#3D3018")

# Spike 25b — números flotantes y ficha caída en combate
const COLOR_DAMAGE_NORMAL   := Color.WHITE
const COLOR_DAMAGE_CRITICAL := Color(1.0, 0.3, 0.3)
const COLOR_DAMAGE_HEAL     := Color(0.3, 1.0, 0.3)
const COLOR_DAMAGE_MISS     := Color(0.356, 0.69, 0.354)
const COLOR_TOKEN_DEFEATED  := Color(0.5, 0.5, 0.5, 0.5)
const FONT_SIZE_DAMAGE          := 24
const FONT_SIZE_DAMAGE_CRITICAL := 36
const FONT_SIZE_DAMAGE_MISS     := 20

## Estrés
const COLOR_STRESS      := Color("#7A4A9B")
const COLOR_STRESS_BG   := Color("#251530")


# ============================================================
# COLORES — Slots de inventario
# ============================================================

## Slot vacío
const COLOR_SLOT_EMPTY      := Color("#1E1C1A")
const COLOR_SLOT_EMPTY_BORDER := Color("#2E2A26")

## Slot ocupado
const COLOR_SLOT_OCCUPIED: Color = COLOR_PANEL_ALT  # alias (mismo valor, #252220)
const COLOR_SLOT_OCCUPIED_BORDER := Color("#4A4030")

## Slot seleccionado
const COLOR_SLOT_SELECTED   := Color("#2A2418")
const COLOR_SLOT_SELECTED_BORDER := Color("#C9A96E")

## Slot hover
const COLOR_SLOT_HOVER      := Color("#2E2820")
const COLOR_SLOT_HOVER_BORDER := Color("#8C6A3B")

## Slot equipado (en panel de equipo)
const COLOR_SLOT_EQUIPPED   := Color("#1E2410")
const COLOR_SLOT_EQUIPPED_BORDER := Color("#6E8B3D")


# ============================================================
# ESPACIADO
# ============================================================

const SPACE_XS  := 4
const SPACE_SM  := 8
const SPACE_MD  := 12
const SPACE_LG  := 16
const SPACE_XL  := 24
const SPACE_XXL := 32


# ============================================================
# BORDES
# ============================================================

const BORDER_RADIUS_SM  := 3
const BORDER_RADIUS_MD  := 5
const BORDER_RADIUS_LG  := 8
const BORDER_WIDTH      := 1
const BORDER_WIDTH_FOCUS := 2


# ============================================================
# TAMAÑOS DE COMPONENTES
# ============================================================

## Tamaño estándar de slot de inventario
const SLOT_SIZE         := Vector2(64, 64)

## Tamaño de slot de equipamiento
const EQUIP_SLOT_SIZE   := Vector2(72, 72)

## Tamaño de icono dentro de slot
const ICON_SIZE_SM      := Vector2(32, 32)
const ICON_SIZE_MD      := Vector2(48, 48)
const ICON_SIZE_LG      := Vector2(64, 64)

## Altura mínima de barra de recurso
const RESOURCE_BAR_HEIGHT := 14

## Alto mínimo de botón
const BUTTON_HEIGHT_SM  := 28
const BUTTON_HEIGHT_MD  := 36
const BUTTON_HEIGHT_LG  := 44


# ============================================================
# TIPOGRAFÍA — tamaños
# ============================================================

const FONT_SIZE_XS      := 10
const FONT_SIZE_SM      := 12
const FONT_SIZE_MD      := 14
const FONT_SIZE_LG      := 16
const FONT_SIZE_XL      := 20
const FONT_SIZE_TITLE   := 24
const FONT_SIZE_DISPLAY := 64  # Spike 23: título de la pantalla de inicio
const FONT_SIZE_HEADLINE := 40  # Spike 25d: desenlace en el resumen de combate


# ============================================================
# ESTADOS DE COMPONENTES — helpers
# ============================================================

const HOVER_BRIGHTNESS  := 1.12
const PRESSED_DARKNESS  := 0.85
const DISABLED_ALPHA    := 0.45
const SELECTED_ALPHA    := 1.0


# ============================================================
# ANIMACIONES
# ============================================================

const ANIM_DURATION_FAST   := 0.08
const ANIM_DURATION_NORMAL := 0.15
const ANIM_DURATION_SLOW   := 0.25

# ============================================
# FONDOS — capas de profundidad
# ============================================
const BG_VOID     := Color("#111009")  ## Fondo más profundo — detrás de todo
const BG_BASE: Color = COLOR_BG  ## Fondo de pantalla base
const BG_PANEL: Color = COLOR_PANEL  ## Fondo de paneles (header, detail)
const BG_SURFACE: Color = COLOR_PANEL_ALT  ## Fondo de tarjetas de skill
const BG_RAISED   := Color("#3A3428")  ## Fondo de elementos elevados (btn activo)
const BG_SELECTED := Color("#332C24")  ## Fondo de skill seleccionada
 
# ============================================
# BORDES — jerarquía de énfasis
# ============================================
const BORDER_SUBTLE  := Color("#2A2620")  ## Separadores muy sutiles
const BORDER_DEFAULT: Color = COLOR_BORDER  ## Borde por defecto de tarjetas
const BORDER_PANEL   := Color("#5C4E38")  ## Borde de paneles principales
const BORDER_ACCENT  := Color("#8A7050")  ## Borde de elementos activos/seleccionados
const BORDER_GOLD    := Color("#D4C49A")  ## Borde decorativo (usar con moderación)
 
# ============================================
# TEXTO
# ============================================
const TEXT_PRIMARY: Color = COLOR_TEXT  ## Texto principal
const TEXT_SECONDARY := Color("#B8A98A")  ## Texto secundario
const TEXT_MUTED: Color = COLOR_TEXT_MUTED  ## Texto apagado (labels, hints)
const TEXT_GOLD      := Color("#D4C49A")  ## Porcentaje en panel lateral — usar solo ahí
 
# ============================================
# ACENTOS SEMÁNTICOS
# ============================================
const ACCENT_GREEN     := Color("#6A9A4A")  ## Mejorable ahora
const ACCENT_GREEN_BG  := Color("#1A2E14")  ## Fondo badge mejorable
const ACCENT_GREEN_B   := Color("#5A7A3A")  ## Borde mejorable
 
const ACCENT_AMBER     := Color("#C0A040")  ## Sugerencia IA
const ACCENT_AMBER_BG  := Color("#2E2010")  ## Fondo badge IA
const ACCENT_AMBER_B   := Color("#7A6020")  ## Borde sugerencia IA
 
const ACCENT_DANGER    := Color("#C07060")  ## Error, prereq no cumplido
const ACCENT_DANGER_BG := Color("#2E1010")  ## Fondo badge error
const ACCENT_DANGER_B  := Color("#7A3A2A")  ## Borde error
 
const ACCENT_INFO      := Color("#6A90C0")  ## Información neutral
const ACCENT_INFO_BG   := Color("#1A2030")  ## Fondo badge info
 
# ============================================
# RADIOS DE ESQUINA
# ============================================
const RADIUS_CARD  : int = 4   ## Tarjetas de skill, badges
const RADIUS_PANEL : int = 6   ## Paneles y overlays
## Sin border-radius > 8px — piedra y madera no son suaves.
##
## Equivalencias entre las dos familias de radios (NO se fusionan, Spike 15):
##   BORDER_RADIUS_SM = 3 · RADIUS_CARD  = 4 · BORDER_RADIUS_MD = 5
##   RADIUS_PANEL = 6 · BORDER_RADIUS_LG = 8
## Ninguno es un alias de otro: los valores son distintos a propósito.

# ============================================
# UIRadialGauge (instancias de PV/EN en fichas de combate)
# ============================================
const COLOR_GAUGE_HP_PARTY: Color = Color("#639922")
const COLOR_GAUGE_EN_PARTY: Color = Color("#378ADD")
const COLOR_GAUGE_HP_ENEMY: Color = Color("#A34747")

## Relleno de UICombatToken.CenterFill cuando CharacterDefinition.token_color
## no está asignado (Color.BLACK centinela — ver character_definition.gd).
const COLOR_TOKEN_FILL_DEFAULT: Color = Color("#5A544A")

# ============================================
# triángulo de turno y retícula de objetivo en fichas de combate
# ============================================
const COLOR_TURN_INDICATOR: Color = Color("#EF9F27")

# ============================================
# ventana de combate — tablero, fichas, paneles y estados (Spike 25c)
# ============================================
## CanvasLayer de la ventana: sobre el HUD de exploración (5), bajo los overlays (10).
const LAYER_COMBAT: int = 6
const COLOR_BOARD_FILL: Color = Color("#4A4232")
const COLOR_BOARD_LINE: Color = Color("#111009", 0.35)
## Velo sobre la ilustración del encuentro, para que las fichas se lean.
const COLOR_BOARD_SCRIM: Color = Color("#111009", 0.2)
## M-1B — casillas a las que puede llegar el protagonista, y cursor de casilla (ratón o teclado).
const COLOR_MOVE_REACHABLE: Color = Color("#C9A96E", 0.22)
const COLOR_MOVE_REACHABLE_EDGE: Color = Color("#C9A96E", 0.65)
const COLOR_MOVE_CURSOR: Color = COLOR_TURN_INDICATOR
## M-1C — alcance de referencia: azul acero, para no confundirse con el dorado del movimiento.
const COLOR_RANGE_AREA: Color = Color("#6E9CC9", 0.16)
const COLOR_RANGE_AREA_EDGE: Color = Color("#6E9CC9", 0.55)
const COLOR_RANGE_OUT_VEIL: Color = Color("#111009", 0.38)
const COLOR_RANGE_OUT_RING: Color = Color("#9DBAD8", 0.9)
const COLOR_MOVE_CURSOR_BLOCKED: Color = Color("#C07060", 0.8)
const COLOR_FIGURE_PARTY: Color = Color("#3F4F2E")
const COLOR_FIGURE_ENEMY: Color = Color("#4A2A24")
const COLOR_FIGURE_HP_ENEMY: Color = Color("#C0504A")
const COLOR_COMBAT_PANEL: Color = Color("#1A1816", 0.86)
const COLOR_COMBAT_LOG_PANEL: Color = Color("#1A1816", 0.62)
## Spike 25d — resumen de fin de combate: velo sobre el tablero y panel central.
const COLOR_SUMMARY_DIM: Color = Color("#0A0908", 0.6)
const COLOR_SUMMARY_PANEL: Color = Color("#1A1816", 0.94)
const COLOR_ACTION_BG: Color = Color("#4A3B25")
## Tonos de los estados alterados; data/ui/combat_icons.json dice cuál usa cada estado.
const STATUS_TONES: Dictionary = {
	"guard": COLOR_GAUGE_EN_PARTY,
	"danger": COLOR_DANGER_SOFT,
	"weak": COLOR_STRESS,
	"moral": ACCENT_AMBER,
	"warn": COLOR_WARNING,
	"good": COLOR_SUCCESS_SOFT,
}

# ============================================
# log de combate — grados de resultado de SkillRoller
# ============================================
const COLOR_LOG_FUMBLE: Color = Color("#C23B3B")
const COLOR_LOG_FAILURE: Color = Color("#8A8478")
const COLOR_LOG_CRITICAL: Color = Color("#FFD34D")

# ============================================
# arena de combate — fondo ilustrado (Grupo 4)
# ============================================
## Alfa del velo (COLOR_PANEL) que CombatArenaPanel pone ENCIMA de la
## ilustración de fondo cuando el encuentro tiene background_path. Valor
## inicial, a ajustar en playtest: más alto = fichas/log más legibles,
## más bajo = se ve más la imagen. Sin imagen, el velo es opaco (1.0).
const COMBAT_BACKGROUND_SCRIM_ALPHA: float = 0.2

# ============================================
# texto — contorno de legibilidad (Grupo 4)
# ============================================
## Contorno para texto que se pinta directamente sobre imágenes (fichas y
## log de combate). outline_size de Godot = grosor total del trazo en px.
const TEXT_OUTLINE_SIZE: int = 4
const COLOR_TEXT_OUTLINE: Color = COLOR_BG

# ============================================
# pantalla de inicio — fondo y título (Spike 23)
# ============================================
## Velo sobre la imagen de TitleBackdrop (solo con imagen) para legibilidad.
const COLOR_SCRIM: Color = Color("#111009", 0.55)
## Velo bajo los sub-paneles del menú principal (Opciones, Créditos, Confirmar).
const COLOR_MODAL_VEIL: Color = Color("#111009", 0.8)

# ============================================
# marco decorativo de ventana — UIPanel.decorative_frame (Spike 9)
# ============================================
## Doble filete + esquineras. Valores iniciales, a ajustar en playtest
## contra la esquinera real una vez exista el arte (mismo criterio que
## COMBAT_BACKGROUND_SCRIM_ALPHA en Grupo 4).
const COLOR_FRAME_OUTER: Color = Color("#100E0C")   ## Filete exterior oscuro
const COLOR_FRAME_FILLET: Color = COLOR_PRIMARY     ## Filete bronce intermedio
const COLOR_FRAME_INNER: Color = Color("#4A4030")   ## Línea interior tenue

const FRAME_OUTER_WIDTH: int = 2
const FRAME_FILLET_WIDTH: int = 2
const FRAME_INNER_WIDTH: int = 1
const FRAME_GAP: int = 2  ## Separación entre cada par de filetes concéntricos

## Padding mínimo del panel cuando decorative_frame está activo (Spike 15):
## evita que el contenido pise las esquineras. Igual al padding por defecto de
## UIPanel (SPACE_LG), así que los paneles con marco actuales no se mueven.
## Solo se aplica cuando UIPanel.padding = -1 (por defecto).
const FRAME_MIN_PADDING: int = SPACE_LG

## Esquinera por defecto del Design System (Spike 15). UIPanel la usa cuando
## decorative_frame está activo y corner_texture no está asignada.
const FRAME_CORNER_TEXTURE_PATH: String = "res://ui/design_system/assets/frames/frame_corner_64x64.png"

# ============================================================
# UTILIDADES
# ============================================================

## Color de un tono de estado alterado (STATUS_TONES).
func status_color(tone: String) -> Color:
	return STATUS_TONES.get(tone, COLOR_WARNING)


## Crea un StyleBoxFlat con los valores del sistema de diseño
func make_stylebox(
	bg_color: Color,
	border_color: Color = Color.TRANSPARENT,
	border_width: int = BORDER_WIDTH,
	radius: int = BORDER_RADIUS_MD,
	padding: int = SPACE_SM
) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg_color
	style.border_color = border_color
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(padding)
	return style


## Crea un StyleBoxFlat vacío (solo borde, fondo transparente)
func make_stylebox_outline(
	border_color: Color,
	border_width: int = BORDER_WIDTH,
	radius: int = BORDER_RADIUS_MD
) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color.TRANSPARENT
	style.border_color = border_color
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	style.draw_center = false
	return style

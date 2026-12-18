class_name CombatTokenData
extends RefCounted

## CombatTokenData — snapshot de una ficha de combate (party o enemigo)
##
## Producida por CombatArenaViewModel, consumida por la View para
## rellenar un UICombatToken. Sin lógica propia — solo datos ya resueltos.

var entity_id: String = ""
var is_party: bool = true

var display_initials: String = ""
var type_icon: Texture2D = null
var fill_color: Color = Color.WHITE

var hp_current: int = 0
var hp_max: int = 1
var stamina_current: int = 0
var stamina_max: int = 1

var is_current_turn: bool = false
var is_targeted: bool = false
## M-1A — Casilla del tablero (x = columna, y = fila), copia de Combat.get_cell(). La View no
## decide posiciones: solo la dibuja. (-1, -1) = sin casilla: la View no dibuja la ficha.
var cell: Vector2i = Vector2i(-1, -1)
## IA-4b — Ha huido (enemy_fled): la View oculta la ficha y conserva su hueco.
var has_fled: bool = false

## Spike 25c — rótulo corto de la ficha ("G1"; vacío = iniciales) y nombre para tarjeta y registro.
var label: String = ""
var full_name: String = ""
## Estado aparente de salud (healthy / hurt / badly_hurt); lo único que se dice de un enemigo.
var hp_state: StringName = &""
## "" / "shaken" / "broken"
var morale: String = ""
## [{id, icon: Texture2D, tone, name_key, turns}] — turns 0 = sin duración que mostrar.
var statuses: Array = []
## M-1C — Enemigo más lejos que el alcance de referencia que se está enseñando. Solo informativo.
var out_of_range: bool = false
## Spike 25b — Caído (0 PV): la View atenúa la ficha.
var is_defeated: bool = false
## M-2R (V1-V3) — Cadáver que no se dibuja: hay un vivo en su casilla o un caído posterior en ella.
## Lo deriva el ViewModel (Combat.get_fallen_in_cell); la View solo obedece. Un caído conserva en
## `cell` su casilla de caída, y al levantarse recibe la que le asigna Combat.
var is_hidden_corpse: bool = false
## M-1B — Puntos de movimiento que le quedan al protagonista y los del turno. Solo lo rellena el
## ViewModel en la ficha del protagonista; movement_max < 0 = no se muestra (resto de fichas, o
## aún no ha empezado su primer turno).
var movement_left: int = 0
var movement_max: int = -1
## M-2B — Por qué está apagada la línea «Movimiento» ("" = se puede pulsar). Clave de texto.
var movement_reason_key: String = ""

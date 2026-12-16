class_name CombatMovementTiming
extends RefCounted

## CombatMovementTiming — Duración de la animación de un movimiento en el tablero (M-1B)
##
## Ritmo y tope salen de data/ui/combat_board.json (move_step_seconds, move_max_seconds). La
## duración se escala con GameLoop.presentation_delay(): 0 en el simulador y en las pruebas.
## Es la ÚNICA fuente de ese tiempo: el controlador lo usa para bloquear la entrada, el
## ViewModel se lo pasa a la vista para animar, y ambos obtienen el mismo valor sin que la
## vista avise de nada (el bloqueo se libera solo, aunque la vista no exista).

const LAYOUT_PATH: String = "res://data/ui/combat_board.json"
const DEFAULT_STEP_SECONDS: float = 0.12
const DEFAULT_MAX_SECONDS: float = 0.6

static var _loaded: bool = false
static var _step_seconds: float = DEFAULT_STEP_SECONDS
static var _max_seconds: float = DEFAULT_MAX_SECONDS


## Segundos sin escalar que dura un movimiento de `cost` casillas (con tope).
static func base_duration(cost: int) -> float:
	_load()
	return minf(maxf(0.0, float(cost)) * _step_seconds, _max_seconds)


## Segundos reales: base_duration escalada por presentation_delay (0 sin presentación).
static func scaled_duration(cost: int) -> float:
	return GameLoop.presentation_delay(base_duration(cost))


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT_PATH))
	if not parsed is Dictionary:
		push_error("[CombatMovementTiming] No se puede leer %s" % LAYOUT_PATH)
		return
	_step_seconds = float(parsed.get("move_step_seconds", DEFAULT_STEP_SECONDS))
	_max_seconds = float(parsed.get("move_max_seconds", DEFAULT_MAX_SECONDS))

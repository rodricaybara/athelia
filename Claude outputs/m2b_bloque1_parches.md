# M-2B · Bloque 1: telemetría e IA

M-2B, bloque 1 de N: evento `move`, `movement_policy` en la cabecera, aturdido y moral rota en el movimiento de IA, opción A y `OUT_OF_RANGE` en el reintento.

Orden: 1) copia `iam2b_combat_test.gd` y `iam2b_combat_test.tscn` en `test/`; 2) aplica los parches de arriba abajo. Cada ancla aparece una sola vez en su fichero.

## 1. `core/ai/combat_telemetry.gd`

Buscar:

```gdscript
## 2 desde M-2A: `config.rules` en la cabecera y campo `moves` en `action_result`.
const SCHEMA_VERSION: int = 2
```

Sustituir por:

```gdscript
## 2 desde M-2A: `config.rules` en la cabecera y campo `moves` en `action_result`.
## 3 desde M-2B: evento `move` propio (IA y protagonista) en lugar de `moves`, y
## `version.movement_policy` (política del jugador simulado) en la cabecera.
const SCHEMA_VERSION: int = 3
```

## 2. `core/ai/combat_run_overrides.gd`

Buscar:

```gdscript
static var run_label: String = ""
## Rotación
```

Sustituir por:

```gdscript
static var run_label: String = ""
## M-2B — Política de movimiento del protagonista simulado (`version.movement_policy`). Es un
## parámetro de la ejecución, no una regla del juego: no entra en `config_hash`.
static var movement_policy: String = "none"
## Rotación
```

## 3. `core/ai/combat_run_overrides.gd`

Buscar:

```gdscript
	run_label = ""
	max_files = 0
```

Sustituir por:

```gdscript
	run_label = ""
	movement_policy = "none"
	max_files = 0
```

## 4. `core/ai/combat_telemetry_header.gd`

Buscar:

```gdscript
		"run_label": run_label,
```

Sustituir por:

```gdscript
		"run_label": run_label,
		"movement_policy": CombatRunOverrides.movement_policy,
```

## 5. `core/ai/combat_telemetry_recorder.gd`

Buscar:

```gdscript
##   combatant_moved           → (M-2A) campo `moves` del primer `action_result` posterior del
##                               actor; el movimiento del protagonista no se registra
```

Sustituir por:

```gdscript
##   combatant_moved           → (M-2B) evento `move`, de IA y del protagonista. Es independiente
##                               de cómo acabe el turno (Defender y Huir del jugador no
##                               producen `action_result`)
```

## 6. `core/ai/combat_telemetry_recorder.gd`

Buscar:

```gdscript
var _requests: Dictionary = {}
## M-2A — actor_id -> movimientos aún sin escribir: [{actor_id, from, to, cost}]
var _moves: Dictionary = {}
```

Sustituir por:

```gdscript
var _requests: Dictionary = {}
```

## 7. `core/ai/combat_telemetry_recorder.gd`

Buscar:

```gdscript
	if _telemetry == null or entity_id == Combat.PLAYER_ID:
		return
	if not _moves.has(entity_id):
		_moves[entity_id] = []
	(_moves[entity_id] as Array).append({
		"actor_id": entity_id, "from": [from.x, from.y], "to": [to.x, to.y], "cost": cost,
	})
```

Sustituir por:

```gdscript
	if _telemetry == null:
		return
	_telemetry.log_event("move", {
		"actor_id": entity_id, "from": [from.x, from.y], "to": [to.x, to.y], "cost": cost,
	})
```

## 8. `core/ai/combat_telemetry_recorder.gd`

Buscar:

```gdscript
	var payload: Dictionary = {
		"request_id": request_id,
		"decision_seq": request.get("decision_seq", null),
```

Sustituir por:

```gdscript
	return {
		"request_id": request_id,
		"decision_seq": request.get("decision_seq", null),
```

## 9. `core/ai/combat_telemetry_recorder.gd`

Buscar:

```gdscript
		"before": request.get("before", null),
	}
	if _moves.has(actor):   # M-2A: la clave solo existe si el actor se ha movido
		payload["moves"] = _moves[actor]
		_moves.erase(actor)
	return payload
```

Sustituir por:

```gdscript
		"before": request.get("before", null),
	}
```

## 10. `core/ai/ai_decision_runner.gd`

Buscar:

```gdscript
## con un snapshot nuevo. Sin permiso no se consulta nada.
```

Sustituir por:

```gdscript
## con un snapshot nuevo. Sin permiso no se consulta nada.
##
## M-2B — Con permiso, hay dos estados que impiden moverse (lista cerrada): aturdido
## (`staggered`) y moral BROKEN. No cambian lo que el turno hace después.
```

## 11. `core/ai/ai_decision_runner.gd`

Buscar:

```gdscript
	if not _can_act() or not Combat.is_ai_turn_of(actor_id):
		return true
	var ranges: Array[int] = []
```

Sustituir por:

```gdscript
	if not _can_act() or not Combat.is_ai_turn_of(actor_id):
		return true
	# M-2B — antes de consultar alcances y planificador. true: se decide como siempre.
	if Combat.has_buff(actor_id, "staggered") or _morale_state() == CombatAIState.MORALE_BROKEN:
		return true
	var ranges: Array[int] = []
```

## 12. `core/ai/ai_action_requester.gd`

Buscar:

```gdscript
##   - STALE (ON_COOLDOWN, INSUFFICIENT_RESOURCES, INVALID_TARGET, NO_TARGET, DISARMED):
```

Sustituir por:

```gdscript
##   - STALE (ON_COOLDOWN, INSUFFICIENT_RESOURCES, INVALID_TARGET, NO_TARGET, DISARMED,
##     OUT_OF_RANGE):
```

## 13. `core/ai/ai_action_requester.gd`

Buscar:

```gdscript
"INVALID_TARGET", "NO_TARGET", "DISARMED"]
```

Sustituir por:

```gdscript
"INVALID_TARGET", "NO_TARGET", "DISARMED", "OUT_OF_RANGE"]
```

## 14. `core/combat/combat_system.gd`

Buscar:

```gdscript
## M-2A — El turno de IA acaba con el cierre de su acción (también `skipped`).
func _on_ai_turn_closed(result: Dictionary) -> void:
	if not _acting_ai.is_empty() and String(result.get("actor", "")) == _acting_ai:
		_end_ai_turn()
```

Sustituir por:

```gdscript
## M-2A — El turno de IA acaba con el cierre de su acción (también `skipped`).
## M-2B — `staggered` se consume al ejecutar una acción, y un turno `skipped` no ejecuta nada.
## Con el movimiento de IA encendido el aturdido no se mueve, así que sin esto un actor fuera
## de alcance y sin reserva no saldría nunca del aturdimiento: el turno perdido también lo gasta.
func _on_ai_turn_closed(result: Dictionary) -> void:
	if not _acting_ai.is_empty() and String(result.get("actor", "")) == _acting_ai:
		if bool(result.get("skipped", false)) and is_ai_movement_enabled(_acting_ai) \
				and has_buff(_acting_ai, "staggered"):
			consume_buff(_acting_ai, "staggered")
		_end_ai_turn()
```

## 15. `test/iam2a_combat_test.gd`

Buscar:

```gdscript
	_check(CombatTelemetry.SCHEMA_VERSION == 2, "SCHEMA_VERSION = 2")
```

Sustituir por:

```gdscript
	_check(CombatTelemetry.SCHEMA_VERSION == 3, "SCHEMA_VERSION = 3 (desde M-2B)")
```

## 16. `test/iam2a_combat_test.gd`

Buscar:

```gdscript
	var with_moves: Array = []
	for line in FileAccess.get_file_as_string(path).split("\n", false):
		var record: Variant = JSON.parse_string(line)
		if record is Dictionary and (record as Dictionary).has("moves"):
			with_moves.append(record)
	_check(with_moves.size() == 1, "solo un evento lleva `moves`")
	if with_moves.size() == 1:
		var moves: Array = with_moves[0]["moves"]
		_check(with_moves[0]["event"] == "action_result", "es el action_result del actor")
		_check(moves.size() == 1 and moves[0]["actor_id"] == WOLF, "un movimiento, del lobo (el del protagonista no se registra)")
		_check(Vector2i(int(moves[0]["from"][0]), int(moves[0]["from"][1])) == origin and Vector2i(int(moves[0]["to"][0]), int(moves[0]["to"][1])) == destination, "origen y destino")
		_check(int(moves[0]["cost"]) == Combat.get_movement_points(WOLF), "coste")
```

Sustituir por:

```gdscript
	var moves: Array = []
	var with_moves: int = 0
	for line in FileAccess.get_file_as_string(path).split("\n", false):
		var record: Variant = JSON.parse_string(line)
		if not record is Dictionary:
			continue
		if (record as Dictionary).has("moves"):
			with_moves += 1
		if String((record as Dictionary).get("event", "")) == "move":
			moves.append(record)
	_check(with_moves == 0, "ningún evento lleva ya el campo `moves`")
	_check(moves.size() == 2, "dos eventos `move`: protagonista y lobo")
	if moves.size() == 2:
		_check(moves[0]["actor_id"] == PLAYER and moves[1]["actor_id"] == WOLF, "en el orden en que ocurrieron")
		_check(Vector2i(int(moves[1]["from"][0]), int(moves[1]["from"][1])) == origin and Vector2i(int(moves[1]["to"][0]), int(moves[1]["to"][1])) == destination, "origen y destino")
		_check(int(moves[1]["cost"]) == Combat.get_movement_points(WOLF), "coste")
```

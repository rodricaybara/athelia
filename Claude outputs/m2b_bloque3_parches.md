# M-2B · Bloque 3: interfaz

M-2B, bloque 3: línea «Movimiento» clicable, botones de ataque fuera de alcance y mensajes de fallo. Va después de los bloques 1 y 2.

Orden: 1) copia `iam2b_arena_test.gd` y `iam2b_arena_test.tscn` en `test/`; 2) aplica los parches de arriba abajo; 3) abre el editor de Godot una vez para que reimporte `localization/combat.csv` (si no, los textos nuevos salen como la clave).

## 1. `localization/combat.csv`

Buscar:

```text
COMBAT_REASON_UNAVAILABLE,Not available,No disponible
```

Sustituir por:

```text
COMBAT_REASON_UNAVAILABLE,Not available,No disponible
COMBAT_REASON_RANGE,Out of range,Fuera de alcance
COMBAT_SHORT_RANGE,Range,Alcance
COMBAT_REASON_NO_MOVEMENT,No movement left this turn,No te queda movimiento este turno
COMBAT_MSG_OUT_OF_RANGE,That target is out of range.,Ese objetivo está fuera de alcance.
COMBAT_MSG_NO_ATTACKER_CELL,You have no position on the board to attack from.,No tienes posición en el tablero desde la que atacar.
```

## 2. `ui/combat/combat_hub_viewmodel.gd`

Buscar:

```gdscript
	var short_key: String = ""        ## motivo abreviado que se pinta en el botón
```

Sustituir por:

```gdscript
	var short_key: String = ""        ## motivo abreviado que se pinta en el botón
	var out_of_range: bool = false    ## M-2B: apagado porque se exige el alcance y no llega
```

## 3. `ui/combat/combat_hub_viewmodel.gd`

Buscar:

```gdscript
const PLAYER_ID: String = "player"

## Tag de
```

Sustituir por:

```gdscript
const PLAYER_ID: String = "player"
const CONTROLLER_GROUP: String = "player_combat_controller"

## Tag de
```

## 4. `ui/combat/combat_hub_viewmodel.gd`

Buscar:

```gdscript
	EventBus.companion_turn_started.connect(_on_other_turn_started)


func _exit_tree() -> void:
```

Sustituir por:

```gdscript
	EventBus.companion_turn_started.connect(_on_other_turn_started)
	for entry: Array in _range_listeners():
		(entry[0] as Signal).connect(entry[1])


## M-2B — Lo que puede cambiar si un ataque llega: objetivo, casillas y quién sigue en pie.
func _range_listeners() -> Array[Array]:
	return [
		[EventBus.target_changed, _on_range_target_changed],
		[EventBus.combatant_moved, _on_range_combatant_moved],
		[EventBus.turn_phase_changed, _on_range_phase_changed],
		[EventBus.character_died, _on_range_entity_changed],
		[EventBus.enemy_fled, _on_range_entity_changed],
		[EventBus.reinforcement_spawned, _on_range_reinforcement],
	]


func _exit_tree() -> void:
	for entry: Array in _range_listeners():
		if (entry[0] as Signal).is_connected(entry[1]):
			(entry[0] as Signal).disconnect(entry[1])
```

## 5. `ui/combat/combat_hub_viewmodel.gd`

Buscar:

```gdscript
# ============================================
# REFRESCO INTERNO
# ============================================
```

Sustituir por:

```gdscript
# ============================================
# ALCANCE EXIGIDO (M-2B)
# ============================================
# Solo si el alcance se le exige al protagonista. Sin exigirlo, ninguno de estos avisos
# refresca nada y los botones se comportan como antes.

func _on_range_target_changed(_target_id: String) -> void:
	_refresh_if_range_enforced()


func _on_range_combatant_moved(_id: String, _from: Vector2i, _to: Vector2i, _path: Array[Vector2i], _cost: int, _left: int) -> void:
	_refresh_if_range_enforced()


func _on_range_phase_changed(phase: int) -> void:
	if phase == GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT:
		_refresh_if_range_enforced()


func _on_range_entity_changed(_entity_id: String) -> void:
	if Combat.is_range_enforced(PLAYER_ID):
		_refresh_if_range_enforced.call_deferred()


func _on_range_reinforcement(_enemy_id: String, _definition_id: String) -> void:
	if not Combat.is_range_enforced(PLAYER_ID):
		return
	await get_tree().process_frame   # el refuerzo aún no está registrado ni colocado
	_refresh_if_range_enforced()


func _refresh_if_range_enforced() -> void:
	if not Combat.is_range_enforced(PLAYER_ID) or not GameLoop.is_in_combat():
		return
	_refresh_slots()
	changed.emit("slots")


## ¿Hay que apagar `skill_id` por alcance? Solo acciones ofensivas, y solo con el alcance
## exigido: cuando nadie está a tiro o cuando el objetivo seleccionado queda fuera.
func _is_out_of_range(skill_id: String, offensive: Array[String]) -> bool:
	if not offensive.has(skill_id):
		return false
	var reachable: Array[String] = Combat.get_targets_in_range(PLAYER_ID, skill_id)
	if reachable.is_empty():
		return true
	var controller: Node = get_tree().get_first_node_in_group(CONTROLLER_GROUP) if is_inside_tree() else null
	var target_id: String = String(controller.get_current_target()) if controller != null else ""
	return not target_id.is_empty() and Combat.get_opponent_ids(PLAYER_ID).has(target_id) \
		and not reachable.has(target_id)


## Skills ofensivas utilizables ahora, o ninguna si el alcance no se exige.
func _range_checked_skills() -> Array[String]:
	var ids: Array[String] = []
	if not Combat.is_range_enforced(PLAYER_ID) or not GameLoop.is_in_combat():
		return ids
	for entry in Combat.get_offensive_ranges(PLAYER_ID):
		ids.append(String(entry["skill_id"]))
	return ids


# ============================================
# REFRESCO INTERNO
# ============================================
```

## 6. `ui/combat/combat_hub_viewmodel.gd`

Buscar:

```gdscript
	var loadout: LoadoutState = state.loadout

	# Slots de skill
```

Sustituir por:

```gdscript
	var loadout: LoadoutState = state.loadout
	var range_checked: Array[String] = _range_checked_skills()

	# Slots de skill
```

## 7. `ui/combat/combat_hub_viewmodel.gd`

Buscar:

```gdscript
		data.is_available = data.needs_weapon_key == "" and Skills.can_use(PLAYER_ID, skill_id)

		_explain(data)
```

Sustituir por:

```gdscript
		data.is_available = data.needs_weapon_key == "" and Skills.can_use(PLAYER_ID, skill_id)
		if data.is_available and _is_out_of_range(skill_id, range_checked):
			data.out_of_range = true
			data.is_available = false

		_explain(data)
```

## 8. `ui/combat/combat_hub_viewmodel.gd`

Buscar:

```gdscript
	elif data.slot_type == "consumable":
		data.reason_key = "COMBAT_REASON_ITEM_USED"
```

Sustituir por:

```gdscript
	elif data.out_of_range:
		data.reason_key = "COMBAT_REASON_RANGE"
		data.short_key = "COMBAT_SHORT_RANGE"
	elif data.slot_type == "consumable":
		data.reason_key = "COMBAT_REASON_ITEM_USED"
```

## 9. `ui/combat/combat_unit_card.gd`

Buscar:

```gdscript
## el estado aparente, nunca las cifras.

var _title
```

Sustituir por:

```gdscript
## el estado aparente, nunca las cifras.

## M-2B — Clic en la línea «Movimiento». La tarjeta no decide nada: avisa.
signal movement_pressed

var _movement_enabled: bool = false
var _movement_caption: Label = null
var _title
```

## 10. `ui/combat/combat_unit_card.gd`

Buscar:

```gdscript
	_movement_row = HBoxContainer.new()
	column.add_child(_movement_row)
	var movement_caption: Label = _make_label(_movement_row, UITokens.FONT_SIZE_SM, UITokens.TEXT_SECONDARY)
	movement_caption.text = tr("COMBAT_BAR_MOVEMENT")
	movement_caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
```

Sustituir por:

```gdscript
	_movement_row = HBoxContainer.new()
	_movement_row.mouse_filter = Control.MOUSE_FILTER_STOP
	_movement_row.gui_input.connect(_on_movement_input)
	column.add_child(_movement_row)
	_movement_caption = _make_label(_movement_row, UITokens.FONT_SIZE_SM, UITokens.TEXT_SECONDARY)
	_movement_caption.text = tr("COMBAT_BAR_MOVEMENT")
	_movement_caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
```

## 11. `ui/combat/combat_unit_card.gd`

Buscar:

```gdscript
func render(data: CombatTokenData, title: String) -> void:
```

Sustituir por:

```gdscript
func _on_movement_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	_movement_row.accept_event()
	if _movement_enabled:
		movement_pressed.emit()


func render(data: CombatTokenData, title: String) -> void:
```

## 12. `ui/combat/combat_unit_card.gd`

Buscar:

```gdscript
			UITokens.COLOR_TEXT if data.movement_left > 0 else UITokens.COLOR_TEXT_MUTED)
	_render_statuses(data.statuses)
```

Sustituir por:

```gdscript
			UITokens.COLOR_TEXT if data.movement_left > 0 else UITokens.COLOR_TEXT_MUTED)
		_movement_enabled = data.movement_reason_key.is_empty()
		_movement_caption.add_theme_color_override("font_color",
			UITokens.TEXT_SECONDARY if _movement_enabled else UITokens.COLOR_TEXT_MUTED)
		_movement_row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _movement_enabled \
			else Control.CURSOR_ARROW
		_movement_row.tooltip_text = "" if _movement_enabled else tr(data.movement_reason_key)
	_render_statuses(data.statuses)
```

## 13. `ui/combat/combat_arena_panel.gd`

Buscar:

```gdscript
	_action_bar.slot_pressed.connect(_on_slot_action_pressed)
```

Sustituir por:

```gdscript
	_action_bar.slot_pressed.connect(_on_slot_action_pressed)
	# M-2B — la misma función que la tecla M
	_player_card.movement_pressed.connect(_vm.toggle_move_mode)
```

## 14. `ui/combat/combat_arena_viewmodel.gd`

Buscar:

```gdscript
## Pausa antes de enseñar el resumen
```

Sustituir por:

```gdscript
## M-2B — línea del registro cuando una acción del protagonista falla por el tablero.
const FAILURE_LOG_KEYS: Dictionary = {
	"OUT_OF_RANGE":     "COMBAT_MSG_OUT_OF_RANGE",
	"NO_ATTACKER_CELL": "COMBAT_MSG_NO_ATTACKER_CELL",
}

## Pausa antes de enseñar el resumen
```

## 15. `ui/combat/combat_arena_viewmodel.gd`

Buscar:

```gdscript
	EventBus.combat_action_completed.connect(_on_combat_action_completed)

	EventBus.combat_feedback.connect
```

Sustituir por:

```gdscript
	EventBus.combat_action_completed.connect(_on_combat_action_completed)
	EventBus.combat_action_failed.connect(_on_combat_action_failed)

	EventBus.combat_feedback.connect
```

## 16. `ui/combat/combat_arena_viewmodel.gd`

Buscar:

```gdscript
# ============================================
# LOG — STAGGERED / DISARMED / DODGE / SELF (sin roll)
```

Sustituir por:

```gdscript
## M-2B — Un fallo por alcance o por falta de casilla no puede ser un silencio. Los fallos de
## la IA los resuelve ella y no se escriben.
func _on_combat_action_failed(actor_id: String, reason: String, _request_id: int) -> void:
	if actor_id == PLAYER_ID and FAILURE_LOG_KEYS.has(reason):
		_append_log(FAILURE_LOG_KEYS[reason], [], -1)

# ============================================
# LOG — STAGGERED / DISARMED / DODGE / SELF (sin roll)
```

## 17. `ui/combat/combat_arena_viewmodel.gd`

Buscar:

```gdscript
		token.movement_left = movement_left
		token.movement_max = _movement_total
	changed.emit("tokens")
```

Sustituir por:

```gdscript
		token.movement_left = movement_left
		token.movement_max = _movement_total
		token.movement_reason_key = _movement_reason(in_select, token)
	changed.emit("tokens")
```

## 18. `ui/combat/combat_arena_viewmodel.gd`

Buscar:

```gdscript
func _refresh_reachable() -> void:
```

Sustituir por:

```gdscript
## M-2B — Por qué está apagada la línea «Movimiento» ("" = se puede pulsar).
func _movement_reason(in_select: bool, token: CombatTokenData) -> String:
	if movement_available:
		return ""
	if in_select:
		return "COMBAT_REASON_NO_MOVEMENT"
	return "COMBAT_REASON_UNAVAILABLE" if token.is_current_turn else "COMBAT_REASON_NOT_YOUR_TURN"


func _refresh_reachable() -> void:
```

## 19. `ui/combat/combat_token_data.gd`

Buscar:

```gdscript
var movement_max: int = -1
```

Sustituir por:

```gdscript
var movement_max: int = -1
## M-2B — Por qué está apagada la línea «Movimiento» ("" = se puede pulsar). Clave de texto.
var movement_reason_key: String = ""
```

## 20. `ui/combat/combat_arena_viewmodel.gd`

Buscar:

```gdscript
		token.is_current_turn = not token.has_fled and token.entity_id == entity_id
	changed.emit("tokens")
	_queue_status_refresh()  # las duraciones bajan al empezar un turno
```

Sustituir por:

```gdscript
		token.is_current_turn = not token.has_fled and token.entity_id == entity_id
	var player_token: CombatTokenData = _find_token(PLAYER_ID)
	if player_token != null:   # M-2B: el motivo depende de quién tiene el turno
		player_token.movement_reason_key = _movement_reason(GameLoop.is_in_combat() \
			and GameLoop.get_current_phase() == GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT, player_token)
	changed.emit("tokens")
	_queue_status_refresh()  # las duraciones bajan al empezar un turno
```

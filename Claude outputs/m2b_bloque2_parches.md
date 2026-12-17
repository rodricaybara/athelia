# M-2B · Bloque 2: simulador

M-2B, bloque 2: políticas de movimiento del jugador simulado (none, advance, hold) y argumentos del ejecutor. Va después del bloque 1. Solo toca ficheros de `test/`.

Orden: 1) copia `iam2b_test.gd` y `iam2b_test.tscn` en `test/`; 2) aplica los parches de arriba abajo.

## 1. `test/tools/data/sim_player_policy.json`

Buscar:

```json
  "target": "most_hurt",
```

Sustituir por:

```json
  "target": "most_hurt",
  "movement_policy": "none",
```

## 2. `test/tools/sim_player.gd`

Buscar:

```gdscript
##   flee                  si es false, NUNCA pide huir
##
```

Sustituir por:

```gdscript
##   flee                  si es false, NUNCA pide huir
##   movement_policy       (M-2B) "none": no sabe que hay tablero. "advance": antes de actuar se
##                         acerca con CombatMovementPlanner. "hold": no se mueve nunca. Con
##                         advance y hold solo ataca a quien tiene a alcance y, si no hay nadie,
##                         usa el fallback. Ninguna consume RNG.
##
```

## 3. `test/tools/sim_player.gd`

Buscar:

```gdscript
const FLEE_SKILL: String = "skill.combat.flee"
```

Sustituir por:

```gdscript
const FLEE_SKILL: String = "skill.combat.flee"
const MOVE_NONE: String = "none"
const MOVE_ADVANCE: String = "advance"
const MOVE_HOLD: String = "hold"
const MOVEMENT_POLICIES: Array[String] = [MOVE_NONE, MOVE_ADVANCE, MOVE_HOLD]
```

## 4. `test/tools/sim_player.gd`

Buscar:

```gdscript
var potions_drunk: int = 0
```

Sustituir por:

```gdscript
var potions_drunk: int = 0
## M-2B: movimientos hechos y turnos pasados en el fallback por no tener a nadie a alcance.
var moves_made: int = 0
var waits: int = 0
```

## 5. `test/tools/sim_player.gd`

Buscar:

```gdscript
	for key in overrides:
		_policy[key] = overrides[key]
```

Sustituir por:

```gdscript
	for key in overrides:
		_policy[key] = overrides[key]
	if not MOVEMENT_POLICIES.has(movement_policy()):
		push_error("[SimPlayer] movement_policy desconocida: %s (se usa none)" % movement_policy())
		_policy["movement_policy"] = MOVE_NONE
```

## 6. `test/tools/sim_player.gd`

Buscar:

```gdscript
## ¿Escucha las fases del turno? (para las pruebas)
```

Sustituir por:

```gdscript
## La política de movimiento en vigor.
func movement_policy() -> String:
	return String(_policy.get("movement_policy", MOVE_NONE))


## ¿Escucha las fases del turno? (para las pruebas)
```

## 7. `test/tools/sim_player.gd`

Buscar:

```gdscript
	if controller == null or not controller.is_input_enabled():
		return

	var max_retries
```

Sustituir por:

```gdscript
	if controller == null or not controller.is_input_enabled():
		return
	var spatial: bool = movement_policy() != MOVE_NONE
	if spatial and controller.is_move_locked():
		_act_next_frame()
		return

	var max_retries
```

## 8. `test/tools/sim_player.gd`

Buscar:

```gdscript
	_drink_potion_if_needed(controller)
	var skill_id: String = _choose_skill(use_fallback)
```

Sustituir por:

```gdscript
	_drink_potion_if_needed(controller)
	if movement_policy() == MOVE_ADVANCE and _advance(controller) and controller.is_move_locked():
		# Se actúa cuando acabe la animación; esta pasada no cuenta como intento.
		_attempts -= 1
		_act_next_frame()
		return
	# Después de moverse: acciones y objetivos se consultan con la casilla nueva.
	var skill_id: String = _choose_in_range_skill(use_fallback) if spatial else _choose_skill(use_fallback)
```

## 9. `test/tools/sim_player.gd`

Buscar:

```gdscript
		target_id = _aim(controller)
		if target_id.is_empty():
```

Sustituir por:

```gdscript
		var in_range: Array[String] = []
		if spatial:
			in_range = Combat.get_targets_in_range(player_id, skill_id)
		target_id = _aim(controller, in_range)
		if target_id.is_empty():
```

## 10. `test/tools/sim_player.gd`

Buscar:

```gdscript
## IA-5c: bebe `potion_item`
```

Sustituir por:

```gdscript
func _act_next_frame() -> void:
	if not get_tree().process_frame.is_connected(_act):
		get_tree().process_frame.connect(_act, CONNECT_ONE_SHOT)


## M-2B: se acerca si ninguna de sus acciones de `attack_order` llega. true si se ha movido.
func _advance(controller: Node) -> bool:
	var order: Array = _policy.get("attack_order", [])
	var ranges: Array[int] = []
	for entry in Combat.get_offensive_ranges(player_id):
		if order.has(String(entry["skill_id"])):
			ranges.append(int(entry["range"]))
	var plan: Dictionary = CombatMovementPlanner.plan(Combat.get_board_snapshot(), player_id,
			Combat.get_movement_left(player_id), Combat.get_opponent_ids(player_id), ranges)
	if not bool(plan["moves"]) or not controller.request_move(plan["destination"]):
		return false
	moves_made += 1
	return true


## M-2B: como _choose_skill, pero un ataque solo vale si tiene a alguien a alcance.
func _choose_in_range_skill(use_fallback: bool) -> String:
	if not use_fallback:
		var offensive: Array[String] = []
		for entry in Combat.get_offensive_ranges(player_id):
			offensive.append(String(entry["skill_id"]))
		for raw in _policy.get("attack_order", []):
			var skill_id: String = String(raw)
			if _is_available(skill_id) and offensive.has(skill_id) \
					and not Combat.get_targets_in_range(player_id, skill_id).is_empty():
				return skill_id
		waits += 1
	return _choose_skill(true)


## IA-5c: bebe `potion_item`
```

## 11. `test/tools/sim_player.gd`

Buscar:

```gdscript
## Deja `controller` apuntando al objetivo que pide la política y lo devuelve ("" si no hay).
func _aim(controller: Node) -> String:
	var targets: Array[String] = controller.get_available_targets()
```

Sustituir por:

```gdscript
## Deja `controller` apuntando al objetivo que pide la política y lo devuelve ("" si no hay).
## `only`: si no está vacío, se elige solo entre esos (M-2B: los que están a alcance).
func _aim(controller: Node, only: Array[String] = []) -> String:
	if not only.is_empty():
		# request_target refresca la lista del controlador (puede haber refuerzos recién llegados).
		var pick: String = _most_hurt(only) if String(_policy.get("target", "first")) == "most_hurt" else only[0]
		return pick if controller.request_target(pick) else ""
	var targets: Array[String] = controller.get_available_targets()
```

## 12. `test/tools/sim_player.gd`

Buscar:

```gdscript
	var wanted: String = targets[0]
	if String(_policy.get("target", "first")) == "most_hurt":
		var lowest: float = INF
		for target_id in targets:
			var ratio: float = Combat.get_hp_ratio(target_id)
			if ratio < lowest:
				lowest = ratio
				wanted = target_id
	for i
```

Sustituir por:

```gdscript
	var wanted: String = targets[0]
	if String(_policy.get("target", "first")) == "most_hurt":
		wanted = _most_hurt(targets)
	for i
```

## 13. `test/tools/sim_player.gd`

Buscar:

```gdscript
	return wanted if controller.get_current_target() == wanted else ""
```

Sustituir por:

```gdscript
	return wanted if controller.get_current_target() == wanted else ""


func _most_hurt(ids: Array[String]) -> String:
	var wanted: String = ids[0]
	var lowest: float = INF
	for target_id in ids:
		var ratio: float = Combat.get_hp_ratio(target_id)
		if ratio < lowest:
			lowest = ratio
			wanted = target_id
	return wanted
```

## 14. `test/tools/combat_sim_runner.gd`

Buscar:

```gdscript
##   --no-report           no generar report.md
```

Sustituir por:

```gdscript
##   --movement-policy=<p> (M-2B) política de movimiento del protagonista: none, advance o hold
##                         (por defecto la de sim_player_policy.json: none). Queda en
##                         version.movement_policy de cada log
##   --enforce-range=<r>   (M-2B) roles a los que se exige el alcance SOLO durante esta serie:
##                         lista con comas de player, enemy, companion. Queda en config.rules
##   --ai-movement=<r>     (M-2B) roles de IA que se mueven SOLO durante esta serie: enemy, companion.
##                         Ninguno de los dos argumentos escribe en data/
##   --no-report           no generar report.md
```

## 15. `test/tools/combat_sim_runner.gd`

Buscar:

```gdscript
var _skip_reset: bool = false   # cadenas: no reiniciar la sesión entre combates
```

Sustituir por:

```gdscript
var _skip_reset: bool = false   # cadenas: no reiniciar la sesión entre combates
var _movement_policy: String = ""   # M-2B: vacío = la de sim_player_policy.json
var _range_roles: Variant = null    # M-2B: null = los de data/
var _ai_movement_roles: Variant = null
```

## 16. `test/tools/combat_sim_runner.gd`

Buscar:

```gdscript
	_write_report = not args.has("no-report")
```

Sustituir por:

```gdscript
	_write_report = not args.has("no-report")
	if not _parse_movement_args(args):
		get_tree().quit(2)
		return
```

## 17. `test/tools/combat_sim_runner.gd`

Buscar:

```gdscript
# ================================================================ serie
```

Sustituir por:

```gdscript
## M-2B — --movement-policy, --enforce-range y --ai-movement. false si algún valor no vale.
func _parse_movement_args(args: Dictionary) -> bool:
	if args.has("movement-policy"):
		_movement_policy = String(args["movement-policy"])
		if not SimPlayer.MOVEMENT_POLICIES.has(_movement_policy):
			push_error("[CombatSimRunner] --movement-policy desconocida: %s" % _movement_policy)
			return false
	var allowed: Dictionary = {
		"enforce-range": ["player", "enemy", "companion"],
		"ai-movement": ["enemy", "companion"],
	}
	for key: String in allowed:
		if not args.has(key):
			continue
		var roles: Array[String] = []
		roles.assign(String(args[key]).split(",", false))
		for role in roles:
			if not (allowed[key] as Array).has(role):
				push_error("[CombatSimRunner] --%s: rol desconocido: %s" % [key, role])
				return false
		if key == "enforce-range":
			_range_roles = roles
		else:
			_ai_movement_roles = roles
	return true


# ================================================================ serie
```

## 18. `test/tools/combat_sim_runner.gd`

Buscar:

```gdscript
	var saved_verbose: bool = CombatAI.verbose
	var on_state
```

Sustituir por:

```gdscript
	var saved_verbose: bool = CombatAI.verbose
	var saved_range_roles: Array[String] = Combat.range_enforced_roles.duplicate()
	var saved_ai_movement_roles: Array[String] = Combat.ai_movement_roles.duplicate()
	if _range_roles != null:
		Combat.range_enforced_roles = (_range_roles as Array[String]).duplicate()
	if _ai_movement_roles != null:
		Combat.ai_movement_roles = (_ai_movement_roles as Array[String]).duplicate()
	var on_state
```

## 19. `test/tools/combat_sim_runner.gd`

Buscar:

```gdscript
	CombatRunOverrides.clear()
	CombatTelemetry.enabled = saved_enabled
```

Sustituir por:

```gdscript
	CombatRunOverrides.clear()
	Combat.range_enforced_roles = saved_range_roles
	Combat.ai_movement_roles = saved_ai_movement_roles
	CombatTelemetry.enabled = saved_enabled
```

## 20. `test/tools/combat_sim_runner.gd`

Buscar:

```gdscript
	policy.merge(_bank_plan.get("policy", {}), true)
	_sim_player.setup(policy)
```

Sustituir por:

```gdscript
	policy.merge(_bank_plan.get("policy", {}), true)
	if not _movement_policy.is_empty():
		policy["movement_policy"] = _movement_policy
	_sim_player.setup(policy)
	CombatRunOverrides.movement_policy = _sim_player.movement_policy()
```

## 21. `test/tools/combat_sim_runner.gd`

Buscar:

```gdscript
		"fallbacks": _sim_player.fallbacks_used,
	}
	_sim_player.detach()
```

Sustituir por:

```gdscript
		"fallbacks": _sim_player.fallbacks_used,
	}
	if _sim_player.movement_policy() != SimPlayer.MOVE_NONE:
		player_stats["moves"] = _sim_player.moves_made
		player_stats["waits"] = _sim_player.waits
	_sim_player.detach()
```

## 22. `test/iam1b_combat_test.gd`

Buscar:

```gdscript
	for path in ["res://core/ai/combat_snapshot.gd", "res://test/tools/sim_player.gd"]:
		_check(not _code_of(path).contains("request_move") and not _code_of(path).contains("movement_"), "%s no usa el movimiento" % path.get_file())
```

Sustituir por:

```gdscript
	# Desde M-2B el jugador simulado sí puede moverse (movement_policy, por defecto "none"):
	# lo cubre iam2b_test. El snapshot de la IA sigue sin saber nada del movimiento.
	var snapshot_path: String = "res://core/ai/combat_snapshot.gd"
	_check(not _code_of(snapshot_path).contains("request_move") and not _code_of(snapshot_path).contains("movement_"), "%s no usa el movimiento" % snapshot_path.get_file())
```

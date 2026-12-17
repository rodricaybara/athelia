extends Node

## Prueba de integridad de data/combat/movement_rules.json — M-2A (docs/movimiento_m2_spec.md §3.3).
## No fija valores ni exige que ai_movement_for esté vacío: sigue valiendo tras activar en M-2C.
## Escena: res://test/test_movement_rules.tscn. Salida ✓/✗; sale con código 1 si hay fallos.

const RulesScript = preload("res://core/combat/combat_movement_rules.gd")

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	print("\n=== Integridad de las reglas de movimiento (M-2A) ===")
	_assert(FileAccess.file_exists(RulesScript.PATH), "Existe %s" % RulesScript.PATH)
	var rules: Dictionary = RulesScript.load_file()
	_assert(bool(rules.ok), "Es válido %s" % String(rules.get("error", "")))
	if bool(rules.ok):
		var roles: Array = rules.data.ai_movement_for
		var known: bool = true
		var seen: Dictionary = {}
		for role: String in roles:
			known = known and RulesScript.ROLES.has(role)
			seen[role] = true
		_assert(known, "Todos los roles de ai_movement_for son conocidos %s" % str(roles))
		_assert(seen.size() == roles.size(), "Ningún rol está repetido")
		_assert(float(rules.data.presentation_hold_max_seconds) > 0.0, "presentation_hold_max_seconds es positivo")
	print("\n=== Reglas de movimiento: %d correctas, %d fallos ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _assert(condition: bool, description: String) -> void:
	if condition:
		_passed += 1
		print("  ✓ %s" % description)
	else:
		_failed += 1
		print("  ✗ %s" % description)
		push_error("[MovementRules] %s" % description)

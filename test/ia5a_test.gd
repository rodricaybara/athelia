extends Node
## Test IA-5a: kill_possible con solo información observable y banco de pruebas de combate.
## Ejecutar: abrir test/ia5a_test.tscn y pulsar F6. Resultado en Output; sale con código 1 si hay fallos.
## No provoca advertencias a propósito.

const HERO: String = "ia5a_hero"
const FOE: String = "ia5a_foe"
const HERO_DEFINITION: String = "player_new"
const FOE_DEFINITION: String = "telmori_warrior_base"
const SKILL: String = "skill.attack.light"

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	print("=== IA-5a TEST ===")
	_test_a_kill_possible()
	for entity_id in [HERO, FOE]:
		if Characters.has_entity(entity_id):
			EntityLifecycle.unregister_everywhere(entity_id)
	print("=== IA-5a: %d OK · %d FALLOS ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		print("  FAIL  ", label)


# ================================================================ A: kill_possible (D1)

func _test_a_kill_possible() -> void:
	print("-- A: kill_possible solo con información observable")
	_register(HERO, HERO_DEFINITION, {"strength": 11.0, "dexterity": 11.0, "constitution": 13.0})
	_register(FOE, FOE_DEFINITION, {})

	var full: float = Resources.get_resource_amount(FOE, "health")
	var derived: float = AttributeResolver.resolve(FOE, "health_max")
	_check(is_equal_approx(full, derived), "a plena salud, PV = health_max (%.1f / %.1f)" % [full, derived])

	var best: float = _estimate().max_hit
	_check(best > 0.0, "el mejor golpe de referencia es positivo (%.1f)" % best)

	# Enemigo cuyo tope "badly_hurt" cabe en el mejor golpe y cuyo tope "hurt" no.
	_set_foe_constitution(roundf(best / 0.5 / 5.0))
	var hp_max: float = AttributeResolver.resolve(FOE, "health_max")
	best = _estimate().max_hit
	var badly: float = float(AIScales.get_value("hp_state_thresholds.badly_hurt", 0.3))
	var hurt: float = float(AIScales.get_value("hp_state_thresholds.hurt", 0.7))
	_check(badly * hp_max <= best and best < hurt * hp_max,
		"preparación: %.1f <= mejor golpe %.1f < %.1f" % [badly * hp_max, best, hurt * hp_max])

	_check(_kills_at(1.0), "badly_hurt (1 PV): se marca")
	_check(_kills_at(badly * hp_max - 0.5), "badly_hurt (borde superior): se marca")
	# Aquí la regla antigua (golpe >= PV reales) decía true: PV reales por debajo del mejor golpe.
	var low_hurt: float = badly * hp_max + 0.5
	_check(low_hurt < best and not _kills_at(low_hurt),
		"hurt con %.1f PV reales (menos que el golpe): NO se marca" % low_hurt)
	_check(not _kills_at(hurt * hp_max - 0.5), "hurt (borde superior): NO se marca")
	_check(not _kills_at(hp_max), "healthy: NO se marca")

	# Mucha vida máxima: casi muerto de verdad, pero el tope de su tramo no cabe en el golpe.
	_set_foe_constitution(40.0)
	_check(not _kills_at(1.0), "1 PV real con tramo alto (health_max %.0f): NO se marca" % AttributeResolver.resolve(FOE, "health_max"))

	# Muy poca vida máxima: se marca incluso sano.
	_set_foe_constitution(3.0)
	_check(_kills_at(Resources.get_resource_amount(FOE, "health")), "healthy con health_max %.0f: se marca" % AttributeResolver.resolve(FOE, "health_max"))

	var estimate: Dictionary = _estimate()
	_check(estimate.per_target.get(FOE, {}).get("kill_possible") == estimate.kill_possible,
		"per_target coincide con el objetivo principal")

	Resources.set_resource(FOE, "health", 0.0)
	var down: Dictionary = _estimate()
	_check(not down.kill_possible and not down.per_target.has(FOE), "caído: ni se estima ni se marca")


# ================================================================ utilidades

func _register(entity_id: String, definition_id: String, attributes: Dictionary) -> void:
	if Characters.has_entity(entity_id):
		EntityLifecycle.unregister_everywhere(entity_id)
	Characters.register_entity(entity_id, definition_id)
	Resources.register_entity(entity_id)
	for attribute_id in attributes:
		Characters.set_base_attribute(entity_id, attribute_id, attributes[attribute_id])
	Resources.restore_resource(entity_id, "health")   # el máximo cambió con la constitución
	Skills.register_entity_skills(entity_id, Characters.get_definition(definition_id).skills)


## Vuelve a registrar al enemigo con otra constitución, a plena salud.
func _set_foe_constitution(value: float) -> void:
	_register(FOE, FOE_DEFINITION, {"constitution": value})


func _estimate() -> Dictionary:
	return Combat.estimate_damage(HERO, FOE, SKILL)


## kill_possible con los PV reales del enemigo fijados a `hp`.
func _kills_at(hp: float) -> bool:
	Resources.set_resource(FOE, "health", hp)
	return _estimate().kill_possible

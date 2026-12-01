class_name CombatResult
extends RefCounted

## CombatResult — Contrato de resultados del combate (IA-4c, spec de IA v1.7.1 §10).
## Reglas puras: no lee sistemas, no emite señales y no guarda estado. GameLoop reúne los
## datos, llama aquí y publica el resultado por EventBus.combat_result_ready.
##
## Forma del resultado (solo lectura):
##   {outcome, rounds, player_rescued, combatants: [{id, side, status}]}

## SURRENDERED está reservado: nada lo asigna todavía.
enum CombatantStatus { ALIVE, INCAPACITATED, DEAD, FLED, SURRENDERED }

const OUTCOME_NONE: String = ""
const OUTCOME_ESCAPED: String = "escaped"
const OUTCOME_VICTORY: String = "victory"
const OUTCOME_DEFEAT: String = "defeat"

const SIDE_PLAYER: String = "player"
const SIDE_ENEMY: String = "enemy"


## Desenlace con prioridad escaped > victory > defeat. OUTCOME_NONE: el combate sigue.
## Un protagonista caído con algún companion en pie no es derrota (last stand).
static func evaluate_outcome(escaped: bool, active_enemies: int, player_down: bool, companion_standing: bool) -> String:
	if escaped:
		return OUTCOME_ESCAPED
	if active_enemies <= 0:
		return OUTCOME_VICTORY
	if player_down and not companion_standing:
		return OUTCOME_DEFEAT
	return OUTCOME_NONE


## Estado final de un combatiente. Un enemigo a 0 PV está muerto; un aliado, incapacitado.
static func status_of(side: String, hp: float, fled: bool, incapacitated: bool) -> CombatantStatus:
	if side == SIDE_ENEMY:
		if fled:
			return CombatantStatus.FLED
		return CombatantStatus.DEAD if hp <= 0.0 else CombatantStatus.ALIVE
	if hp <= 0.0 or incapacitated:
		return CombatantStatus.INCAPACITATED
	return CombatantStatus.ALIVE


## Resultado congelado: ningún oyente puede alterar lo que ve el siguiente.
static func build(outcome: String, rounds: int, player_rescued: bool, combatants: Array) -> Dictionary:
	var frozen: Array = []
	for entry in combatants:
		var copy: Dictionary = (entry as Dictionary).duplicate()
		copy.make_read_only()
		frozen.append(copy)
	frozen.make_read_only()
	var result: Dictionary = {
		"outcome": outcome,
		"rounds": rounds,
		"player_rescued": player_rescued,
		"combatants": frozen,
	}
	result.make_read_only()
	return result


## Nombre del estado para el registro ("DEAD", "FLED"…).
static func status_name(status: int) -> String:
	return String(CombatantStatus.keys()[status])

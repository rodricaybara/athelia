class_name CombatRunOverrides
extends RefCounted

## CombatRunOverrides — Puntos de inyección del banco de pruebas (IA-5a).
##
## Valores estáticos que SOLO fija el ejecutor de pruebas (test/tools/). Con los valores por
## defecto, el juego se comporta exactamente igual que antes: semilla de IA aleatoria, sin
## semilla de combate en el log, sin etiqueta de serie y rotación de logs normal.
##
## Quien los fija debe restaurarlos con clear() al terminar.

## Semilla del RNG de IA del próximo combate (null = aleatoria, como en el juego).
static var ai_seed: Variant = null
## Semilla del RNG de combate (SkillRoller) con la que el ejecutor sembró el combate; solo
## se refleja en `combat_start.combat_rng_seed` (null = no sembrado).
static var combat_seed: Variant = null
## Etiqueta de la serie (`version.run_label`). "" = sin etiqueta.
static var run_label: String = ""
## M-2B — Política de movimiento del protagonista simulado (`version.movement_policy`). Es un
## parámetro de la ejecución, no una regla del juego: no entra en `config_hash`.
static var movement_policy: String = "none"
## Rotación de logs: 0 = la normal (CombatTelemetry.MAX_FILES); negativo = sin rotación.
static var max_files: int = 0


## Vuelve a los valores del juego normal.
static func clear() -> void:
	ai_seed = null
	combat_seed = null
	run_label = ""
	movement_policy = "none"
	max_files = 0


## Semilla de combate como texto (los enteros de 64 bits no sobreviven a JSON), o null.
static func combat_seed_text() -> Variant:
	if combat_seed == null:
		return null
	return str(int(combat_seed))

class_name SkillInstance
extends RefCounted

## SkillInstance - Estado mutable de una habilidad para una entidad
## Parte del SkillSystem
## Representa el ESTADO actual de uso de una habilidad
##
## v2: Añadido bloque PROGRESSION con estado volatil de combate.
##     Todo compatible hacia atras — defaults seguros.

# ============================================
# BLOQUE ORIGINAL — sin cambios
# ============================================

var definition: SkillDefinition
var current_cooldown: float = 0.0
var total_uses: int = 0
var last_used_time: float = 0.0

## IA-0b — duración total del cooldown en curso, en la unidad con que se fijó
## (segundos fuera de combate, rondas dentro). 0 = desconocida (p. ej. tras cargar
## partida): get_cooldown_percentage() recurre entonces a base_cooldown.
var _cooldown_total: float = 0.0

func _init(skill_def: SkillDefinition):
	if skill_def == null:
		push_error("[SkillInstance] definition cannot be null")
		return
	definition = skill_def

func is_on_cooldown() -> bool:
	return current_cooldown > 0.0

func is_available() -> bool:
	return is_unlocked and not is_on_cooldown()

func get_cooldown_percentage() -> float:
	if definition.base_cooldown <= 0:
		return 0.0
	var total: float = _cooldown_total if _cooldown_total > 0.0 else definition.base_cooldown
	return clampf(current_cooldown / total, 0.0, 1.0)

func get_cooldown_remaining() -> float:
	return current_cooldown

func start_cooldown() -> void:
	current_cooldown = definition.base_cooldown
	_cooldown_total = definition.base_cooldown
	total_uses += 1
	last_used_time = Time.get_ticks_msec() / 1000.0

func process_cooldown(delta: float) -> void:
	if current_cooldown > 0:
		current_cooldown = maxf(0.0, current_cooldown - delta)

## IA-0b — ÚNICA conversión base_cooldown (segundos) -> rondas.
## Decisión 2-A: truncar. 1,5 -> 1 · 2,0 -> 2 · 2,5 -> 2 · 3,0 -> 3.
## Para pasar a ceil (decisión 2-B) basta cambiar esta línea; el HUD ya no convierte.
static func cooldown_rounds_for(base_cooldown_seconds: float) -> int:
	return int(base_cooldown_seconds)


## IA-0b — Inicia el cooldown EN RONDAS (modo combate). Se fija a N al usar la skill;
## tick_round_cooldown() lo baja 1 en cada round_started.
func start_cooldown_rounds() -> void:
	var rounds: int = cooldown_rounds_for(definition.base_cooldown)
	current_cooldown = float(rounds)
	_cooldown_total = float(rounds)
	total_uses += 1
	last_used_time = Time.get_ticks_msec() / 1000.0


## IA-0b — Baja 1 ronda el cooldown. Devuelve true si ACABA de llegar a 0.
func tick_round_cooldown() -> bool:
	if current_cooldown <= 0.0:
		return false
	current_cooldown = maxf(0.0, current_cooldown - 1.0)
	return current_cooldown <= 0.0


func reset_cooldown() -> void:
	current_cooldown = 0.0
	_cooldown_total = 0.0


# ============================================
# BLOQUE PROGRESSION — nuevo en v2
# Estado VOLATIL: se resetea al inicio/fin de cada combate.
# NO se persiste en save. NO afecta al sistema de cooldowns.
# ============================================

## Ticks de exito acumulados en este combate.
## Un tick = uso exitoso valido para mejora.
var ticks_this_combat: int = 0

## True si hay suficientes ticks para intentar mejora al fin del combate.
var marked_for_improvement: bool = false

## True si la skill está disponible para usar.
## False si requiere desbloqueo narrativo previo.
var is_unlocked: bool = true

## Desbloquea la skill (llamado por narrativa/NPC/evento).
func unlock() -> void:
	is_unlocked = true

## Registra un exito. Devuelve true si el tick fue aceptado.
## Devuelve false si se ha alcanzado el cap.
func register_success() -> bool:
	var max_ticks = _get_effective_max_ticks()
	if ticks_this_combat >= max_ticks:
		return false

	ticks_this_combat += 1
	marked_for_improvement = true
	return true


## Resetea todo el estado volatil de combate.
## Llamado por SkillProgressionService al inicio y fin de cada combate.
func reset_combat_state() -> void:
	ticks_this_combat     = 0
	marked_for_improvement = false


## True si hay ticks validos.
func can_attempt_improvement() -> bool:
	return marked_for_improvement and ticks_this_combat > 0


# ============================================
# HELPERS
# ============================================

func _get_effective_max_ticks() -> int:
	if definition.max_ticks_per_combat > 0:
		return definition.max_ticks_per_combat
	return 3  # fallback global — reemplazar por config cuando exista


# ============================================
# DEBUG
# ============================================

func _to_string() -> String:
	var progression_info: String = ""
	if definition.has_progression():
		progression_info = " | ticks=%d" % ticks_this_combat
	if is_on_cooldown():
		return "SkillInstance(%s: CD %.1fs%s)" % [definition.id, current_cooldown, progression_info]
	return "SkillInstance(%s: Ready, %d uses%s)" % [definition.id, total_uses, progression_info]

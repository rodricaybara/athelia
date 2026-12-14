class_name SkillTreeViewModel
extends Node

## SkillTreeViewModel - ViewModel para SkillTreeScreen (Spike 21a; rejilla 27c; detalle 27d)
## Patrón MVVM — ver athelia_ui_architecture.md
##
## RESPONSABILIDAD:
##   Construir y mantener el estado que SkillTreeScreen necesita: entidades, bloques de la
##   rejilla, detalle de la habilidad seleccionada y resultado del entrenamiento. Entrega
##   CLAVES de localización; la View traduce.
##
## SISTEMAS QUE ACCEDE (solo este ViewModel, nunca la View):
##   - Skills           — snapshot y definiciones de skills
##   - SkillProgression — sesiones de aprendizaje (entrenar)
##   - Party            — companions activos
##   - Characters       — nombre (name_key) y valor de cada habilidad
##   - SkillRoller      — probabilidades por grado (get_grade_probabilities, sin recalcular)
##
## SEÑAL ÚNICA hacia la View: changed(reason: String)
##
## Razones (cada una tiene su caso en SkillTreeScreen._on_vm_changed):
##   "opened"         → pintar todo desde cero
##   "entity_changed" → cambió el personaje mostrado (selector)
##   "selection"      → cambió la habilidad seleccionada
##   "grid"           → la rejilla cambió de estructura: repintarla entera
##   "grid_values"    → solo cambiaron valores/bloqueo de celdas: `grid_changed_ids` dice
##                      cuáles; se actualizan en sitio
##   "training_done"  → datos refrescados. Si `train_result != null` es el resultado de un
##                      entrenamiento de esta pantalla; si es null, el refresco viene de fuera
##                      (mejora o desbloqueo por el EventBus)
##   "error"          → `error_message` trae la clave del rechazo
##   "closed"         → ocultar pantalla
##
## DESTELLO (27d): `grid_flash_ids` lista las celdas de la entidad mostrada cuyo valor SUBIÓ.
## Solo se rellena en un refresco por mejora (propia o de fuera), y solo es válido durante
## "grid"/"grid_values". Abrir, cambiar de personaje o cambiar de idioma nunca lo rellenan.
##
## REGLAS: el core (Skills, SkillProgression, datos) no se toca desde aquí. Entrenar es
## gratis e ilimitado (sin coste ni límite): crea una LearningSession PRACTICE para la
## entidad mostrada. Spike 28a: es una herramienta de desarrollo (free_training_enabled);
## en una build exportada no hay botón. Libros, entrenador y narrativa no pasan por aquí.


# ============================================
# CONSTANTES
# ============================================

const PLAYER_ID: String = "player"
const PLAYER_NAME_KEY: String = "SKILL_TREE_PLAYER_LABEL"
const COMPANION_FALLBACK_KEY: String = "SKILL_TREE_COMPANION_UNKNOWN"

## Origen de la sesión de aprendizaje y nivel mínimo de la fuente (el
## anti-grinding lo gestiona SkillProgression; 20 evita bloquear skills nuevas).
const TRAINING_SOURCE: String = "PRACTICE"
const MIN_SOURCE_LEVEL: int = 20

const HIDDEN_SUBCATEGORY: String = "NONE"

const REASON_PREREQS: String = "SKILL_TREE_REASON_PREREQS"
const REASON_TEACHER: String = "SKILL_TREE_REASON_TEACHER"
const REASON_NO_PROGRESSION: String = "SKILL_TREE_REASON_NO_PROGRESSION"

## Rejilla: tipos de bloque y claves fijas.
const BLOCK_AREA: String = "AREA"
const BLOCK_WEAPONS: String = "WEAPONS"
const BLOCK_OTHER: String = "OTHER"
const WEAPONS_AREA_ID: String = "weapons_magic"
const OTHER_BLOCK_ID: String = "other"
const OTHER_NAME_KEY: String = "SKILL_TREE_GRID_OTHER"


# ============================================
# ENUMS
# ============================================

enum PanelState { HIDDEN, SHOWING }


# ============================================
# DATOS PARA LA VIEW
# ============================================

class EntityData extends RefCounted:
	var entity_id: String = ""
	var name_key: String = ""


class TrainResult extends RefCounted:
	var improved: bool = false
	var old_value: int = 0
	var new_value: int = 0


## Celda de la rejilla: una habilidad con su valor. Todo son CLAVES o datos; la View traduce.
class GridCell extends RefCounted:
	var skill_id: String = ""
	var name_key: String = ""
	var description_key: String = ""
	## Valor de la tirada: Characters.get_skill_value(). No se recalcula.
	var value: int = 0
	## Icono ya cargado, o null (la View pone siglas).
	var icon: Texture2D = null
	## Instancia existente pero sin desbloquear (se ve atenuada con «—»).
	var locked: bool = false
	## Técnica de combate sin porcentaje tirado (hoy, la Esquiva): se ve marcada.
	var technique: bool = false


## Bloque de la rejilla: un área, «Armas y magia» o el último grupo.
class GridBlock extends RefCounted:
	var block_id: String = ""
	var name_key: String = ""
	## BLOCK_AREA, BLOCK_WEAPONS o BLOCK_OTHER.
	var kind: String = ""
	var cells: Array[GridCell] = []


## Detalle de una habilidad (27d). Todo son CLAVES o datos; la View traduce.
class SkillDetail extends RefCounted:
	var skill_id: String = ""
	var name_key: String = ""
	var description_key: String = ""
	var icon: Texture2D = null
	## Valor de Characters.get_skill_value() (el mismo de la celda).
	var value: int = 0
	var locked: bool = false
	## Técnica: solo etiqueta y descripción (sin probabilidades ni Entrenar).
	var technique: bool = false
	## Probabilidades EXCLUSIVAS por grado, en %, tal cual las da SkillRoller.get_grade_probabilities().
	## has_odds es false en técnicas y habilidades bloqueadas.
	var has_odds: bool = false
	var odds_success: int = 0
	var odds_special: int = 0
	var odds_critical: int = 0
	## Spike 29b: valor con el que se tira, solo si difiere del de la habilidad (-1 = no).
	var modified_roll_value: int = -1
	## Tiradas de D100 de cada grado, como Vector2i(desde, hasta); (0, -1) = ningún valor.
	## Se obtienen con los umbrales públicos de SkillRoller, en el mismo orden que su tirada.
	var range_success: Vector2i = Vector2i(0, -1)
	var range_special: Vector2i = Vector2i(0, -1)
	var range_critical: Vector2i = Vector2i(0, -1)
	## Atributos que pesan en la habilidad (peso > 0), del que más pesa al que menos.
	var attribute_ids: Array[String] = []
	## false en técnicas (no hay botón Entrenar).
	var show_train: bool = false
	var can_train: bool = false
	## Clave del motivo por el que no se puede entrenar ("" si se puede o es técnica).
	## La clave del texto de ayuda es esta + "_HINT".
	var reason_key: String = ""


# ============================================
# SEÑAL
# ============================================

signal changed(reason: String)


# ============================================
# ESTADO PÚBLICO — leído por la View, nunca escrito desde fuera
# ============================================

var state: PanelState = PanelState.HIDDEN

var selected_entity_id: String = ""
var selected_entity_name_key: String = PLAYER_NAME_KEY

## Entrenar gratis: solo al ejecutar desde el editor (ninguna build exportada, tampoco la de
## depuración, tiene la característica "editor"). Variable para que las pruebas cubran el otro caso.
var free_training_enabled: bool = OS.has_feature("editor")

## Jugador + companions activos (selector).
var entities: Array[EntityData] = []

## Resultado del último entrenamiento hecho desde esta pantalla (null si el
## refresco no viene de un entrenamiento).
var train_result: TrainResult = null

## Clave del último rechazo (válida solo durante "error").
var error_message: String = ""

## Rejilla: bloques de la entidad mostrada, en el orden de pantalla.
var grid_blocks: Array[GridBlock] = []

## Habilidad seleccionada ("" si ninguna). Puede no estar en el snapshot de la entidad (una
## general que no tiene): el detalle sale de la celda y de la definición.
var selected_grid_id: String = ""

## Ids de las celdas que cambiaron (válido solo durante "grid_values").
var grid_changed_ids: Array[String] = []

## Ids de las celdas de la entidad mostrada cuyo valor subió (válido solo durante "grid"/"grid_values").
var grid_flash_ids: Array[String] = []


# ============================================
# ESTADO INTERNO
# ============================================

## Snapshot raw de la entidad mostrada: Array de Dictionary.
var _snapshot: Array = []

## Entidad a la que pertenece `grid_blocks` (para no comparar valores de personajes distintos).
var _grid_entity_id: String = ""

## true mientras request_train_selected_skill() está ejecutando: el core emite
## skill_improved dentro, y ya refrescamos nosotros al terminar.
var _training_in_progress: bool = false

## Resultado de comparar la rejilla antes y después del último refresco:
## "" (sin cambios), "grid" (estructura) o "values" (solo valores). Lo consume _emit_grid_update().
var _pending_grid_diff: String = ""


# ============================================
# INICIALIZACIÓN
# ============================================

func _ready() -> void:
	EventBus.skill_improved.connect(_on_skill_improved)
	EventBus.skill_unlocked.connect(_on_skill_unlocked)


# ============================================
# API PÚBLICA — llamada desde la View
# ============================================

func open(initial_entity_id: String = PLAYER_ID) -> void:
	_load_entities()
	selected_grid_id = ""
	# Sin rejilla previa: abrir nunca compara con una sesión anterior (no hay destello).
	grid_blocks = []
	_grid_entity_id = ""
	var start_id: String = initial_entity_id
	if _find_entity(start_id) == null:
		start_id = PLAYER_ID
	_select_entity(start_id)
	state = PanelState.SHOWING
	changed.emit("opened")


func request_close() -> void:
	state = PanelState.HIDDEN
	changed.emit("closed")


## Selecciona una entidad concreta.
func request_select_entity(entity_id: String) -> void:
	if entity_id == selected_entity_id or _find_entity(entity_id) == null:
		return
	_select_entity(entity_id)
	changed.emit("entity_changed")


## Avanza (+1) o retrocede (-1) por la lista de entidades, dando la vuelta.
func request_step_entity(step: int) -> void:
	if entities.size() < 2:
		return
	var index: int = 0
	for i in entities.size():
		if entities[i].entity_id == selected_entity_id:
			index = i
			break
	var next_index: int = posmod(index + step, entities.size())
	request_select_entity(entities[next_index].entity_id)


## Selecciona una celda de la rejilla (también al 0 % o bloqueada). Si ya es la seleccionada
## no hace nada (no hay nada que repintar).
func request_select_grid_skill(skill_id: String) -> void:
	if grid_cell(skill_id) == null or skill_id == selected_grid_id:
		return
	selected_grid_id = skill_id
	train_result = null
	changed.emit("selection")


## Celda de la rejilla por id (null si la rejilla mostrada no la tiene).
func grid_cell(skill_id: String) -> GridCell:
	for block in grid_blocks:
		for cell in block.cells:
			if cell.skill_id == skill_id:
				return cell
	return null


## Detalle de la habilidad seleccionada (null si no hay selección).
func selected_detail() -> SkillDetail:
	return detail_for(selected_grid_id)


## Detalle de una habilidad de la rejilla mostrada (null si la rejilla no la tiene).
## Los valores salen de la celda (Characters); las probabilidades, de SkillRoller sobre
## el valor de tirada de la habilidad (SkillDefinition.get_roll_value, como en combate).
func detail_for(skill_id: String) -> SkillDetail:
	var cell: GridCell = grid_cell(skill_id)
	if cell == null:
		return null
	var definition: SkillDefinition = Skills.get_skill_definition(skill_id)
	if definition == null:
		return null

	var detail := SkillDetail.new()
	detail.skill_id = cell.skill_id
	detail.name_key = cell.name_key
	detail.description_key = cell.description_key
	detail.icon = cell.icon
	detail.value = cell.value
	detail.locked = cell.locked
	detail.technique = cell.technique
	detail.attribute_ids = _attribute_ids_by_weight(definition)

	detail.has_odds = not cell.locked and not cell.technique
	if detail.has_odds:
		var roll_value: int = definition.get_roll_value(cell.value)
		if roll_value != cell.value:
			detail.modified_roll_value = roll_value
		var odds: Dictionary = SkillRoller.get_grade_probabilities(roll_value)
		detail.odds_success = roundi(float(odds[SkillRoller.RollResult.SUCCESS]) * 100.0)
		detail.odds_special = roundi(float(odds[SkillRoller.RollResult.SPECIAL]) * 100.0)
		detail.odds_critical = roundi(float(odds[SkillRoller.RollResult.CRITICAL]) * 100.0)
		var ranges: Dictionary = _grade_ranges(roll_value)
		detail.range_success = ranges[SkillRoller.RollResult.SUCCESS]
		detail.range_special = ranges[SkillRoller.RollResult.SPECIAL]
		detail.range_critical = ranges[SkillRoller.RollResult.CRITICAL]

	var raw: Dictionary = _find_in_snapshot(_snapshot, skill_id)
	var has_instance: bool = not raw.is_empty()
	var is_unlocked: bool = has_instance and bool(raw.get("is_unlocked", false))
	var has_progression: bool = bool(raw.get("has_progression", definition.has_progression()))
	var prereqs_met: bool = bool(raw.get("prereqs_met", true))

	var trainable: bool = not cell.technique and is_unlocked and has_progression and prereqs_met
	detail.show_train = free_training_enabled and not cell.technique
	detail.can_train = detail.show_train and trainable
	detail.reason_key = _reason_key(detail, trainable, has_instance, is_unlocked, prereqs_met)
	return detail


## Tiradas (1-100) que dan cada grado con este valor, clasificadas igual que
## SkillRoller._determine_result() pero con sus umbrales públicos (no hay fórmula nueva).
## Devuelve { RollResult: Vector2i(desde, hasta) }; (0, -1) si el grado no tiene tiradas.
static func _grade_ranges(skill_value: int) -> Dictionary:
	var value: int = clampi(skill_value, 0, 100)
	var critical_max: int = SkillRoller.get_critical_threshold(value)
	var special_max: int = SkillRoller.get_special_threshold(value)
	var ranges: Dictionary = {
		SkillRoller.RollResult.CRITICAL: Vector2i(0, -1),
		SkillRoller.RollResult.SPECIAL: Vector2i(0, -1),
		SkillRoller.RollResult.SUCCESS: Vector2i(0, -1),
	}
	for roll: int in range(1, SkillRoller.FUMBLE_THRESHOLD):
		var grade: int = -1
		if roll <= critical_max:
			grade = SkillRoller.RollResult.CRITICAL
		elif roll <= special_max:
			grade = SkillRoller.RollResult.SPECIAL
		elif roll <= value:
			grade = SkillRoller.RollResult.SUCCESS
		if grade < 0:
			continue
		var current: Vector2i = ranges[grade]
		ranges[grade] = Vector2i(roll, roll) if current.y < current.x else Vector2i(current.x, roll)
	return ranges


## Entrena la habilidad seleccionada de la entidad mostrada (gratis e ilimitado; funciona al
## 0 %). Emite "training_done" (con train_result) o "error" (con error_message). No devuelve
## nada: la View solo reacciona a changed.
func request_train_selected_skill() -> void:
	var detail: SkillDetail = selected_detail()
	if detail == null:
		_fail("SKILL_TREE_ERROR_NO_SKILL_SELECTED")
		return
	if not free_training_enabled:
		return   # sin botón en pantalla: no hay nada que rechazar ni que entrenar
	if not detail.can_train:
		var no_progression: bool = detail.technique or detail.reason_key == REASON_NO_PROGRESSION
		_fail("SKILL_TREE_ERROR_NO_PROGRESSION" if no_progression else "SKILL_TREE_ERROR_SKILL_LOCKED")
		return

	var skill_id: String = detail.skill_id
	var source_level: int = maxi(detail.value, MIN_SOURCE_LEVEL)
	var session: LearningSession = LearningSession.create(
		selected_entity_id, skill_id, source_level, TRAINING_SOURCE)

	_training_in_progress = true
	var result: Dictionary = SkillProgression.execute_learning_session(session)
	_training_in_progress = false

	var reason: String = result.get("reason", "") as String
	match reason:
		"improved", "roll_failed":
			var outcome := TrainResult.new()
			outcome.improved = reason == "improved"
			outcome.old_value = int(result.get("old_value", detail.value))
			outcome.new_value = int(result.get("new_value", detail.value))
			_refresh_selected_entity(true)
			train_result = outcome
			_emit_grid_update()
			changed.emit("training_done")
		"skill_locked":
			_fail("SKILL_TREE_ERROR_SKILL_LOCKED")
		"no_progression":
			_fail("SKILL_TREE_ERROR_NO_PROGRESSION")
		"challenge_too_low":
			_fail("SKILL_TREE_ERROR_CHALLENGE_TOO_LOW")
		_:
			_fail("SKILL_TREE_ERROR_UNKNOWN")


# ============================================
# LÓGICA INTERNA — entidades
# ============================================

func _load_entities() -> void:
	entities.clear()

	var player := EntityData.new()
	player.entity_id = PLAYER_ID
	player.name_key = PLAYER_NAME_KEY
	entities.append(player)

	for member in Party.get_active_members():
		var companion := EntityData.new()
		companion.entity_id = member as String
		companion.name_key = _companion_name_key(companion.entity_id)
		entities.append(companion)


func _companion_name_key(entity_id: String) -> String:
	var definition: Variant = Characters.get_character_definition(entity_id)
	if definition == null:
		return COMPANION_FALLBACK_KEY
	var name_key: String = definition.name_key as String
	return name_key if name_key != "" else COMPANION_FALLBACK_KEY


func _find_entity(entity_id: String) -> EntityData:
	for entity in entities:
		if entity.entity_id == entity_id:
			return entity
	return null


func _select_entity(entity_id: String) -> void:
	selected_entity_id = entity_id
	var entity: EntityData = _find_entity(entity_id)
	selected_entity_name_key = entity.name_key if entity != null else PLAYER_NAME_KEY
	selected_grid_id = ""
	train_result = null
	_refresh_selected_entity()


# ============================================
# LÓGICA INTERNA — detalle
# ============================================

## Recarga el snapshot de la entidad mostrada y reconstruye sus bloques. `track_flash` solo
## se pide en un refresco por mejora: abrir o cambiar de personaje nunca destellan.
func _refresh_selected_entity(track_flash: bool = false) -> void:
	_snapshot = Skills.get_entity_skill_snapshot(selected_entity_id)
	var previous_blocks: Array[GridBlock] = grid_blocks
	var same_entity: bool = _grid_entity_id == selected_entity_id
	grid_blocks = _build_grid_blocks()
	_grid_entity_id = selected_entity_id
	_pending_grid_diff = _diff_grid(previous_blocks, grid_blocks, track_flash and same_entity)


## Una sola definición de "mejorable" y el motivo, por orden de prioridad:
##   1. requisitos pendientes
##   2. bloqueada (o que la entidad no tiene) → hay que aprenderla de alguien
##   3. desbloqueada pero sin progresión
## Las técnicas no tienen motivo: no llevan botón Entrenar. El motivo describe la habilidad,
## así que no depende de que el entrenamiento libre esté disponible.
func _reason_key(detail: SkillDetail, trainable: bool, has_instance: bool, is_unlocked: bool, prereqs_met: bool) -> String:
	if detail.technique or trainable:
		return ""
	if has_instance and not prereqs_met:
		return REASON_PREREQS
	if not is_unlocked:
		return REASON_TEACHER
	return REASON_NO_PROGRESSION


## Ids de atributo con peso > 0, del que más pesa al que menos (desempate por id).
func _attribute_ids_by_weight(definition: SkillDefinition) -> Array[String]:
	var weights: Dictionary = definition.attribute_weights
	var ids: Array[String] = []
	for key: Variant in weights.keys():
		if float(weights[key]) > 0.0:
			ids.append(str(key))
	ids.sort_custom(func(a: String, b: String) -> bool:
		var weight_a: float = float(weights[a])
		var weight_b: float = float(weights[b])
		if is_equal_approx(weight_a, weight_b):
			return a < b
		return weight_a > weight_b)
	return ids


func _find_in_snapshot(snapshot: Array, skill_id: String) -> Dictionary:
	for entry in snapshot:
		var skill_data: Dictionary = entry as Dictionary
		if (skill_data.get("skill_id", "") as String) == skill_id:
			return skill_data
	return {}


func _fail(message_key: String) -> void:
	error_message = message_key
	changed.emit("error")


# ============================================
# REJILLA
# ============================================

## Bloques de la entidad mostrada, en el orden del JSON de áreas:
##   - Áreas con `materialize: true`: SIEMPRE todas sus habilidades (valor de Characters).
##   - Bloque `weapons_magic`: las citadas en el JSON que la entidad tenga, más las de su
##     snapshot que cumplan `known_filter` (modo y subcategorías ocultas, en datos).
##   - Último grupo («otras»): toda habilidad que la entidad tenga (instancia o valor), ningún
##     bloque cite y no sea de combate. Nunca se oculta.
## No se muestran enemigos ni acciones básicas de compañero: son de combate y no están citadas.
func _build_grid_blocks() -> Array[GridBlock]:
	var blocks: Array[GridBlock] = []
	var cited: Dictionary = {}
	var snapshot: Array = _snapshot
	var weapons_block: GridBlock = null
	var weapons_filter: Dictionary = {}

	for area: Dictionary in SkillMaterializer.load_areas():
		var block := GridBlock.new()
		block.block_id = str(area.get("id", ""))
		block.name_key = str(area.get("name_key", ""))
		var is_weapons: bool = block.block_id == WEAPONS_AREA_ID
		block.kind = BLOCK_WEAPONS if is_weapons else BLOCK_AREA
		var always_shown: bool = bool(area.get("materialize", false))

		for entry: Dictionary in _area_entries(area):
			var skill_id: String = entry["skill_id"]
			cited[skill_id] = true
			var raw: Dictionary = _find_in_snapshot(snapshot, skill_id)
			if not always_shown and raw.is_empty():
				continue
			var cell: GridCell = _make_grid_cell(skill_id, raw, str(entry.get("icon", "")), is_weapons)
			if cell != null:
				block.cells.append(cell)

		if is_weapons:
			weapons_block = block
			var filter_value: Variant = area.get("known_filter", {})
			if typeof(filter_value) == TYPE_DICTIONARY:
				weapons_filter = filter_value
		blocks.append(block)

	if weapons_block != null and not weapons_filter.is_empty():
		var mode_filter: String = str(weapons_filter.get("mode", ""))
		var hidden_subcategories: Array = weapons_filter.get("hide_subcategories", []) as Array
		for entry in snapshot:
			var raw_skill: Dictionary = entry as Dictionary
			var skill_id: String = raw_skill.get("skill_id", "") as String
			if skill_id.is_empty() or cited.has(skill_id):
				continue
			if (raw_skill.get("mode", "") as String) != mode_filter:
				continue
			if hidden_subcategories.has(raw_skill.get("subcategory", "") as String):
				continue
			if _rolls_with_weapon(skill_id):
				continue
			var cell: GridCell = _make_grid_cell(skill_id, raw_skill, "", true)
			if cell != null:
				weapons_block.cells.append(cell)
				cited[skill_id] = true

	var other := GridBlock.new()
	other.block_id = OTHER_BLOCK_ID
	other.name_key = OTHER_NAME_KEY
	other.kind = BLOCK_OTHER
	var candidates: Array[String] = []
	for entry in snapshot:
		candidates.append((entry as Dictionary).get("skill_id", "") as String)
	for key: Variant in Characters.get_all_skill_values(selected_entity_id).keys():
		if not (key as String) in candidates:
			candidates.append(key as String)
	var catalog: Array = Skills.list_skills()
	for skill_id in candidates:
		if skill_id.is_empty() or cited.has(skill_id) or not catalog.has(skill_id):
			continue
		var definition: SkillDefinition = Skills.get_skill_definition(skill_id)
		if definition == null or definition.mode == "COMBAT" or definition.subcategory == HIDDEN_SUBCATEGORY:
			continue
		var cell: GridCell = _make_grid_cell(skill_id, _find_in_snapshot(snapshot, skill_id), "", false)
		if cell != null:
			other.cells.append(cell)
	if not other.cells.is_empty():
		blocks.append(other)

	return blocks


## Ataque ligero (Spike 28): tira la habilidad del arma equipada, así que su porcentaje propio
## no se usa y no se muestra. Lo declara la definición (unarmed_weapon_skill_id).
func _rolls_with_weapon(skill_id: String) -> bool:
	var definition: SkillDefinition = Skills.get_skill_definition(skill_id)
	return definition != null and definition.unarmed_weapon_skill_id != ""


## Ids (y icono opcional) de las habilidades de un bloque del JSON. Acepta {"skill_id": …, "icon": …}
## o una cadena suelta. (SkillMaterializer.get_area_skill_ids descarta el icono.)
func _area_entries(area: Dictionary) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for entry: Variant in area.get("skills", []):
		var skill_id: String = ""
		var icon_path: String = ""
		if typeof(entry) == TYPE_DICTIONARY:
			skill_id = str((entry as Dictionary).get("skill_id", ""))
			icon_path = str((entry as Dictionary).get("icon", ""))
		else:
			skill_id = str(entry)
		if skill_id != "":
			entries.append({"skill_id": skill_id, "icon": icon_path})
	return entries


func _make_grid_cell(skill_id: String, raw: Dictionary, icon_path: String, is_weapon: bool) -> GridCell:
	var definition: SkillDefinition = Skills.get_skill_definition(skill_id)
	if definition == null:
		return null   # get_skill_definition() ya avisa; la prueba de integridad lo detecta
	var cell := GridCell.new()
	cell.skill_id = skill_id
	cell.name_key = definition.name_key
	cell.description_key = definition.description_key
	cell.value = Characters.get_skill_value(selected_entity_id, skill_id)
	cell.locked = not raw.is_empty() and not (raw.get("is_unlocked", true) as bool)
	cell.technique = is_weapon and not definition.has_progression()
	cell.icon = _grid_icon(skill_id, icon_path, is_weapon)
	return cell


## Icono de la celda: el del JSON de áreas si lo trae (aviso si la ruta no existe); en
## «Armas y magia», el de las técnicas de combate (data/ui/combat_icons.json); si no, null.
func _grid_icon(skill_id: String, icon_path: String, is_weapon: bool) -> Texture2D:
	if icon_path != "":
		if ResourceLoader.exists(icon_path):
			return load(icon_path) as Texture2D
		push_warning("[SkillTreeViewModel] Icono no encontrado para '%s': %s" % [skill_id, icon_path])
		return null
	if is_weapon:
		return CombatIcons.for_skill(skill_id)
	return null


## "grid" si cambió la lista de bloques/celdas; "values" (y rellena grid_changed_ids) si solo
## cambiaron valores o bloqueos; "" si nada cambió. Con `track_flash`, grid_flash_ids recibe las
## celdas presentes antes y después cuyo valor subió.
func _diff_grid(previous: Array[GridBlock], current: Array[GridBlock], track_flash: bool) -> String:
	grid_changed_ids.clear()
	grid_flash_ids.clear()
	var previous_cells: Dictionary = {}
	for block in previous:
		for cell in block.cells:
			previous_cells[cell.skill_id] = cell
	for block in current:
		for cell in block.cells:
			var old_cell: GridCell = previous_cells.get(cell.skill_id) as GridCell
			if old_cell == null or old_cell.value != cell.value or old_cell.locked != cell.locked:
				grid_changed_ids.append(cell.skill_id)
			if track_flash and old_cell != null and cell.value > old_cell.value:
				grid_flash_ids.append(cell.skill_id)
	if _grid_signature(previous) != _grid_signature(current):
		return "grid"
	return "values" if not grid_changed_ids.is_empty() else ""


func _grid_signature(blocks: Array[GridBlock]) -> String:
	var parts: PackedStringArray = []
	for block in blocks:
		var ids: PackedStringArray = []
		for cell in block.cells:
			ids.append(cell.skill_id)
		parts.append("%s:%s" % [block.block_id, ",".join(ids)])
	return "|".join(parts)


## Emite lo que dejó pendiente el último _refresh_selected_entity(). Los ids del destello solo
## valen durante la emisión: se vacían al terminar.
func _emit_grid_update() -> void:
	var pending: String = _pending_grid_diff
	_pending_grid_diff = ""
	match pending:
		"grid":
			changed.emit("grid")
		"values":
			changed.emit("grid_values")
	grid_flash_ids.clear()


# ============================================
# LISTENERS DEL EVENTBUS
# ============================================

func _on_skill_improved(entity_id: String, _skill_id: String, _old_value: int, _new_value: int) -> void:
	if state == PanelState.HIDDEN or _training_in_progress:
		return
	_refresh_after_external_change(entity_id)


func _on_skill_unlocked(entity_id: String, _skill_id: String) -> void:
	if state == PanelState.HIDDEN:
		return
	_refresh_after_external_change(entity_id)


## Mejora o desbloqueo que llega de fuera (no de esta pantalla). Solo importa la entidad mostrada.
func _refresh_after_external_change(entity_id: String) -> void:
	if entity_id != selected_entity_id:
		return
	_refresh_selected_entity(true)
	_emit_grid_update()
	train_result = null
	changed.emit("training_done")

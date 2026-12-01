class_name MoraleTracker
extends RefCounted

## MoraleTracker — Anota en cada CombatAIState enemigo los sucesos que bajan la moral (IA-4a).
##
## Solo REGISTRA, con identidad "<tipo>:<id_origen>": no evalúa ni decide (eso es MoraleModel
## en el turno de cada enemigo). Lo crea y lo desconecta CombatProductionScene.
##
## Una muerte puede terminar el combate a mitad de la emisión: tras detach() los manejadores
## no hacen nada (Godot puede llamarlos todavía en la emisión en curso).

var _context: CombatAIContext = null
var _connected: bool = false
## character_damaged no identifica el golpe: cada golpe grande recibe un número propio.
var _hit_counter: int = 0


func setup(context: CombatAIContext) -> void:
	_context = context
	if _connected:
		return
	EventBus.character_died.connect(_on_character_died)
	EventBus.character_damaged.connect(_on_character_damaged)
	_connected = true


## Desconecta y suelta el contexto. Idempotente.
func detach() -> void:
	_context = null
	if not _connected:
		return
	if EventBus.character_died.is_connected(_on_character_died):
		EventBus.character_died.disconnect(_on_character_died)
	if EventBus.character_damaged.is_connected(_on_character_damaged):
		EventBus.character_damaged.disconnect(_on_character_damaged)
	_connected = false


func is_attached() -> bool:
	return _connected


## Muerte de un enemigo: la anotan los demás enemigos en pie. La del líder cuenta como
## `leader_died` y no además como `ally_died`.
func _on_character_died(character_id: String) -> void:
	if _context == null or Combat.get_side(character_id) != CombatTags.SIDE_ENEMY:
		return
	var kind: String = MoraleModel.EVENT_ALLY_DIED
	var definition: CharacterDefinition = null
	if Characters.has_entity(character_id):
		definition = Characters.get_character_definition(character_id)
	if definition != null and definition.is_leader:
		kind = MoraleModel.EVENT_LEADER_DIED
	var event_id: String = "%s:%s" % [kind, character_id]

	for entity_id in _context.get_state_ids():
		if entity_id == character_id or not _is_standing_enemy(entity_id):
			continue
		_context.get_state(entity_id).processed_morale_events[event_id] = true


## Golpe grande: solo para el golpeado y solo si sobrevive.
func _on_character_damaged(character_id: String, damage: float, current_hp: float) -> void:
	if _context == null or current_hp <= 0.0 or not _context.has_state(character_id):
		return
	if Combat.get_side(character_id) != CombatTags.SIDE_ENEMY or not Resources.has_entity(character_id):
		return
	var state: CombatAIState = _context.get_state(character_id)
	var health: ResourceState = Resources.get_resource_state(character_id, "health")
	if health == null or not MoraleModel.is_big_hit(state.profile.morale, damage, health.max_effective):
		return
	_hit_counter += 1
	state.processed_morale_events["%s:%d" % [MoraleModel.EVENT_BIG_HIT, _hit_counter]] = true


func _is_standing_enemy(entity_id: String) -> bool:
	if Combat.get_side(entity_id) != CombatTags.SIDE_ENEMY or Combat.is_fled(entity_id):
		return false
	return Resources.has_entity(entity_id) and Resources.get_resource_amount(entity_id, "health") > 0.0

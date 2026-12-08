extends Node
## CombatLootSpawner — Botín de combate (Spike 25e)
## Singleton: /root/CombatLootSpawner
##
## Responsabilidad: tirar las tablas de botín de los enemigos abatidos al ganar y entregar al
## jugador lo que elija recoger. No crea objetos de mundo (antes se escribía la tabla en la
## definición compartida `loot_bag_01`, que servía a todas las bolsas por igual).
##
## Fuentes de verdad:
##   _enemy_definitions  → todos los participantes del encuentro (de ExplorationController)
##   _defeated_enemies   → solo los que realmente murieron (de EventBus.enemy_defeated);
##                         los que huyen no sueltan nada
##
## La tirada ocurre aquí, en core, al llegar combat_result_ready con victoria: la interfaz
## nunca consume RNG. La vista toma el resultado con take_rolled_loot().

const PLAYER_ID := "player"
const GOLD_ID := "gold"
const OUTCOME_VICTORY := "victory"

var _enemy_definitions: Dictionary = {}
var _defeated_enemies: Array[String] = []
## [{item_id: String, quantity: int}], con las líneas iguales ya sumadas.
var _rolled_loot: Array[Dictionary] = []


func _ready() -> void:
	if EventBus:
		EventBus.combat_result_ready.connect(_on_combat_result_ready)
		EventBus.enemy_defeated.connect(_on_enemy_defeated)
	print("[CombatLootSpawner] Initialized")


func register_combat_enemies(enemy_definitions: Dictionary) -> void:
	_enemy_definitions = enemy_definitions.duplicate()
	_defeated_enemies.clear()
	_rolled_loot.clear()
	print("[CombatLootSpawner] Registered %d enemy definitions" % _enemy_definitions.size())


## Entrega y vacía el botín tirado en la última victoria. Sin victoria, lista vacía.
func take_rolled_loot() -> Array[Dictionary]:
	var taken: Array[Dictionary] = _rolled_loot.duplicate(true)
	_rolled_loot.clear()
	return taken


## Entrega un objeto (o el oro) al jugador. false si no cabe o no existe.
func deliver(item_id: String, quantity: int) -> bool:
	if quantity < 1:
		return false
	if item_id == GOLD_ID:
		return Resources.add_resource(PLAYER_ID, GOLD_ID, float(quantity)) > 0.0
	if not Items.has_item(item_id):
		push_warning("[CombatLootSpawner] Item not in registry: %s" % item_id)
		return false
	return Inventory.add_item(PLAYER_ID, item_id, quantity)


func _on_enemy_defeated(enemy_id: String) -> void:
	if not _enemy_definitions.has(enemy_id):
		return
	if enemy_id not in _defeated_enemies:
		_defeated_enemies.append(enemy_id)
		print("[CombatLootSpawner] Defeat registered: %s (total: %d)" % [enemy_id, _defeated_enemies.size()])


## Llega antes de combat_ended. Solo la victoria da botín.
func _on_combat_result_ready(result: Dictionary) -> void:
	_rolled_loot.clear()
	if String(result.get("outcome", "")) == OUTCOME_VICTORY:
		_roll_loot()
	_defeated_enemies.clear()


func _roll_loot() -> void:
	var totals: Dictionary = {}
	var order: Array[String] = []
	for enemy_id in _defeated_enemies:
		var def_id: String = _enemy_definitions.get(enemy_id, "enemy_base")
		var table: LootTableDefinition = _table_for(def_id)
		if table == null:
			continue
		for entry in table.entries:
			if randf() > entry.chance:
				continue
			if not totals.has(entry.item_id):
				totals[entry.item_id] = 0
				order.append(entry.item_id)
			totals[entry.item_id] += entry.quantity
	for item_id in order:
		_rolled_loot.append({"item_id": item_id, "quantity": totals[item_id]})
	print("[CombatLootSpawner] Loot rolled: %d lines from %d defeated enemies" % [_rolled_loot.size(), _defeated_enemies.size()])


func _table_for(def_id: String) -> LootTableDefinition:
	var char_def: CharacterDefinition = Characters.get_definition(def_id)
	if char_def == null:
		push_warning("[CombatLootSpawner] No CharacterDefinition for: %s" % def_id)
		return null
	if char_def.loot_table_id.is_empty():
		return null
	return WorldObjects.get_loot_table(char_def.loot_table_id)

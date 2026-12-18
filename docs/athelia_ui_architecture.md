# Athelia — Guía de Arquitectura UI
 
Estado vigente del patrón MVVM, el Design System y las pantallas. La historia de
cada spike vive en `athelia_historial_spikes.md` y en `docs/spike_N.md`.
 
## Índice
 
1. Filosofía general
2. Patrón MVVM simplificado
3. Estructura de archivos
4. Ciclo de vida
5. Contrato del ViewModel
6. Contrato de la View
7. Cómo crear un nuevo panel UI
8. Reglas que no se rompen
9. Antipatrones conocidos
10. Design System (`UIPanel`, `UIButton`, fila de lista, `UISlot`, `TitleBackdrop`)
11. Contrato de pantalla y resolución de referencia
12. Contextos de apertura (inventario, Party)
13. Referencia de pantallas existentes
---
 
## Filosofía general
 
- **La View no decide nada.** Renderiza el estado del ViewModel y traduce input en llamadas al ViewModel.
- **El ViewModel no renderiza nada.** Gestiona estado, coordina sistemas y expone datos listos para pintar.
- **Los sistemas core son invisibles para la View.** `Inventory`, `Equipment`, `Characters`, `Resources`, `Dialogue`, `Party`… nunca se tocan desde el `.gd` de la View.
- **El azar no vive en la interfaz.** Ni la View ni el ViewModel consumen RNG: lo que se sortea (botín, tiradas) se resuelve en core y la interfaz solo lo presenta (Spike 25e).
---
 
## Patrón MVVM simplificado
 
```
SISTEMAS CORE (Inventory, Equipment, Resources, Dialogue, Party...)
        │ EventBus signals
        ▼
VIEWMODEL (nombre_viewmodel.gd)
  - enum de estados, data classes (snapshots para la View)
  - escucha EventBus → actualiza estado
  - datos públicos (read-only para la View)
  - signal changed(reason: String)
  - intenciones: request_X(), select_X()
        │ changed(reason)
        ▼
VIEW (nombre_panel.gd / nombre_screen.gd)
  - @onready de nodos del .tscn
  - _on_vm_changed(reason) → match → _render_X()
  - input del jugador → _vm.request_X()
  - nunca accede a sistemas core
```
 
---
 
## Estructura de archivos
 
```
ui/nombre_pantalla/
├── nombre_viewmodel.gd     ← lógica y estado
├── nombre_panel.gd         ← renderizado y input
└── nombre_panel.tscn       ← estructura de nodos
```
 
| Tipo | Ejemplo |
|------|---------|
| ViewModel | `inventory_viewmodel.gd` (`class_name InventoryViewModel`) |
| View script / scene | `inventory_ui.gd` / `inventory_ui.tscn` |
 
---
 
## Ciclo de vida
 
```
SceneOrchestrator
  → instancia el .tscn y lo añade al árbol (_ready())
      → la View crea el ViewModel como hijo: add_child(_vm)
      → el ViewModel se conecta al EventBus en su _ready()
      → la View se conecta a _vm.changed
  → SceneOrchestrator llama open() o show_X_direct() en la View
      → la View delega a _vm.open() / _vm.init_with_snapshot()
          → el ViewModel emite changed("opened") → la View renderiza
 
Al cerrar:
  → la View llama _vm.request_close() → changed("closed") → visible = false
  → SceneOrchestrator (o quien la instanció) hace queue_free() al recibir `closed`
      → el ViewModel muere como hijo; señales desconectadas
```
 
**Regla crítica:** el ViewModel es siempre hijo de la View. Nunca autoload ni referencia externa.
 
### Caso especial: MainMenuScreen (Main Scene persistente)
 
No la instancia `SceneOrchestrator`; arranca directamente y nunca se destruye.
 
```
_ready() → crea MainMenuViewModel como hijo (su _ready aplica GameSettings) → conecta botones y OptionsPanel.closed → _vm.open() → changed("main")
 
Nueva partida:  _vm.request_new_game() → changed("transitioning") → await process_frame
                → GameLoop.enter_character_creation()
Cargar partida: _vm.request_load_game() → SaveManager.load_game("quicksave")
                → GameLoop.enter_post_load_state(): escena narrativa guardada si la hay, si no EXPLORATION
Volver a MENU desde cualquier estado: EventBus.game_state_changed(MENU)
                → _on_game_state_changed() → open() → changed("main")
```
 
**Regla derivada:** el ViewModel de una View que es Main Scene persistente **debe** escuchar `EventBus.game_state_changed` en su `_ready()` y reaccionar al entrar y al salir de su estado. Puede volver a ese estado por un camino que no pasa por su código (sin el listener se quedaba para siempre en `TRANSITIONING`). Spike 24: además, si `GameLoop` rechaza la transición pedida (su `current_game_state` no cambia) nadie emite `game_state_changed`, así que el ViewModel vuelve por sí mismo a su estado (`MAIN`).

**Spike 23:** (1) el orden de arranque importa: el `_ready()` del ViewModel aplica lo guardado (`GameSettings.apply_saved()`) y puede encolar una carga pendiente, y el `open()` de la View se ejecuta antes de esa carga diferida. (2) `_input` de la View consume `ui_cancel` solo en `OPTIONS`, `CREDITS` y `CONFIRM_QUIT` (equivale a Volver); en la principal, `HIDDEN` y `TRANSITIONING` no hace nada ni consume, porque un `CanvasLayer` oculto sigue recibiendo `_input`. (3) La View no toca `AudioServer`, `DisplayServer` ni `TranslationServer`: las opciones viven en `OptionsViewModel`. (4) Al cambiar el idioma se retraducen todos los textos en `NOTIFICATION_TRANSLATION_CHANGED` (también los de paneles ocultos), sin recargar escenas ni cerrar el panel.
 
`DEFEAT` no transiciona directo a `CHARACTER_CREATION`. Desde el Spike 14, Game Over lleva al menú principal y `SessionReset` deja la sesión limpia (pasar por `MENU` por sí solo no limpia nada: lo hace `SceneOrchestrator._handle_main_menu()` + `SessionReset`).
 
---
 
## Contrato del ViewModel
 
### Estructura mínima
 
```gdscript
class_name MiPantallaViewModel
extends Node
 
# 1. Enum de estados. NUNCA "SceneState" (clase nativa del motor): usar PanelState u otro.
enum PanelState { HIDDEN, SHOWING }
 
# 2. Señal única hacia la View
## Razones: "opened" → todo · "datos" → sección · "closed" → ocultar
signal changed(reason: String)
 
# 3. Estado público: lo lee la View, nunca lo escribe
var state: PanelState = PanelState.HIDDEN
 
# 4. _ready(): conectar al EventBus
func _ready() -> void:
    EventBus.alguna_señal.connect(_on_alguna_señal)
 
# 5. Intenciones llamadas desde la View
func open() -> void: ...
func request_close() -> void: ...
 
# 6. Callbacks del EventBus: privados
func _on_alguna_señal(...) -> void: ...
```
 
**Regla derivada:** una razón nueva de `changed()` gana su caso en la View **en el mismo cambio**. Un ViewModel validado con fixtures aisladas no garantiza que la View lo consuma.
 
### `await` en el ViewModel
 
Única excepción permitida: `await get_tree().process_frame` antes de una transición de escena, para que la View procese `"transitioning"` y deshabilite botones. Nunca `await` en la View.
 
### Data classes
 
Clases internas ligeras para snapshots (`SlotData`, `ColumnData`…). Una data class en **fichero propio con `class_name`** nunca se autorreferencia por nombre en sus factory methods: usar `new()` a secas (GDScript no lo resuelve y rompe la resolución del tipo en otros ficheros). Las clases internas anidadas no tienen este problema.
 
```gdscript
static func from_dict(data: Dictionary) -> NarrativeSceneOutcome:
    var outcome := new()      # no NarrativeSceneOutcome.new()
```
 
Un campo nuevo en una data class necesita declaración + asignación en `from_dict()` + lectura en el registry/parser (que a veces construye campo a campo), todo en el mismo cambio.
 
### Composición de ViewModels
 
Cuando una pantalla necesita todo un ViewModel existente más estado propio, el nuevo **compone** al existente como hijo (no se duplica ni se fusiona). Ejemplo: `CombatArenaViewModel` compone `CombatHudViewModel` como `action_menu` y `CombatOrderViewModel` como `order`. La View se conecta a **las señales `changed` de todos** (`_vm.changed`, `_vm.action_menu.changed`, `_vm.order.changed`); olvidar la segunda no da error, solo deja sin renderizar la parte compuesta.
 
### Tipado estricto
 
Nunca `:=` con `.get()` de diccionarios ni con nulos potenciales (infiere `Variant`; warnings = errores):
 
```gdscript
var used: int = snapshot.get("slots_used", 0)    # no: var used := snapshot.get(...)
```
 
---
 
## Contrato de la View
 
```gdscript
extends CanvasLayer          # o Control
class_name MiPantalla
 
@onready var mi_label: Label = %MiLabel       # nodos por nombre único
var _vm: MiPantallaViewModel = null
 
func _ready() -> void:
    visible = false
    _vm = MiPantallaViewModel.new()
    _vm.name = "ViewModel"
    add_child(_vm)
    _vm.changed.connect(_on_vm_changed)
 
func _on_vm_changed(reason: String) -> void:
    match reason:
        "opened": _render_todo()
        "closed": visible = false
        _: push_warning("[MiPantalla] Razón desconocida: %s" % reason)
 
func open() -> void:
    _vm.open()
```
 
- **Feedback temporal:** `SceneTreeTimer` con referencia (desconectar el anterior antes de crear otro) o un `Timer` hijo; nunca `await` en la View.
- **Textos:** siempre `tr("CLAVE")`, asignados por código (`_setup_static_text()`); labels y botones vacíos en el `.tscn`. Claves en el `.csv` de la pantalla, formato `PANTALLA_ELEMENTO`.
---
 
## Cómo crear un nuevo panel UI
 
1. **Carpeta** `ui/nombre_pantalla/`.
2. **Diseñar el ViewModel** antes de codificar: estados (enum), datos y data classes, señales del EventBus que escucha, intenciones `request_X()`, razones de `changed()` documentadas.
3. **Implementar el ViewModel** (`nombre_viewmodel.gd`) según el contrato.
4. **Crear el `.tscn`** con `%UniqueNames`; sin lógica en el inspector. Si puede mostrar texto largo real, anclar el contenedor raíz a un tamaño explícito desde el principio.
5. **Implementar la View** (`nombre_panel.gd`) según el contrato.
6. **Registrar en `SceneOrchestrator`** si es overlay (`const OVERLAY_X := "res://ui/..."` + handler o `open_X()`). Si necesita su propio `GameState`, el `id` de datos viaja por `_pending_context` (`GameLoop.request_state_change(state, {"id": ...})`) y se lee en `_on_game_state_changed()` igual que `dialogue_id`/`shop_id`.
7. **Claves de localización** en el `.csv` de la pantalla (alta manual en Project Settings → Localization → Translations; tras crear un `class_name` o un CSV nuevo, abrir el editor una vez antes de ejecutar las pruebas).
---
 
## Reglas que no se rompen
 
| Regla | Motivo |
|-------|--------|
| La View nunca accede a sistemas core | Acoplamiento |
| El ViewModel nunca instancia nodos | Es lógica de presentación |
| `changed(reason)` es la única señal del VM hacia la View | Menos acoplamiento View↔VM |
| El ViewModel es siempre hijo de la View | Muere con ella; señales se desconectan solas |
| Sin `await` en la View; en el VM solo antes de cambiar escena | Bloquea el estado |
| Sin flags implícitos en la View | El estado es el enum del ViewModel |
| Tipado estricto | Warnings tratados como errores |
| Sin `static` en funciones de autoload | Son instancias |
| Variables que no colisionan con propiedades de Node (`btn_size`, no `size`; ni `scale`/`position` como locales en scripts de `Control`) | `SHADOWED_VARIABLE_BASE_CLASS` es error |
| El enum de estados nunca se llama `SceneState` | Colisiona con clase nativa |
| `class_name` en fichero propio sin autorreferencia en factories | Ver «Data classes» |
| Textos siempre vía `tr()`; labels vacíos en el `.tscn` | Localización |
| ViewModel de Main Scene persistente escucha `game_state_changed` | Puede volver a su estado por un camino externo |
| Contenedor raíz con texto largo real lleva tamaño/anclaje explícito | Sin él, el autowrap no tiene ancho |
| Razón nueva de `changed()` = caso nuevo en la View, mismo cambio | Si no, cae en `_:` sin error |
| Overlay/subpantalla anidable expone `closed`, nunca depende de `tree_exiting` | Ninguna pantalla se auto-libera |
| `_unhandled_input()` que dispara overlays comprueba `GameLoop.is_input_blocked()` | Si no, procesa el evento en cualquier `GameState` |
| Opción visual nueva de un componente compartido del DS entra apagada por defecto | Ninguna pantalla cambia de aspecto sin decisión explícita |
| Un overlay del orquestador que expone `closed` tiene su oyente en `SceneOrchestrator` | Con slot único, una pantalla oculta pero no liberada hace que la siguiente tecla la destruya en vez de abrir una nueva |
| Con un overlay abierto, la tecla del propio overlay lo cierra y la de otro overlay ligero se ignora (`_handle_overlay_toggle`); una pantalla anidada visible consume la tecla que cierra a su padre | Con slot único, cualquier `open_*` destruía el overlay abierto (y el menú con su subpantalla) |
| Un payload de arrastre lleva el dueño del slot de origen (`owner_id`) | Con copias en varios inventarios, deducirlo toma el equivocado |
| Mover ítems entre inventarios comprueba antes que el destino admite la pila | `Inventory.add_item` devuelve `true` aunque sobrescriba o recorte |
| Un cálculo de presentación que comparten dos pantallas vive en un helper (`ItemDetailBuilder`), no en un ViewModel | Sin duplicar, y sin referencia circular entre ViewModels |
| Una operación compuesta valida todo antes de mover nada y revierte si falla | `Equipment` e `Inventory` son independientes |
| Una señal global de cierre se protege por el `GameState` de origen | Si algo abre esa pantalla como sub-overlay, la señal global destruiría el contexto anidado (p. ej. `_on_dialogue_ended()` solo actúa en `GameState.DIALOGUE`) |
| Ni la View ni el ViewModel consumen RNG: lo sorteado se resuelve en core y la interfaz lo presenta | Una tirada en la interfaz depende del orden de pintado y rompe el determinismo del banco de pruebas (botín, Spike 25e) |
| Un ViewModel no modifica una definición compartida de un registry (`Resource` de `Characters`, `Items`…) para anotar estado de un uso concreto | Todos los que la comparten ven el cambio |
 
---
 
## Antipatrones conocidos
 
### ❌ Acceso a sistemas core o lógica de negocio en la View
 
```gdscript
# MAL
func _on_slot_clicked(item_id: String) -> void:
    if Items.get_item(item_id).item_type == "EQUIPMENT":
        Equipment.toggle_equipment("player", item_id)
 
# BIEN: la View solo comunica la intención
func _on_slot_clicked(item_id: String) -> void:
    _vm.request_slot_action(item_id)
```
 
### ❌ La View construye su propio payload de evento
 
`combat_arena_panel.gd` armaba a mano `player_action_requested` (hoy `combat_action_requested`) sin `"target"`, saltándose `PlayerCombatController`, único dueño del objetivo actual (error «No target specified»). Si un dato derivado ya tiene un dueño único, cualquier punto de entrada nuevo llama a su API pública (`controller.request_skill(skill_id)`, `request_target(id)`); nunca reconstruye el estado por su cuenta.
 
Relacionado: el orden de conexión de dos nodos distintos a la misma señal no está garantizado. Quien necesita el estado ya resuelto de otro nodo en el mismo instante lo consulta directamente (`get_current_target()`), no se fía de recibir su señal derivada a tiempo.

Mismo principio para el objetivo caduco: `PlayerCombatController` excluye a los `FLED` de su lista con `Combat.is_fled()` y la reasigna al morir o huir el objetivo actual (`character_died`, `enemy_fled`). Releer la lista de `GameLoop` en el manejador de `enemy_fled` no basta, porque la retirada ocurre después de la señal (IA-0c).
 
### ❌ Transferir antes de validar, o mover sin poder deshacer
 
```gdscript
# MAL: el ítem ya cambió de dueño cuando se descubre que el slot no lo admite
func request_equip_drop(slot_id, item_id, target_entity):
    if not Inventory.has_item(target_entity, item_id):
        _transfer_item(_find_item_owner(item_id), target_entity, item_id)
    if not Equipment.can_equip_in_slot(target_entity, item_id, slot_id):
        return "PARTY_ERROR_WRONG_SLOT"
 
# BIEN: validar todo antes; si un paso falla, deshacer; un único mensaje al final
func request_equip_drop(slot_id, item_id, target_entity, from_entity):
    if not Equipment.can_equip_in_slot(target_entity, item_id, slot_id):
        _set_feedback(...); return                 # nada se movió
    var was_equipped := Equipment.is_item_equipped(from_entity, item_id)
    _suppress_feedback = true
    if was_equipped: Equipment.unequip_item(from_entity, item_id)
    if not _transfer_item(from_entity, target_entity, item_id):
        if was_equipped: Equipment.equip_item(from_entity, item_id)
        return
    if not Equipment.equip_item(target_entity, item_id):
        _transfer_item(target_entity, from_entity, item_id)   # revertir
        if was_equipped: Equipment.equip_item(from_entity, item_id)
        return
```
 
`EquipmentManager` no consulta el inventario y `InventorySystem` no toca el equipo: quien mueve ítems entre entidades es quien debe desequipar. Una operación compuesta emite varios eventos intermedios: se suprimen durante la operación y sale un solo mensaje al final.
 
### ❌ Dar por buena una escritura que devuelve `true`

`Inventory.add_item` devuelve `true` en tres casos que pierden datos: el destino ya tiene un ítem **no apilable** (sobrescribe la instancia), la pila supera `max_stack` (recorta) y el ítem lleva `custom_state` (el destino nace sin él). Como `_transfer_item` solo hace rollback si recibe `false`, nunca se dispara. La pre-validación va en el ViewModel antes de mover nada (`existing.can_stack_with(source)` y `existing.quantity + qty <= max_stack`), y tras mover se comprueba la cantidad resultante. (El botín del resumen de combate usa `CombatLootSpawner.deliver()`, que no valida capacidad: el estado «No cabe» solo salta si el alta falla.)
 
### ❌ Deducir el origen de un arrastre buscando el ítem en los inventarios
 
```gdscript
# MAL: con el mismo ítem en varias mochilas, siempre toma el del jugador
func _find_item_owner(item_id: String) -> String:
    if Inventory.has_item("player", item_id): return "player"
 
# BIEN: el slot declara su dueño (id opaco) y viaja en el payload
slot.owner_id = column.entity_id
# UISlot: { "item_id", "source", "owner_id" } → slot_item_dropped(slot, item_id, from_owner_id)
```
 
El componente del DS no interpreta `owner_id` ni accede a sistemas: lo transporta.
 
### ❌ Estado de selección en la View (y acciones destructivas escondidas)

La vista antigua del Loadout guardaba `_selected_slot_id`, lo limpiaba tras una asignación rechazada **sin repintar** (la pantalla seguía mostrando la selección vieja) y vaciaba un slot con un segundo clic sobre él, sin aviso. Correcto: `selected_slot_id` es estado público del ViewModel, solo cambia con `request_select_slot()` y se anuncia con `changed("selection")`; un error no limpia la selección; vaciar es un botón explícito («Vaciar slot»), y un clic en el slot seleccionado solo deselecciona.

Si el clic nace en un nodo que el repintado va a destruir (tarjetas de la lista), el repintado se **difiere** (`call_deferred`): liberar el nodo desde su propia señal de clic corrompe el procesado del evento.
 
### ❌ Flag implícito de estado
 
```gdscript
var _buttons_refreshed_by_state: bool = false     # MAL: ¿qué significa?
enum PanelState { HIDDEN, SHOWING, WAITING, SHOWING_RESULT }   # BIEN
```
 
### ❌ `await` en la View
 
Usar un `SceneTreeTimer` con referencia (o un `Timer` hijo), desconectando el anterior antes de crear el nuevo.
 
### ❌ ViewModel de Main Scene persistente sin listener de EventBus
 
Ver «Caso especial: MainMenuScreen». Solo aplica a Views que son Main Scene; en overlays instanciados por `SceneOrchestrator` el ciclo de vida ya lo resuelve.
 
### ❌ Panel sin tamaño fijo con texto largo
 
Sin ancho ni anclaje, el `Control` se dimensiona al contenido y el `autowrap_mode` del `Label` nunca tiene ancho contra el que envolver; con líneas cortas de prueba no se nota, con un párrafo real el panel se desborda. Anclar a tamaño explícito (anclas relativas u offsets).
 
`grow_vertical` por defecto es END (1); para que un desbordamiento ocasional crezca **hacia arriba** hay que escribir `grow_vertical = 0` (BEGIN), como en el panel narrativo (anclas `0.04 / 0.66 / 0.96 / 0.96`).
 
Pero si el contenido variable es la norma (número de opciones, longitud de una lista), mejor un `ScrollContainer` alrededor para que el panel conserve su tamaño anclado. Un `PanelContainer` no se encoge por debajo del mínimo de sus hijos. Además, `ScrollContainer` + `size_flags_vertical = 3` junto a otro hijo expansivo reparte el hueco a partes iguales: hay que reservar la altura natural con `custom_minimum_size` y dejar el scroll solo como red de seguridad (`DialoguePanel`).
 
### ❌ `TextureRect` de contenido con `expand_mode` por defecto
 
```
# MAL: EXPAND_KEEP_SIZE → el mínimo es el tamaño de la textura; una imagen real
# de 1376×768 empuja al contenedor fuera de pantalla (stretch_mode no lo evita)
# BIEN
expand_mode = 1        # IGNORE_SIZE
stretch_mode = 6       # KEEP_ASPECT_COVERED para fondos a pantalla completa
mouse_filter = 2       # IGNORE: un fondo no debe tragarse clics
```
 
### ❌ Texto claro sobre imagen sin contorno, o velo calibrado «a ojo»
 
El velo se calibra contra la luminosidad **real** de las imágenes (no contra el prompt con el que se generaron), desde tokens (`COMBAT_BACKGROUND_SCRIM_ALPHA`), y todo texto pintado directamente sobre una imagen lleva contorno (`TEXT_OUTLINE_SIZE`, `COLOR_TEXT_OUTLINE`).
 
### ❌ Razón de `changed()` nueva sin consumidor en la View
 
Cae en el `_:` por defecto: solo un `push_warning`, y la pantalla no se actualiza. Pasó con `"streak_progress"` (el test probaba el ViewModel con fixtures sin View real). También por despliegue parcial (ViewModel nuevo con View antigua): se diagnostica por el número de línea del rastreo.
 
### ❌ Botón con foco en una pantalla que usa Tab u otras teclas de navegación

Un botón pulsado con el ratón conserva el foco y Godot gasta Tab en pasar al siguiente antes de `_unhandled_input`. En pantallas con atajos así, `focus_mode = FOCUS_NONE`; con `UIButton` se fija **después** de `add_child()`, porque su `_ready()` pone `FOCUS_ALL`. Un botón de una lista que no debe robar el foco al botón por defecto (los «Recoger» del resumen de combate) también va con `FOCUS_NONE`. Y un parámetro de una subclase de `Button` no se llama `text` (sombrea la propiedad).

### ❌ Overlay/subpantalla anidable sin señal `closed` propia
 
```gdscript
# MAL: asume que la subpantalla se libera sola
_subscreen.tree_exiting.connect(_on_subscreen_closed)
 
# BIEN: prioriza closed; tree_exiting solo como fallback con aviso
if _subscreen.has_signal("closed"):
    _subscreen.closed.connect(_on_subscreen_closed)
else:
    push_warning("%s no expone 'closed'" % scene_path.get_file())
    _subscreen.tree_exiting.connect(_on_subscreen_closed)
 
func _on_subscreen_closed() -> void:
    _subscreen.queue_free()      # nadie más lo hace
    _subscreen = null
    visible = true
```
 
Ninguna pantalla del proyecto se auto-libera en su cierre (solo `visible = false`): sin `closed`, anidar un segundo nivel deja las capas colgadas e invisibles, indistinguible de un crash. Toda pantalla anidable emite `closed` junto a su `visible = false`; quien la instancia hace `queue_free()`.
 
### ❌ Redimensionar un Control cuyo contenido usa offsets fijos
 
`UICombatToken` ancla sus hijos con desplazamientos absolutos calculados para 96×144 (`BASE_SIZE`). Forzar un `.size` menor descoloca el contenido. Correcto: un `Control` envoltorio que el `Container` redimensiona, y `.scale` sobre el componente, que nunca cambia de tamaño real.
 
### ❌ Rellenar el padre con `set_anchors_preset(PRESET_FULL_RECT)`

```gdscript
# MAL: cambia las anclas pero conserva el tamaño actual; un Control creado por
# código nace con tamaño 0 y se queda en una esquina (el resumen de combate salió
# arriba a la izquierda y con las secciones vacías)
panel.set_anchors_preset(Control.PRESET_FULL_RECT)

# BIEN: anclas y offsets a la vez
panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
```

Vale para cualquier `Control` creado por código que deba llenar a su padre (velo, `CenterContainer`, vista a pantalla completa). Se ve con la pantalla abierta, no en el Output.

### ❌ Centrar un panel de tamaño variable con `set_anchors_and_offsets_preset(…, PRESET_MODE_MINSIZE)`

```gdscript
# MAL: calcula los offsets con el mínimo PROVISIONAL del momento y los deja
# congelados; si el contenido crece después (o un texto con autowrap se mide
# con poco ancho), el panel queda descentrado o se estira en vertical
panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)

# BIEN: anclas al centro + crecimiento a ambos lados + offsets a 0; el tamaño
# sigue al contenido
panel.set_anchors_preset(Control.PRESET_CENTER)
panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
panel.grow_vertical = Control.GROW_DIRECTION_BOTH
panel.offset_left = 0.0; panel.offset_top = 0.0; panel.offset_right = 0.0; panel.offset_bottom = 0.0
```

El ancho se fija con `custom_minimum_size.x` (fracción de la pantalla con tope). Un `Label` con `autowrap` dentro de un modal corto no lo necesita: si se mide antes de recibir su ancho da un mínimo desproporcionado (el «panel que se estira» de la pantalla de inicio).

### ❌ Nodo hijo colgado del padre equivocado en un `PanelContainer`
 
Un `PanelContainer` (y `UIPanel`) apila **todos** sus hijos en el mismo rectángulo: un nodo mal anidado no da error, se dibuja encima. El contenido de un panel va dentro de un único `VBoxContainer`/`HBoxContainer`, y al montar escenas a mano se verifica el padre de cada nodo.
 
---
 
## Design System
 
### `UIPanel` — variantes
 
| Variante | Qué es | Consumidores |
|---|---|---|
| `DEFAULT` | Fondo `COLOR_PANEL` con borde, padding 16 | Character Creation, Diálogo, Narrativa, cabeceras y filas de la tienda |
| `POPUP` | `COLOR_PANEL_ALT`, borde de foco, padding 8 | ninguno |
| `OVERLAY` | Fondo **opaco** (`COLOR_BG` oscurecido un 20 %, alfa 1,0), sin borde, padding 24 | Tienda, Inventario, Party, Loadout, Árbol de habilidades, Menú del jugador, Opciones/Créditos/Confirmar del menú principal |
 
### `UIPanel` — marco decorativo (opt-in)
 
`decorative_frame` (false por defecto) dibuja doble filete + cuatro esquineras sobre el fondo.
 
| Propiedad | Por defecto | Descripción |
|---|---|---|
| `decorative_frame: bool` | `false` | Activa el marco; cualquier variante lo admite |
| `corner_texture: Texture2D` | `null` | Sin asignar usa `UITokens.FRAME_CORNER_TEXTURE_PATH` (64×64); solo si tampoco carga, se dibujan los filetes sin esquinas y avisa una vez por ejecución |
 
- Se dibuja con `_draw()` sobre el propio panel (un `StyleBoxFlat` solo admite un borde de un color): tres `draw_rect` concéntricos + cuatro `draw_texture` con `draw_set_transform(esquina, rotación)`.
- Con el marco activo el panel anula su borde y `corner_radius`.
- Con `padding = -1` y marco, el padding efectivo no baja de `FRAME_MIN_PADDING` (16). Un `padding` explícito (≥ 0) nunca se modifica.
- `decorative_frame` y `corner_texture` tienen setter y reaplican estilo y redibujan en runtime. Los setters de `@export` corren **antes de `_ready()`**: protegerlos con `is_node_ready()`.
- Para activarlo: inspector de la instancia, grupo «Marco decorativo (Spike 9)», marcar `Decorative Frame` y **guardar la escena**. Sin cambios de script. Si «no cambia nada», un `print` en `_ready()` distingue «el script no carga» de «el flag no está activo en esa instancia».
- Tokens: `COLOR_FRAME_OUTER/FILLET/INNER`, `FRAME_OUTER/FILLET/INNER_WIDTH`, `FRAME_GAP`, `FRAME_MIN_PADDING`, `FRAME_CORNER_TEXTURE_PATH`. Arte en `ui/design_system/assets/frames/`.
- Activado en: panel narrativo, diálogo, tienda, inventario, Party, Loadout, árbol de habilidades, menú del jugador y subpaneles del menú principal.
### `UIButton` — modo solo icono (opt-in)
 
| Opción | Efecto |
|---|---|
| `min_square: int = 0` | `> 0` = botón de solo icono, cuadrado de ese lado en px y relleno mínimo (`SPACE_XS`). `0` = comportamiento normal |
| `icon_backdrop: bool = false` | Solo con `min_square > 0`: disco oscuro semitransparente con borde de foco; hover/pressed lo hacen más opaco |
 
- `variant`, `btn_size`, `min_square` e `icon_backdrop` se fijan **antes de `add_child()`**: `UIButton` los lee en `_ready()` y fuerza `custom_minimum_size.y`.
- Para solo icono: vaciar `text` y pasar el nombre a `tooltip_text`. Sin `icon_path` válido sigue siendo un botón de texto (fallback sin código extra).
- Un icono claro sobre fondo claro no destaca solo: el disco oscuro lo resuelve; en arte nuevo, interior más oscuro.
- `UICombatToken` está acoplado al combate y no sirve como icono de mapa.
### Fila de lista: `ShopItemSlot`
 
Patrón reutilizable: `[icono opcional] [nombre] [xN] [precio] [botón]`.
 
- Raíz `PanelContainer` con script que `extends UIPanel` (`DEFAULT`); fija `padding = SPACE_XS` **antes** de `super._ready()`. Alto 40 px, suelo de anchura 380 px (un `Label` con elipsis tiene anchura mínima 0).
- Contrato: `setup(item_data, buy_mode)` **después** de `add_child()`; señal `item_clicked(item_id, is_buy)`; `set_busy(bool)` bloquea la acción durante una transacción y nunca habilita lo que la fila no permite. No se comprueban métodos por nombre.
- Estados con tokens, sin `modulate`: no asequible (precio `COLOR_DANGER_SOFT`, botón deshabilitado, tooltip), no disponible (`TEXT_MUTED`).
- Préstamo: la clave `"is_loan"` cambia el precio por «Préstamo» (`COLOR_INFO`) y el botón por «Tomar»; en venta queda bloqueado.
- `%IconRect` oculto hasta que la entrada traiga `"icon"` (`Texture2D`).
- Hover: `BG_RAISED` + `BORDER_ACCENT`; `mouse_exited` llega también al entrar en un hijo, así que solo es salida si el ratón ya no está dentro de `get_global_rect()`.
- Listas: `VBoxContainer` en `ScrollContainer` (`horizontal_scroll_mode = DISABLED`); al reconstruir, `remove_child()` antes de `queue_free()`; mensajes con altura reservada: vaciar el texto en lugar de ocultar el `Label`.
### `UIResourceBar` — uso desde una View MVVM (19b)

- La View llama a `set_values(current, max)` con lo que le da el ViewModel. `bind()` se conecta a `Resources` por sí misma: accede al juego y no se usa desde una View MVVM.
- El relleno va anclado a izquierda y alto, y su ancho se ajusta con `offset_right` (un control con anclas opuestas distintas ignora `size`). Se recalcula al cambiar de tamaño la barra; el primer valor se pinta sin animar y cada refresco cancela el tween anterior.
- Alto `RESOURCE_BAR_HEIGHT` (14 px); dos barras con 4 px de separación caben en una cabecera de 36 px. Para el recurso que se regenera (estamina) el ViewModel emite una razón propia (`resources`) agrupada por frame, no repinta la pantalla entera.
- Barra fina (21): `UIResourceBar` fija `custom_minimum_size.y = 14` en su `_ready()`; una barra de 6 px se rebaja **después** de ese `_ready` (en el `_ready()` del padre, o con `bar.ready.connect(…, CONNECT_ONE_SHOT)` si la barra entra al árbol más tarde). Con `resource_type = "custom"` se asignan `custom_fill_color`/`custom_bg_color` antes de añadirla al árbol.

### `TitleBackdrop` — fondo y título de pantalla completa

- `Control` a pantalla completa (`mouse_filter = IGNORE`) con cuatro capas: `BaseRect` (`BG_BASE`), `BackgroundImage` (`TextureRect`, `expand_mode = IGNORE_SIZE`, `KEEP_ASPECT_COVERED`, oculta sin textura), `Scrim` (`COLOR_SCRIM`, solo visible con imagen) y `TitleLabel` (`FONT_SIZE_DISPLAY`, `COLOR_ACCENT` o `COLOR_DANGER_SOFT` según `title_tone`, contorno de legibilidad).
- Exports: `background_texture`, `title_text` (por defecto «ATHELIA», marca: no se traduce), `show_title`, `title_top_fraction` (0,12), `title_tone` (`ACCENT` por defecto o `DANGER`). Los setters se protegen con `is_node_ready()`.
- Hoy no hay arte propio: se ve el color base plano. Cuando exista, basta asignar la textura en el inspector de la instancia. Con una imagen real, el velo se calibra contra su luminosidad (ver «Texto claro sobre imagen sin contorno»).
- No conoce pantallas ni sistemas. Lo usan MainMenu y GameOver. Sus hijos ignoran el ratón: la pantalla que deba bloquear clics pone `mouse_filter = STOP` en la instancia (Game Over).

### `UISlot` y overlay a pantalla completa
 
- **API:** `set_item(ItemInstance)`, `set_definition(definition, quantity = 1)`, `clear()`, `get_item_id()`, `is_empty()`; flags `set_selected()`, `set_equipped_mark()`, `set_overflow()` (borde discontinuo de peligro); `border_color_override`; arrastre con `draggable`, `accept_drops`, `drop_source_filter`, `equipment_slot_id`; `owner_id` (id opaco del dueño, viaja en el payload). Sin icono: placeholder teñido con `COLOR_TEXT_MUTED`.
- **Señales:** `slot_clicked(slot)` (se emite **al soltar** el botón dentro del slot, no al pulsar, para que un arrastre no dispare una selección), `slot_drop_received(slot, item_id)` y `slot_item_dropped(slot, item_id, from_owner_id)` (justo después de la anterior).
- **No conoce el juego:** no equipa ni mueve nada; avisa por señal y la View lo traduce en una intención del ViewModel.
- **Drops entre mochilas (19b):** `drop_exclude_owner` (apagado por defecto) rechaza drops cuyo `owner_id` coincide con el del slot; `highlight_drop_targets` (apagado por defecto) resalta el borde de los slots que aceptarían el arrastre en curso (`NOTIFICATION_DRAG_BEGIN/END`, `gui_get_drag_data()`). Un slot de equipo no lo activa: aceptaría y resaltaría cualquier ítem aunque no encaje.
- **Overlay a pantalla completa:** `Backdrop` (`ColorRect` opaco, `mouse_filter = STOP`) + `Frame` (`UIPanel` OVERLAY con marco, padding 16) con fracción 0,9 y **tamaño máximo 1400×820**, centrado, recalculado en `get_viewport().size_changed` y al abrir. Sin tope, a 1680×1050 el panel queda vacío.
- **Rejilla variable:** pool de `UISlot` reutilizados (los sobrantes se ocultan); columnas con el ancho real del `ScrollContainer` más una reserva para la barra de scroll. Lo que excede la capacidad se muestra con borde discontinuo, no se descarta.
- **Categorías en datos:** `data/ui/inventory_categories.json` (primera coincidencia por prioridad); el ViewModel las traduce a pestañas.
- **Columna de equipo:** 6 `UISlot` de 64 px en vertical con la etiqueta dentro del slot (no cabe debajo con 6 slots en 648 de alto). No arrastrables; aceptan solo drops con `source == "inventory"`.
- **Bloques informativos** (estadísticas, bonos): `UIPanel` `DEFAULT` con un único contenedor de layout dentro. Los bonos suman solo modificadores `add`.
- Una subclase de `UIPanel` (`ItemDetailPanel`, `ShopItemSlot`) llama a `super._ready()`; si no, el estilo no se aplica.
- Una clase interna de la View (`ColumnView`) evita duplicar el pintado de columnas idénticas (Party).
- **`BagCapacity`** (`ui/inventory/bag_capacity.gd`, `RefCounted`): `compute(definition, used_count, entity_id = "")` devuelve `definition.inventory_slots` (o `used_count` con aviso si no hay definición). Único punto de cálculo de la capacidad de una mochila.
- Limitación conocida: el estado `DISABLED` de `UISlot` usa `modulate` (atenúa también el contenido).
---
 
## Contrato de pantalla y resolución de referencia
 
Reglas de toda pantalla nueva o rediseñada del hito:
 
1. **MVVM.** La View no accede a sistemas core; todo pasa por el ViewModel (`changed(reason)`, `request_X()`). El ViewModel es hijo de la View.
2. **`closed`.** Toda pantalla anidable la expone, junto a su `visible = false`; quien la instancia hace `queue_free()`.
3. **Nombres únicos `%`.** Nunca rutas `$A/B/C/D` ni `get_node("X")`. Nada depende del nombre del nodo raíz (el orquestador puede renombrarlo).
4. **Marco decorativo** opt-in por pantalla.
5. **Tokens.** Sin `Color(...)` literales ni tamaños de fuente sueltos. Superficies/bordes/texto → `BG_*`/`BORDER_*`/`TEXT_*`; marca, semánticos, recursos y slots → `COLOR_*`. Nada se migra a la fuerza; un mismo valor en las dos familias es un **alias** apuntando hacia atrás (el orden de declaración importa en GDScript).
6. **Texto.** `tr()` con clave `PANTALLA_ELEMENTO` en el CSV de la pantalla. Textos de habilidades (`SKILL_<ID>_NAME`/`_DESC`) en `skills.csv`; textos de pantalla (`SKILL_TREE_*`…) en su CSV o `translations.csv`. Alta manual de cada `.csv` nuevo.
7. **Layout.** Anclas y fracciones, no píxeles fijos. Si una medida depende de otro nodo (el hueco de un retrato), se calcula desde el borde real de ese nodo y se recalcula en `resized`.
8. **Contenido variable.** Si el número de hijos varía entre aperturas, reservar su altura natural con `custom_minimum_size` más un `ScrollContainer` como red de seguridad.
9. **Teclado.** Si hay opciones seleccionables, un control toma el foco al abrirse (`grab_focus`, diferido) y el foco se ve: el estilo `focus` por defecto de un `Button` puede recortarse; usar el estilo `hover` (`add_theme_stylebox_override("focus", btn.get_theme_stylebox("hover"))`).
10. **Contratos públicos** (`open()`, `open_inventory()`, `show_shop_direct()`, `closed`…) se conservan salvo que el spike declare lo contrario.
**Resolución de referencia:** sin estiramiento, valores por defecto (ventana 1152×648, sin `stretch/mode`). `canvas_items` con base 1280×720 ablandaba el texto (≈15 % en la medición) y se descartó. Mínimo que no debe romperse: 1152×648; referencia de diseño: 1680×1050 a pantalla completa (así se juega). Las pantallas de píxeles fijos se corrigen en el spike de cada una.
 
---
 
## Contextos de apertura
 
### Inventario
 
| Contexto | Quién instancia | `closed` | Quién libera |
|---|---|---|---|
| Overlay en exploración (tecla `I`) | `SceneOrchestrator.open_inventory()` (toggle) | conectada por el orquestador | `_on_overlay_closed()` |
| Subpantalla de PlayerMenu | `PlayerMenuScreen._open_subscreen()` | conectada | PlayerMenu |
| Sub-overlay de narrativa | `NarrativeScenePanel._open_sub_overlay()` (nunca vía orquestador) | conectada | el panel |
 
### Party
 
| Contexto | Quién instancia | `closed` | Quién libera |
|---|---|---|---|
| Overlay en exploración (tecla `O`) | `SceneOrchestrator.open_party()` (toggle) | conectada por el orquestador | `_on_overlay_closed()` |
| Sub-overlay de narrativa | `NarrativeScenePanel._open_sub_overlay()` (llama a `open()`) | conectada | el panel |
 
Reglas comunes:
- `SceneOrchestrator` tiene un único `_current_overlay` (no una pila). Si no conecta `closed`, la pantalla cerrada (solo oculta) sigue ocupando el slot y la siguiente pulsación la destruye en vez de abrirla (dos pulsaciones). `open_inventory()`, `open_party()`, `open_skill_tree()` y `open_player_menu()` conectan `closed`.
- `ui_cancel`: la pantalla lo consume con `set_input_as_handled()` y cierra; el input no manejado se propaga de hijo a padre, así que en anidado cierra solo la capa más profunda. Una pantalla con `closed` nunca se libera a sí misma.
- **Regla de navegación (Spike 22):** en el orquestador, con un overlay abierto, la tecla del propio overlay lo cierra (toggle), la de otro overlay ligero (inventario, party, árbol, menú, loadout; `LIGHT_OVERLAY_SCENES`) se ignora y cualquier otro se cierra como antes; el overlay se identifica por `scene_file_path`. Con el menú del jugador visible, su `_input` consume `ui_cancel` y `open_player_menu` (cierran) y `open_inventory` / `open_skill_tree` (abren la subpantalla); con una subpantalla abierta solo consume `open_player_menu`. `PlayerMenu` no abre Party (solo Loadout, Inventory y SkillTree). En narrativa nada pasa por el orquestador: el panel abre el menú como sub-overlay y escucha su `closed`.
- Party en narrativa: cerrar solo vuelve a mostrar el panel; no avanza nodo ni racha.
- SkillTree: overlay en exploración (tecla `H`, `SceneOrchestrator.open_skill_tree()`, `closed` conectada por el orquestador) y subpantalla de PlayerMenu (`_open_subscreen()`).
- Loadout: solo como subpantalla de PlayerMenu (`_open_subscreen()`, `closed` conectada, la libera PlayerMenu). `SceneOrchestrator.open_loadout()` existe pero no tiene llamadores ni acción de input (código muerto).
---
 
## Referencia de pantallas existentes
 
| Pantalla | ViewModel / View | Estado vigente |
|----------|------------------|----------------|
| MainMenu | `main_menu_viewmodel.gd` / `main_menu_screen.gd` | Main Scene (`CanvasLayer`, `layer = 0`); no la instancia `SceneOrchestrator`. Layout A: `TitleBackdrop` y columna de `UIButton` `LG` (Nueva partida `PRIMARY`; Cargar, Opciones y Créditos `SECONDARY`; Salir `GHOST`) anclada al 40 % de la altura. Bajo «Cargar partida», una línea con la fecha del guardado (formateada con `MAIN_MENU_SAVE_DATE`) o «Sin partida guardada». Subpaneles: `OptionsPanel`, Créditos y Confirmar (`UIPanel` OVERLAY con marco, centrados por contenido, anchos 0,5 con tope 620 y 0,3 con 380–460) sobre un velo; la columna de botones se oculta mientras hay un subpanel. Foco inicial y de retorno (al botón que abrió el subpanel); en Confirmar empieza en Cancelar. Razones de `changed`: `main/options/credits/confirm_quit/transitioning/load_blocked/hidden`. Sin tiempo jugado (el contador del core no es fiable). Textos `MAIN_MENU_*` (`main_menu.csv`). Ver «Caso especial». |
| OptionsPanel | `options_viewmodel.gd` / `options_panel.gd` (`class_name OptionsPanel`, `ui/options/`) | Ventana de opciones reutilizable (`UIPanel` OVERLAY con marco, ancho 0,5 con tope 620, alto por contenido). Pantalla completa e idioma como pares de `UIButton` segmentados (seleccionado `PRIMARY`). Persistencia en `user://settings.cfg` vía `GameSettings`. Sliders de volumen en la escena pero ocultos (`SHOW_VOLUME_SLIDERS = false`) hasta que exista el audio. Razones: `opened/fullscreen/language/volume/closed`. Emite `closed`; no se libera ni maneja Esc: lo hace quien la aloja (hoy `MainMenuScreen`). Textos `OPTIONS_*` (`options.csv`). |
| TitleBackdrop | `title_backdrop.gd` (`class_name TitleBackdrop`, `ui/design_system/components/title_backdrop/`) | Componente del DS, sin ViewModel: color base, imagen cover opcional, velo (solo con imagen) y título. Lo usan MainMenu y GameOver. Ver «Design System». |
| GameOver | `game_over_viewmodel.gd` / `game_over_ui.gd` | `CanvasLayer` `layer = 100`, oculta hasta `show_game_over()` (la llama `SceneOrchestrator`). `TitleBackdrop` opaco (`mouse_filter = STOP` en la instancia, título en tono `DANGER`, `title_top_fraction` 0,28) y `ContentBox` anclado al 0,60 de la altura con mensaje de dos líneas (sin autowrap) y un `UIButton` `LG` (ancho = máx(280, 0,2 × viewport)). Foco inicial en el botón; durante `transitioning` pasa a `SECONDARY`. `_unhandled_input` consume todo mientras es visible. Razones de `changed`: `opened`, `transitioning`; `opened` también reabre el botón si `GameLoop` rechaza volver a `MENU`. La libera `SceneOrchestrator` al entrar en `MENU`. Textos `GAME_OVER_*` (`game_over.csv`). |
| WorldObject | `world_object_panel_viewmodel.gd` / `world_object_interaction_panel.gd` | Panel piloto del patrón; el más simple. Vestigial en el camino jugable. |
| Inventory | `inventory_viewmodel.gd` / `inventory_ui.gd` | `Backdrop` + `Frame` (`UIPanel` OVERLAY con marco, tope 1400×820). Tres columnas: equipo (6 `UISlot`), mochila (pestañas `UIButton` SM + rejilla de `UISlot` con pool, marca «E», desbordamiento con borde discontinuo) y detalle (`ItemDetailPanel` con modificadores y comparación) + bonos del equipo + estadísticas (valores base). Cabecera con oro, peso y huecos (`_compute_capacity()` → `BagCapacity`). Razones de `changed`: `opened/inventory/equipment/stats/selection/feedback/categories/closed`. Feedback decidido por el ViewModel en `FeedbackPopup` (se oculta solo). Esc cierra. Textos `INVENTORY_*` (`inventory.csv`). Spike 28: el detalle de un arma muestra «Daño del arma» y, si es a dos manos, «Manos: Dos (sin escudo)». |
| Party | `party_viewmodel.gd` / `party_ui.gd` | Mismo patrón de overlay que el inventario. Layout L3: por columna, equipo en 6 `UISlot`, mochila (pool según capacidad), cajetín de detalle (`ItemDetailPanel`, compacto bajo 700 px de marco) y cabecera con nombre, barras HP/estamina y huecos. View pasiva: el ViewModel entrega `ColumnData` (`BagEntry`/`EquipEntry`, recursos, atributos para el tooltip, selección y `ItemDetailData`), `OrderOption` y `CompanionTab` ya traducidos. Cabecera del compañero: selector «Orden: X» de la orden por defecto (`request_set_default_order()`; la View identifica cada entrada por su metadato). Clic en la mochila = seleccionar (selección por columna, se limpia al cambiar de pestaña). Arrastre: al slot de equipo (`request_equip_drop`) o mochila a mochila (`request_transfer`: 1 unidad, Mayús = pila; valida préstamo, apilado y hueco antes de mover). Un `quest_loan` solo puede estar en el jugador. Razones: `opened`, `player_column`, `companion_column`, `companion_changed`, `party_changed`, `resources`, `default_order`, `feedback`, `closed`. Pestañas solo con 2 o más compañeros. Textos `PARTY_*` (`party.csv`); el cajetín usa claves `INVENTORY_*`. |
| Shop | `shop_viewmodel.gd` / `shop_ui.gd` | `UIPanel` OVERLAY con marco (anclas 0.05–0.95), `layer = 10`; dos columnas (inventario del jugador, tienda) con cabeceras `UIPanel` (título + oro), `ScrollContainer` de filas `ShopItemSlot`, botón Cerrar arriba a la derecha y tira de mensaje de altura reservada. Snapshot inmutable abierto vía `show_shop_direct()`; cierre por `EventBus.shop_closed`. `trade_type` admite `"loan"` (tag `quest_loan`: sin coste, no vendible). Textos `SHOP_*` (`shops.csv`). |
| Dialogue | `dialogue_viewmodel.gd` / `dialogue_panel.gd` | Base `UIPanel` con marco. Franja inferior (anclas `0.04/0.57/0.96/0.96`) con un único retrato como **hermano** del panel (sobresale por el marco), fondo de ambiente (`BackgroundImage` + `Background` como velo, razón `"background"`) y opciones en `GridContainer` (1 columna hasta 3, 2 desde 4) con altura natural reservada y `ScrollContainer` de seguridad. Margen del texto calculado desde el borde real del retrato. Foco inicial en la primera opción. Retrato resuelto por cascada `<portrait_id>_<mood>.png` → `<portrait_id>.png` → ninguno. `dialogue_node_shown` lleva 7 argumentos. Como sub-overlay de narrativa expone `closed` y `resume_after_dialogue()`. |
| CharacterCreation | `character_creation_viewmodel.gd` / `character_creation_screen.gd` (+ `cc_die.gd` `CCDie`, `cc_attribute_card.gd` `CCAttributeCard`, `cc_pip_glyph.gd` `CCPipGlyph`, `cc_choice_stage.gd` `CCChoiceStage`, `cc_option_card.gd` `CCOptionCard`) | Rediseñada en el Spike 26 (informe `docs/creacion_personaje_informe.md`; spec `docs/creacion_personaje_spec.md`). Overlay del orquestador; la View **no declara `class_name`** (ya existe una clase global `CharacterCreationScreen`) y pide la tirada inicial con `request_roll_attributes()` justo tras `_vm.open()`. `UIPanel` con marco en el panel de nombre y la columna de identidad del resumen; `UIButton`; solo tokens (los estilos de grupo salen de `UITokens.make_stylebox()`, sin `StyleBoxFlat.new()`). Layout por contenedores con medidas interpoladas entre 1152×648 y 1680×1050 en `_apply_layout()` (`size_changed`; compacto por debajo de la mitad del rango, sin offsets fijos). Etapa 1 en tres columnas (instrucciones · dados y tarjetas · información del atributo en foco y derivados base); etapa 2 (nombre, `Volver a la asignación`) y etapa 3 (resumen en tres columnas, derivados agrupados, `Volver` a nombre y `Confirmar`) dentro de `StageCenter`. **Componentes locales** de pantalla (no del DS: se promoverían si otra pantalla los necesitara): reciben datos por setters y no acceden a autoloads; `CCDie` (`Button`: AVAILABLE/SELECTED/ASSIGNED), `CCAttributeCard` (`Button`: UNASSIGNED/ASSIGNED/TARGET/DIMMED; señal `info_requested(attribute_id)` por foco u hover) y `CCPipGlyph` (pictograma de dado). Estado visual propio de la View: el orden de la tirada (el ViewModel solo guarda los dados sin asignar), el dado seleccionado y el atributo en foco. Razones de `changed`: `opened/rolled/rerolled/assigned/assigning/naming/summary/transitioning/error_incomplete_assignment/error_empty_name/error_name_too_long/error_invalid_name`. **Spike 30c:** el flujo es Atributos → Nombre → elecciones (`CHOOSING`: origen, niñez, aprendizaje, iniciación, profesión y armas, técnicas) → Resumen, con cuatro etapas en la cabecera (`1 Atributos · 2 Nombre · 3 Historia · 4 Resumen`). `CCChoiceStage` (parte de la View, tres columnas: pasos · opciones con su `+N` · hoja de habilidades) pinta `get_choice_view()` y devuelve las intenciones por señales; `CCOptionCard` es la tarjeta (foco, elegida, Enter/Espacio, `previewed` al enfocar, `make_static()` para la informativa). Intenciones nuevas del ViewModel: `request_select_origin/experience/profession/weapon_choice`, `request_toggle_technique`, `request_preview_option`, `request_select_step`, `request_next_step/previous_step`, `request_continue_to_choices`, `request_back_to_choosing`; razones nuevas: `choosing/choice_step/choice/choice_preview/error_step_incomplete/error_weapons_pending/error_techniques_full`. Volver atrás conserva lo válido y el ViewModel marca `revisiting` para avisar de lo ya elegido. La vista previa solo repinta la hoja (`render_sheet`), no las tarjetas; al elegir se rehace la lista conservando scroll y foco. Sin selección provisional: la de las pruebas vive en `test/tools/data/creation_selections.json`. Esc cierra solo el modal de «Repetir tirada» (sin modal no hace nada). Cambio de idioma en caliente repinta etapa 1 y resumen. Iconos de atributo = siglas (arte provisional). Textos `CC_*` (`character_creation.csv`, 170 claves). Kit de skills leído de `player_new.tres`; `AdventureStarter.apply()` da companions y kit al confirmar. Spike 28: la columna de información usa `initial_ids`/`initial_name_keys` («Mejora el valor inicial de»). |
| PlayerMenu | `player_menu_viewmodel.gd` / `player_menu_screen.gd` (+ `player_menu_row.gd`, `PlayerMenuRow`) | `Backdrop` + `Frame` (`UIPanel` OVERLAY con marco, fracción 0,9, tope 1400×820). Cabecera con el nombre del personaje (texto libre, sin `tr()`) y X; fila de tres `UIButton` LG (Loadout, Inventario, Habilidades, con el atajo leído del InputMap); tres paneles: Recursos (`UIResourceBar` de vida y estamina con «actual / máx» y oro), Atributos (derivados y base con valor efectivo, tooltip «Base X, modificadores +Y», verde si suma y rojo si resta) y Efectos activos (nombre `PLAYER_MENU_BUFF_<ID>` con respaldo al id crudo, tiempo en segundos y barra fina). Filas `PlayerMenuRow` actualizadas en sitio. Razones de `changed`: `opened/attributes/resources/buffs/buff_times/open_loadout/open_inventory/open_skill_tree/closed`. Recursos agrupados una vez por frame; un `Timer` de 0,5 s del ViewModel sondea `active_states` mientras está abierto. Gestiona Loadout/Inventory/SkillTree como subpantallas hijas propias (`_open_subscreen`, exige `closed`); `SceneOrchestrator` no interviene en esa navegación. Textos `PLAYER_MENU_*` (`player_menu.csv`, 14 claves). |
| NarrativeScene | `narrative_scene_viewmodel.gd` / `narrative_scene_panel.gd` | Fondo `SceneImage` a pantalla completa (`IGNORE_SIZE` + `KEEP_ASPECT_COVERED`) y `UIPanel` con marco en el tercio inferior (`grow_vertical = BEGIN`). Opciones con tirada opcional (`SkillRoller`, 5 grados), tiradas acumulativas (`"streak_progress"`), progresión narrativa y agregación de grupo. Razones además: `open_inventory`/`open_party`/`open_player_menu`. Sub-overlays (Inventory, Party, PlayerMenu, Diálogo) gestionados por el propio panel (`_open_sub_overlay`/`_close_sub_overlay`, nunca vía `SceneOrchestrator`, cuyo `_current_overlay` apunta al panel narrativo); solo el de Diálogo reengancha (`_sub_overlay_is_dialogue` → `resume_after_dialogue()`). `_apply_outcome()` resuelve en orden: flag → otorgar ítem → quitar ítem → otorgar recurso → `dialogue_id` (retorno temprano) → combate (registra enemigos antes de `start_combat`) → `next_scene_id`. Cierre desacoplado por `EventBus.narrative_scene_closed`. |
| CombatArena | `combat_arena_viewmodel.gd` (+ `combat_hub_viewmodel.gd` como `action_menu`, `combat_order_viewmodel.gd` como `order`) / `combat_arena_panel.gd` | Pantalla de combate de producción (`OVERLAY_COMBAT_HUD`), rehecha en el Spike 25 (informe `docs/spike_25_informe.md`): tablero con fichas de aliados y enemigos y sus estados, botones de acción con icono y tecla (según el loadout), paneles flotantes en un nodo `_hud` y registro plegable narrado desde los hechos de `Combat` (`combat_feedback`), sin que la View arme nada: las acciones van por `PlayerCombatController.request_skill()` y el objetivo por `request_target(id)`. Se conecta a `Resources.resource_changed` directamente. Fondo por encuentro (`background_path`, razón `"background"`). Una técnica de varios disparos se narra con una línea por disparo (`result["shots"]`, `_log_shot`). Nombres resueltos con fallback a `tr(CharacterDefinition.name_key)`; los enemigos con el mismo nombre se distinguen por sufijo. Selector de orden (IA-3b): `CombatOrderViewModel` (razón `"order"`) y `CombatOrderSelector` (por código, bajo la ficha del companion, botones `FOCUS_NONE`). Huida (IA-4b): con `enemy_fled` el ViewModel marca `has_fled` (razón `"tokens"`) y la View oculta la ficha conservando su hueco; la moral solo se cuenta en el registro. **Resumen de fin de combate:** ver la fila siguiente; es el último hijo de la View, por encima de `_hud`. Razones propias del resumen: `"summary"` y `"summary_loot"`. Lo que no debe romper el rediseño: `docs/ia_combate_legado_para_rediseno.md`. Spike 28: un botón bloqueado por arma dice «Necesita arma: …». **M-1A (posiciones, `docs/movimiento_m1a_informe.md`):** la vista no asigna casillas; `CombatTokenData.cell` copia `Combat.get_cell(id)` y `CombatBoardView` dibuja la ficha donde dice el core (sin casilla no se dibuja). El tamaño del tablero llega por `CombatArenaViewModel.board_size` y el panel lo pasa con `CombatBoardView.configure(board_size)`: la vista y el panel no llaman a `Combat` (lo comprueba `ia4b_test`). El ViewModel espera un fotograma antes de leer la casilla de un compañero o refuerzo que llega, y la de un pendiente se resuelve tras `round_started`. **M-1B (movimiento del protagonista, `docs/movimiento_m1b_informe.md`):** el ViewModel guarda `move_mode`, `reachable_cells`, `movement_left`, `movement_available`, `cursor_cell` y `last_move`, y emite las razones `"moved"` (antes que `"tokens"`, para que `sync()` no teletransporte la ficha que se anima) y `"move_mode"`; el panel debe tratarlas para no dar «Razón desconocida». Las acciones (`toggle_move_mode`, `request_move_to`, `set_cursor_cell`, `move_cursor`, `confirm_cursor`) van al `PlayerCombatController` por el grupo `player_combat_controller`; ni la vista ni el panel llaman a `Combat.request_move`. `CombatBoardView` añade una capa de casillas entre la rejilla y las fichas (solo recibe el ratón con el modo abierto), las señales `cell_clicked` y `cell_hovered`, `set_move_overlay`, `animate_move` (Tween por casilla; una animación interrumpida deja la ficha en su casilla final) y recoloca en `sync()` las fichas cuya casilla cambia. `CombatTokenData` trae `movement_left` y `movement_max` (−1 = oculto) y `CombatUnitCard` enseña «Movimiento [M] n/m». El panel consume `_unhandled_input` con la ventana visible y sin resumen: M, direcciones, Intro/Espacio y `ui_cancel` (solo con el modo abierto). No hay botón «Mover»: en 1152×648 solapaba la ficha del personaje. **M-1C (alcance, `docs/movimiento_m1c_informe.md`):** el ViewModel guarda `range_skill_id`, `range_value`, `range_area` y `range_enforced`, emite la razón `"range"` y marca `CombatTokenData.out_of_range`; el alcance se fija con la tecla V (`toggle_range`) o se previsualiza al pasar por un botón (`CombatActionBar.slot_hovered` → `set_range_hover`), y solo se muestra en `PLAYER_ACTION_SELECT` y fuera del modo movimiento. `CombatBoardView.set_range_overlay(cells)` pinta el área por debajo de la capa de movimiento, `CombatFigure` atenúa las fichas fuera de alcance y `CombatActionBar.set_range_text()` escribe la línea, que avisa mientras el alcance no se exija. Colores en `UITokens` (`COLOR_RANGE_*`). **M-2A (espera a la animación, `docs/movimiento_m2a_informe.md`):** ante un `combatant_moved` con duración, el ViewModel toma la retención `move:<id>` en `GameLoop` antes de `changed.emit("moved")` (conexión síncrona, no diferir); `CombatBoardView` emite `move_presented(id)` en todos los finales, también sin animar o cancelada, salvo cuando otra animación de la misma ficha la sustituye; el panel lo conecta a `notify_move_presented()`, que la suelta, y ocultar o destruir el panel suelta las suyas. La vista no habla con `GameLoop`. **M-2B (alcance exigible, `docs/movimiento_m2b_informe.md`):** la línea «Movimiento» de `CombatUnitCard` es clicable (`movement_pressed` → `toggle_move_mode`; el motivo de no poder va en el tooltip, `CombatTokenData.movement_reason_key`); con el alcance exigido, `CombatHudViewModel` apaga los ataques sin objetivo a tiro (`ActionSlotData.out_of_range`) y el ViewModel de la arena escribe en el registro los fallos `OUT_OF_RANGE` y `NO_ATTACKER_CELL`.  **M-2R (caídos, `docs/movimiento_m2r_informe.md`):** el caído no ocupa casilla, así que el ViewModel dibuja su ficha en `Combat.get_fall_cell(id)` y decide la visibilidad (`CombatTokenData.is_hidden_corpse`, `_refresh_corpses()`): no se ve un cadáver bajo un vivo y, en una casilla vacía, solo el último que sigue en ella; el que se levanta se dibuja en su casilla nueva. Conexión a `combatant_fell` y `combatant_stood_up`; `CombatFigure` oculta la ficha oculta (y no recibe ratón) y `set_click_through()` hace que un caído deje pasar el ratón con el modo movimiento abierto, para poder acabar el movimiento encima. La vista y la ficha no consultan a `Combat` (lo comprueba `iam2r_arena`). |
| CombatSummary | `combat_summary_data.gd` (datos) y `combat_summary_view.gd` / hijo de `CombatArenaPanel`; lo publica `CombatArenaViewModel` | Capa modal sobre la arena al terminar el combate (victoria, huida, derrota). `CombatSummaryData` (`RefCounted`): `outcome`, `rounds`, `party`, `defeated`, `fled`, `standing`, `improvements`, `loot` (`{item_id, name, quantity, state}` con `LOOT_PENDING`/`LOOT_COLLECTED`/`LOOT_NO_FIT`), `reveal_delay`, `has_pending_loot()`. El ViewModel lo construye al recibir `combat_ended` (diferido) y lo publica con `changed("summary")`; durante el retardo de 0,8 s los botones están desactivados (`_input_enabled`) y luego «Continuar» toma el foco (Intro). Secciones: resultado, grupo, enemigos, mejoras de habilidad (solo si las hay) y botín; velo `COLOR_SUMMARY_DIM`, panel `COLOR_SUMMARY_PANEL`, titular `FONT_SIZE_HEADLINE` (40). Botín: cada línea con «Recoger» (`FOCUS_NONE`; tras recogerla pasa a «Recogido» en verde, o «No cabe» en aviso), y «Recoger todo (Intro)» en el pie solo si queda algo pendiente; con pendientes «Continuar» pierde el atajo de Intro. Señales de la View: `continue_pressed`, `collect_pressed(index)`, `collect_all_pressed`; el panel de arena las traduce en `request_continue()`, `request_collect(index)` y `request_collect_all()`. `"summary_loot"` repinta solo el botín y el pie (`refresh_loot()`), no el resumen entero. El ViewModel nunca sortea: lee lo tirado de `CombatLootSpawner.take_rolled_loot()` y entrega con `spawner.deliver()`. Todos los elementos de la View llenan su padre con `set_anchors_and_offsets_preset(PRESET_FULL_RECT)` (ver antipatrón). Textos `COMBAT_SUMMARY_*` (`combat.csv`). Prueba: `test/ia25e_test.tscn` (27). |
| InteractiveScene | `interactive_scene_viewmodel.gd` / `interactive_scene_view.gd` | Vista **permanente** del mapa de puntos de interés. Ver siguiente sección. |
| Loadout | `loadout_viewmodel.gd` / `loadout_screen.gd` (+ `loadout_card.gd`, `LoadoutCard`) | `Backdrop` + `Frame` (`UIPanel` OVERLAY con marco, tope 1400×820). Izquierda: slots agrupados en Ataque / Defensa / Consumibles (habilidades como `LoadoutCard` de dos líneas, etiqueta del slot + tecla arriba y nombre debajo; consumibles como `UISlot` de 64 px con la tecla en la etiqueta). Derecha: lista de candidatos del slot seleccionado (compatibles por tag, no asignados en otro slot; «asignada aquí» si ya está en este), cajetín de detalle (costes, requisito o «sirve para», cantidad; «Vaciar slot» solo si muestra el contenido del slot seleccionado) y línea de feedback fija (token `COLOR_DANGER_SOFT`, `Timer` de 2,5 s). El slot `escape` es fijo (`FIXED_SLOTS`): tarjeta «Acción de combate», no seleccionable. Clic para seleccionar y clic para asignar (arrastre previsto). Estado en el ViewModel (`selected_slot_id`, `groups`, `slots`, `candidates`); entrega **claves** de localización y la View traduce. Razones: `opened/selection/slots/error/closed`. Teclas leídas de `CombatHudViewModel.SLOT_KEYBIND_LABEL`. Esc cierra (`ui_cancel`), `closed` sin auto-liberarse. Textos `LOADOUT_*` (`loadout.csv`, 41 claves). Spike 28: una técnica sin arma adecuada muestra «Falta …» (`weapon_missing`). |
| SkillTree | `skill_tree_viewmodel.gd` / `skill_tree_screen.gd` (+ `skill_grid_view.gd` `SkillGridView`, `skill_icon_cell.gd` `SkillIconCell`, `skill_detail_card.gd` `SkillDetailCard`) | Rediseñada en los Spikes 21 y 27 (informes `docs/habilidades_27c_informe.md` y `docs/habilidades_27d_informe.md`; spec `docs/habilidades_ventana_spec.md`). `Backdrop` + `Frame` (`UIPanel` OVERLAY con marco, tope 1400×820). Cabecera con selector de entidad (‹ nombre ›) y cierre. **Rejilla layout C:** las seis áreas generales en 3×2 y, a la derecha, «Armas y magia», «Otras habilidades» (solo si la entidad tiene habilidades que ningún bloque cita) y, como **pie**, la tarjeta de detalle (`SkillGridView.set_side_footer()`, estiramientos 1.0 / 0.45 / 2.0). Cada habilidad es un `SkillIconCell` (icono o siglas provisionales, % debajo, atenuada con «—» si está bloqueada, marca de técnica); el foco del teclado **selecciona** (el detalle y Entrenar siempre actúan sobre lo mostrado). Áreas y `known_filter` de «Armas y magia» en `data/ui/skill_areas.json`. `SkillDetailCard` (pasivo, recibe texto traducido): icono, nombre, %, descripción, probabilidades Éxito/Especial/Crítico (de `SkillRoller.get_grade_probabilities()`, sin recalcular), «Atributos relacionados», motivo de «no entrenable» y botón Entrenar (`SECONDARY` si está deshabilitado); una técnica solo muestra etiqueta y descripción. **ViewModel:** datos tipados `GridCell`, `GridBlock`, `SkillDetail`, `EntityData`, `TrainResult`; estado `grid_blocks`, `selected_grid_id`, `grid_changed_ids`, `grid_flash_ids`; intenciones `open`, `request_close`, `request_select_entity`, `request_step_entity`, `request_select_grid_skill`, `request_train_selected_skill` y consultas `grid_cell`, `selected_detail`, `detail_for`. Entrenar usa `SkillProgression.execute_learning_session(…"PRACTICE")` (gratuito, ilimitado, funciona al 0 %) y entrega `TrainResult`; la comparación anti-grinding usa el valor de la entidad entrenada. Razones de `changed`: `opened/entity_changed/selection/grid/grid_values/training_done/error/closed`; `grid` repinta la estructura y `grid_values` actualiza celdas en sitio sin perder selección ni foco. **Destello:** `grid_flash_ids` lleva los ids que subieron en la entidad mostrada (solo con `grid`/`grid_values`; ni al abrir, ni al cambiar de entidad, ni al cambiar de idioma) y la celda lo anima con un tween propio cancelado en `_exit_tree()`. Esc cierra (`ui_cancel`), `closed` sin auto-liberarse; cambio de idioma en caliente. Textos `SKILL_TREE_*` (`skill_tree.csv`) y `SKILL_<ID>_NAME/_DESC` y `SKILL_AREA_*` (`skills.csv`). Comparar y filtros retirados (aplazados). Spike 28: no se muestra una habilidad que tira la del arma (`unarmed_weapon_skill_id`, hoy el ataque ligero); Entrenar solo en el editor. Spike 29: si la técnica tira por debajo de su valor, el título dice «Probabilidades (tira al N %)» (`SKILL_TREE_DETAIL_ODDS_MODIFIED`). |
 
### Pantallas sin ViewModel
 
| Pantalla | Descripción |
|----------|-------------|
| LoadingScreen (`loading_screen.gd`) | Carga asíncrona con `ResourceLoader.load_threaded_request()`; emite `loading_finished(packed_scene)`. Implementada pero no conectada a `SceneOrchestrator`. |
 
(Game Over ya tiene `GameOverViewModel` desde el Spike 14: una intención, `request_return_to_menu()`, y una View sin acceso a `core`.)
 
### Vista permanente sin overlay: `InteractiveSceneView`
 
Vive **dentro de la escena de exploración** (`ExplorationScene`, bajo `get_tree().root`) en un `CanvasLayer` de capa -1, no como overlay del orquestador.
 
- La escena raíz crea el ViewModel (`new()` + `add_child`) y llama a `map_view.bind(view_model)` **después** de que la vista esté en el árbol (sus `@onready` ya resueltos).
- `changed(reason)` con dos razones: `"scene_loaded"` y `"hotspots_refreshed"`; la View reconstruye todos los botones en ambas (`remove_child` + `queue_free`, sin fijar `name`).
- Señal de intención `hotspot_activated(interaction_type, target_id, enemy_definitions)` que la escena raíz reenvía a `ExplorationController.request_interaction()`. No pasa por `EventBus` porque `enemy_definitions` no cabe en `interaction_requested(type, target_id)`.
- `activate_hotspot()` exige `GameState == EXPLORATION` (`is_input_blocked()` por sí solo deja pasar `PAUSE` y `MENU`).
- Visibilidad: `required_flags`/`blocked_flags` contra `Narrative`, recalculada al cargar y en cada `game_state_changed → EXPLORATION`. La View no conoce flags ni `GameLoop`.
- Layout pasivo: posiciones normalizadas (0–1) sobre el rectángulo **real** de la imagen (`STRETCH_KEEP_ASPECT_CENTERED` deja franjas), recolocadas en `resized`.
- La escena raíz oculta el `MapLayer` en `COMBAT_ACTIVE`/`VICTORY`/`DEFEAT`.
- Hotspots como `UIButton`: con `icon_path` válido, solo icono (`GHOST` + `min_square` + `icon_backdrop`, nombre en tooltip); sin él, botón de texto (`SECONDARY`, `MD`).
- `request_first_visit()`: acción de una sola vez al entrar; solo en `EXPLORATION`, marca su flag antes de actuar, y la escena raíz la llama con `call_deferred` desde su `_ready()`.

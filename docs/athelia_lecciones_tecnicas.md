# Athelia — Lecciones técnicas y convenciones

Lecciones de motor y de proceso reutilizables, agrupadas por tema. Cada una indica el spike de origen entre paréntesis (el relato completo está en `athelia_historial_spikes.md`).

**Lo que ya está en otros ficheros no se repite aquí:** los antipatrones de UI (autorreferencia por `class_name`, `SceneState`, `closed` frente a `tree_exiting`, razón de `changed()` sin consumidor, panel sin tamaño fijo, `TextureRect` con `expand_mode`, contorno sobre imagen, `PanelContainer` que apila hijos, validar antes de mover, `owner_id` en el arrastre, `set_anchors_preset` sin offsets, azar fuera de la interfaz, etc.) están en `athelia_ui_architecture.md`.

---

## Las 15 que más evitan errores

1. **Fase 0 antes de diseñar:** comprobar el código real con `Select-String` (con `-CaseSensitive` si hace falta); la documentación y las specs han descrito el código de forma incorrecta varias veces (S12, S15, S19, S25).
2. **Una transición de `GameState` nueva se verifica contra `VALID_STATE_TRANSITIONS`:** una inválida solo hace `push_warning` y no pasa nada visible (G1, S13).
3. **`push_warning`/`push_error` salen en Depurador → Errores, no en el Output** (S13, S16).
4. **Un campo nuevo en una data class = declaración + `from_dict()` + registry que lo lea, todo en el mismo cambio.** Si falta una parte no hay error de compilación, falla en runtime o se ignora en silencio (S3D, G1).
5. **`Equipment` e `Inventory` son independientes:** quien mueve ítems entre entidades desequipa antes (S19).
6. **La carga sobrescribe, no borra, y un guard `has_entity` que no recrea hereda la entidad vieja:** una sesión nueva exige `SessionReset` antes (S14).
7. **Un flag puesto al DISPARAR una acción no demuestra que se haya GANADO:** las puertas de «lo conseguí» cuelgan de una escena que solo se alcanza al conseguirlo (S13).
8. **Un bloque perdido al parchear un método grande falla en silencio:** todo efecto de un outcome deja una línea de log, y se comprueba por log tras parchear (S10).
9. **Un `.csv` de localización nuevo necesita alta manual en Project Settings;** campos con comas entrecomillados; columnas `id,en,es` (excepto `menus.csv`: `id,es,en`) (S10, S15).
10. **Una clave `tr()` usada y no presente en el CSV sale cruda:** al terminar una View, comparar sus `tr("…")` con las filas del CSV (S19).
11. **Una `class_name` nueva no se resuelve hasta que su fichero existe y el editor lo ha visto:** el error sale en el consumidor, no en el fichero que falta. Los ficheros nuevos se entregan antes que los parches que los usan; si un script con `class_name` no compila, su nombre deja de resolverse en todo el proyecto («Identifier not declared» en decenas de ficheros). Tras añadir una `class_name` o un CSV, **abrir el editor una vez** antes de ejecutar las pruebas (G3A, S19, S25).
12. **Antes de sustituir una escena de exploración, buscar quién busca `Player`/grupo `"player"` y qué hijos exige cada script compartido** (S12).
13. **Un comentario que documenta el caso vacío no es código que lo resuelva:** comprobar por separado que el fallback existe (S8).
14. **Dos caminos para construir el mismo evento divergen:** el segundo llama a la API pública del dueño del estado (S8).
15. **Una operación que cambia de dueño un dato valida todo antes y revierte si falla** (S19).
---

## GDScript y Godot

- **Enum anidado en otra clase** (`GameLoopSystem.GameState`): no usarlo como anotación de tipo de variable (falla con «Could not find type»); trabajar con `int` (G3A).
- **`match` sin rama `_:` y array indexado por enum no avisan si el enum crece:** revisar todos los consumidores al extender un enum (S2).
- **Una señal no admite parámetros opcionales,** y un dato que viaja fuera de la señal se lee de estado ambiente con degradación silenciosa si falta. Un punto de entrada nuevo debe pasar explícitamente todo lo que el camino antiguo obtenía por efecto lateral (S12).
- **Una señal con más argumentos en el emisor que en el callback:** GDScript descarta los de más si el callback acepta menos (S11).
- **El orden de conexión de dos nodos a la misma señal no está garantizado;** quien necesita el estado ya resuelto lo consulta directamente (S8).
- **Los setters de `@export` corren al cargar la escena, antes de `_ready()`:** protegerlos con `is_node_ready()` y dejar el estado inicial a `_ready()` (S15).
- **Un aviso dentro de `_draw()` se repite en cada redibujado:** resolver fuera de `_draw()` y una vez por proceso con `static var` (S15).
- **Los alias de constantes apuntan siempre hacia atrás** (el orden de declaración importa) (S15).
- **Nombres de variable que sombrean propiedades de la clase base** (`scale`, `size`, `position`, y `text` como parámetro de una subclase de `Button`): error con warnings-as-errors (S12, S25).
- **`reload_current_scene()` no destruye nodos añadidos a `get_tree().root`:** `ExplorationScene` y los overlays viven como hermanos de `current_scene`; hay que liberarlos explícitamente (S7).
- **Sin `static` en funciones de autoload** (son instancias).
- **Un `Control` vacío sin `_draw()` no pinta nada,** por bien colocado que esté (G5).
- **Un `Control` creado por código nace con tamaño 0:** anclarlo al padre con `set_anchors_preset` no le da tamaño; hace falta `set_anchors_and_offsets_preset` (S25d).
- **`UIButton` fuerza `FOCUS_ALL` en su `_ready()`:** un `focus_mode` que deba ser distinto se fija después de `add_child()` (S25e).
- **Tras `queue_free()` + `await process_frame`, comprobar el estado al reanudar** (S14).
- **Tras `queue_free()` el hijo sigue en el árbol hasta el fin del frame:** para contar filas se usa la lista propia, y se hace `remove_child()` antes (S15, S16).
- **`user://` no es la carpeta del proyecto:** en Windows es `%APPDATA%\Godot\app_userdata\<proyecto>\` (S12).
- **`NOTIFICATION_TRANSLATION_CHANGED` llega a todos los nodos, también a los ocultos:** retraducir ahí (con `is_node_ready()` y el ViewModel ya creado) da cambio de idioma en caliente sin recargar escenas ni cerrar paneles (S23).
- **Un `const` declarado dos veces en un autoload lo deja sin compilar** y arrastra «Cannot infer the type» en todos los consumidores de `UITokens` (decenas de ficheros, y tests): ante ese aluvión, mirar el primer error, no los demás (S23).
- **Un `.tres` solo guarda las propiedades distintas del valor por defecto:** un `@export` nuevo que no aparece en el fichero vale 0 (o su defecto), aunque el inspector parezca mostrar otra cosa o el valor «se haya puesto». Hay que abrir el recurso, ponerlo y guardar (`combat_regen_per_round` en `stamina.tres`) (IA-0b).
- **Un `class_name` comentado en el fichero real y activo en su `_bak` hace que el nombre global resuelva al respaldo:** el código de producción usaba sin saberlo `defense_module_bak.gd` (con un fallo de desbordamiento). Antes de borrar un respaldo, buscar `class_name X` y `#class_name X` en todo el proyecto, activar la clase real y borrar el respaldo después; dos ficheros con el mismo `class_name` activo dan además errores de clase global duplicada (IA-0d).
- **`CharacterDefinition` y los `Resource` que se cargan como `.tres` no tienen `from_dict` ni registry:** un campo nuevo es `@export` + copia en `duplicate_definition()` (+ `validate()` si hace falta) (IA-0d).
- **`Dictionary.make_read_only()` y `Array.make_read_only()` son superficiales** (comprobado en 4.7.2): los contenedores anidados siguen siendo mutables, y un `deep_freeze` recursivo los congela (arrays tipados incluidos). Los `Resource` y los `Packed*Array` no se pueden congelar: un snapshot lleva solo tipos simples (IA-1a).
- **Mutar un contenedor congelado da un error rojo de runtime que aborta la función y no se puede atrapar:** una prueba comprueba `is_read_only()` de forma recursiva y nunca intenta mutar (IA-1a).
- **`duplicate()` de un contenedor congelado devuelve una copia mutable, pero superficial; `Resource.duplicate()` comparte los `Dictionary`/`Array` con el original:** quien entrega copias de un recurso con contenedores (un registry) usa `duplicate(true)`, que separa también los anidados (IA-1a).
- **El estado de un `RandomNumberGenerator` es de 64 bits y no sobrevive a JSON como número:** semilla y estado se exponen y se guardan como texto (`rng_state_string()`), y se reanuda asignando `state` (IA-1a).
- **Un ternario `valor tipado if c else null` da `INCOMPATIBLE_TERNARY` al recargar el script:** el aviso solo sale en Depurador → Errores, no en el Output. Se resuelve con una variable `Variant` y un `if` (`var x: Variant = null; if c: x = valor`) (IA-1b).
- **`HashingContext.update()` con un buffer vacío da un ERROR del motor:** el hash de «nada» se protege con una constante (`EMPTY_SHA256`) (IA-1b).
- **`JSON.stringify` escribe `INF` como `1e99999` y `NaN` como `null` con un aviso:** sanitizar (a `null`) antes de serializar; un entero de más de 2^53 pierde precisión como `float`, así que va como texto. `1` y `1.0` dan JSON y hash distintos: para un hash, normalizar los números a `float` y serializar con claves ordenadas y `full_precision` (IA-1b).
- **`FileAccess.WRITE` con el fichero abierto no deja leerlo desde otro lado en el editor:** el logger usa `WRITE_READ`. La fecha de un nombre de fichero se formatea a mano: el texto de fecha de Godot lleva `:` y `T`, inválidos en Windows (IA-1b).
- **`OS.execute` de un comando inexistente devuelve -1 e imprime un ERROR del motor (`ERR_CANT_FORK`):** una prueba que lo provoca a propósito deja una línea roja que no es un fallo. `OS.has_feature("editor")` es cierto también al lanzar `--script` con el binario del editor (IA-1b).
- **Un `Array[String]` tipado comparado con un literal sin tipo da falso:** comparar con `",".join(...)` o elemento a elemento (IA-1a).
- **Godot pasa por referencia el miembro que se usa como argumento de `emit_signal(...)`/`emit(...)`:** como las señales son síncronas, si un oyente muta ese miembro durante la emisión (un reintento anidado que pide otro `request_id`), los oyentes siguientes leen el valor ya cambiado. Se copia a una variable local antes de emitir (`var failed_request_id := _current_request_id`). El síntoma fue un log que atribuía el resultado a la petición siguiente (IA-1c).
- **Una variable o parámetro llamado `reference` sombrea `RefCounted.reference()`** y solo avisa en Depurador → Errores al recargar el script, con las pruebas en verde (IA-2b).
- **Una etiqueta con un `%` literal formateada con el operador `%` da «unsupported format character»:** se escribe `%%` (IA-5c).
- **Declarar `class_name` en el script de una escena ya existente puede chocar con una clase global del mismo nombre** («Class … hides a global script class», error de parseo que impide cargar el script): al reescribir una View se conserva su cabecera y no se añade `class_name` si no lo tenía; el orquestador instancia la escena y no necesita el tipo (S26b).
- **Una corrutina de un nodo con `queue_free()` pendiente se reanuda** mientras no acabe el fotograma; lo que la corta es el estado del juego (`is_in_combat()`), no la liberación (I-3).
---

## Datos, registries y localización

- **No asumir que un catálogo escanea subcarpetas:** `SkillSystem`/`ItemRegistry` recursan; `ResourceSystem` no (lista hardcodeada `health`/`stamina`/`gold`); `DialogueRegistry` solo desde el Grupo 2; `InteractiveSceneDB` no. Comprobar el `_load_*` real (G3D, G2, S12).
- **Un registry que construye campo a campo ignora en silencio un campo nuevo del JSON** (`DialogueRegistry._load_option_from_dict()`) (G1).
- **Dos ficheros con el mismo nombre en carpetas distintas se pisan al copiar** (diálogo y escena narrativa del briefing); los diálogos llevan prefijo `dlg_` (S13).
- **`ItemDefinition.item_type` es enum cerrado** (`CONSUMABLE`/`EQUIPMENT`/`MISC`): el botín sin mecánica es `MISC` (G3D).
- **Los `.csv` de Godot resuelven claves duplicadas en silencio (gana la última).** Un borrado masivo de duplicados se hace con simulación previa, copia `.bak` y comprobando que cada fila es idéntica a su primera copia (si difiere, cambia el texto visible) (S15).
- **Textos de habilidades en `skills.csv`** (`SKILL_<ID>_NAME`/`_DESC`); una habilidad sin sus dos claves sale como `SKILL_X_NAME` (S15).
- **Un cambio de término visible se hace en todos los CSV que lo usan:** «aguante» → «estamina» tocó `combat.csv`, `skills.csv` e `inventory.csv`; se busca el término en todos antes de cerrar (S25d).
- **Datos específicos de una aventura** en su propia subcarpeta (`data/characters/telmori/`, `data/items/telmori/`), salvo ítems de arma con ranura (por tipo). Localización en un CSV propio por aventura (G3B).
- **Un fichero de iconos genéricos copia el arte;** nunca apunta a la carpeta de una aventura (G4).
- **El kit de skills de una entidad se lee siempre de su `CharacterDefinition`;** una copia paralela se desincroniza al editar el `.tres` (G3B). Los enemigos y refuerzos también (`_get_enemy_kit()`) (IA-0d).
- **`list_known_skills()` son las claves de `starting_skill_values`, no el kit `skills`:** una skill del kit sin valor de habilidad queda invisible para los selectores heredados que usan `list_known_skills()`; se usó a propósito para añadir skills a una IA que aún no debía verlas (las dos de Mira) (IA-0d). Desde IA-3a Mira decide con las candidatas de `Combat` y no quedan selectores heredados.
- **Un recurso con máximo derivado no declara su máximo en `starting_resources`:** un dato inerte que parece mandar engaña a quien edita el `.tres`; se quita y se verifica por el log de registro (`Resources.register_entity()` sin lista da de alta todos los recursos) (IA-0d).
- **`reinforcement_definition_id` no admite tipos mixtos:** un refuerzo sale de una única `CharacterDefinition` (G3C).
- **`Inventory.add_item` devuelve `true` aunque pierda datos** (sobrescribe un no apilable ya presente, recorta al `max_stack`, descarta `custom_state`): quien transfiere pre-valida y comprueba la cantidad resultante (S19b).
- **La documentación decía «máximo 2 compañeros» y el código tiene `MAX_PARTY_SIZE = 3`:** una decisión de diseño que vive solo en un documento no es una regla (S19b).
- **Un id de ítem no tiene por qué coincidir con el nombre de su `.tres`:** `Items.get_item()` avisa y devuelve `null` (S19b).
- **`AttributeResolver.resolve()` solo sirve para derivados:** con un atributo base devuelve 0.0 con aviso; para los base se usa `Characters.get_all_base_attributes()` y `get_active_modifiers()` (S22).
- **Que un ítem declare un bono no garantiza que el motor lo aplique:** se comprueba contra los derivados antes de mostrarlo (el `+2 DES` de las botas no cambia la Iniciativa) (S22).
- **Un dato de un registry compartido no se usa para anotar estado de un uso concreto:** el botín por bolsas de mundo modificaba la tabla de botín compartida y afectaba a todos los enemigos que la usan. Lo que cambia por uso (lo tirado, lo recogido) vive en un objeto propio del uso (`CombatLootSpawner._rolled`) y las definiciones solo se leen (S25e).
- **Una dependencia de nombres entre dos CSV no se deduce del id:** las claves de `skills.csv` no siguen una regla única respecto al id de la skill (`skill.attack.light` → `SKILL_ATTACK_LIGHT_NAME`, `skill.attack.power_strike` → `SKILL_POWER_STRIKE_NAME`); la View no compone claves, las pide al ViewModel (`SkillDefinition.name_key`, `get_attribute_info().skill_name_keys`) y hace `tr()` (S26b).
- **Las habilidades viven en dos sitios y una materialización toca los dos:** el valor (`CharacterState.skill_values`, vía `Characters`) y la instancia (`SkillSystem`). Se escribe el valor primero y la instancia después, solo si falta cada uno, y nunca se sobrescribe un valor existente; un desajuste entre ambos da «Skill not found for entity» al terminar un combate. El materializador va en los puntos de entrada del personaje (creación, carga tras restaurar `skill_values`, alta de companion) y no en `register_entity`, que también registra enemigos (S27b).
- **Categoría y subcategoría de `SkillDefinition` son enums cerrados:** agrupaciones nuevas (áreas) e iconos van en un JSON de UI, no en la definición (S27b).
- **`SaveSystem.load_save_state` reemplaza `skill_values`:** todo lo que se añada por defecto se materializa después, y lo que no se guarda (los valores de los companions) vuelve a su valor base en cada carga (S27b).
- **Una clave opcional en el guardado no exige subir `SAVE_VERSION`:** una partida sin ella carga exactamente igual y un build anterior la ignora. La restauración debe **fusionar** sobre lo ya registrado (los guardados ganan) y **filtrar** ids fuera del catálogo, para no crear valores sin instancia (S27b-2).
- **Una validación que compara con «el jugador» falla en silencio cuando la función se extiende a otras entidades:** `_is_challenge_valid` leía `PLAYER_ID` y entrenar a Mira se juzgaba con el valor del jugador. Al reutilizar un camino para otra entidad, buscar las constantes `PLAYER_ID` del camino (S27d).
- **Una spec puede describir un efecto al revés del código:** «acelera la mejora» frente a un umbral que sube con los atributos. Se comprueba el signo contra el código antes de escribirlo en pantalla; mientras no se decide la regla, texto neutro (S27d). `base_success_rate` es interruptor de progresión, valor al aprender de un libro y valor inicial de materialización (S27b).
- **Un valor ausente en un `.tres` no es un valor ausente en ejecución:** antes de afirmar que un personaje «no tiene» una habilidad se lee la cadena de alta (definición, registro, materialización, carga) (P-1).

---

## Estado, flujo y señales

- **Un overlay/sub-pantalla anidable no depende de `tree_exiting`:** ver `athelia_ui_architecture.md`. Complemento: un orquestador con `_current_overlay` único debe conectar `closed` de cada overlay, o hay que pulsar la tecla dos veces (S17).
- **Con un orquestador de slot único, el overlay abierto se identifica por `scene_file_path` y se aplica una sola regla:** el propio se cierra, otro ligero se ignora, cualquier otro se cierra (S22).
- **Una pantalla anidada oculta debe seguir consumiendo en `_input` la tecla que cierra a su padre:** si no, el evento llega al orquestador y cierra todo (S22).
- **Si el core no emite señales de un estado, el ViewModel puede sondear con un `Timer` hijo solo mientras está abierto,** con razones distintas para «cambió la lista» (reconstruir) y «cambió el tiempo» (actualizar en sitio) (S22).
- **Un `_unhandled_input()` que dispara overlays comprueba `GameLoop.is_input_blocked()`** (G3).
- **Una señal global de cierre puede destruir un contexto anidado:** `SceneOrchestrator._on_dialogue_ended()` se gateó a `GameState.DIALOGUE` (G2).
- **Instanciar una escena tarde puede dejar huérfanos a listeners que dependen de existir ANTES de un evento:** una señal emitida sin oyente se pierde, sin cola ni replay. Factorizar `_ensure_exploration_scene_instantiated()` (G1).
- **Corregir un orden de instanciación puede exponer una trampa de reentrada:** un guard `if estado != X: transicionar_a(X)` escrito para «arrancar la escena sola» puede disparar una transición real en mitad de otra apertura; la condición correcta era `== MENU` (G1).
- **Un dato que debe sobrevivir a una señal síncrona no se guarda en el recurso que se limpia:** `_pending_victory_scene_id` en `GameLoop`, se consume durante `combat_ended` y se descarta justo después (S13). Con el resumen de fin de combate, el orquestador lo consume en el acto y lo retiene en su `_pending_result` hasta «Continuar» (S25d).
- **Retener una salida de estado tras un cambio ya hecho exige bloquear el input mientras tanto:** el combate acaba (`GameState` ya es el final) pero la pantalla sigue abierta; sin `GameLoop.is_input_blocked()` activo, las teclas de exploración y de overlays reaccionan a un estado que el jugador aún no ha dejado (S25d).
- **Una escena narrativa con id inexistente abre un panel vacío sin salida:** validar el id antes de abrir y degradar a `EXPLORATION` (hecho en la ruta de victoria; guarda general pendiente) (S13).
- **Los mensajes `State: A → B` se imprimen después de los logs del handler:** `Handling state: MENU` aparece antes que `State: DEFEAT → MENU` (S14).
- **Reenviar una señal de un autoload a `EventBus` depende de cuántos consumidores reales tiene:** con uno basta reconectar; con varios, puente centralizado en el punto de emisión (S5).
- **Una API pública necesita su propio guard aunque el llamador ya lo tenga:** `request_interaction()` comprueba `is_input_blocked()` y el ViewModel exige además `GameState == EXPLORATION` (`is_input_blocked()` deja pasar `PAUSE` y `MENU`) (S12).
- **El orden de las validaciones define el comportamiento:** la regla que ya está en los datos (`quest_loan`) se consulta antes de la comprobación genérica (`base_value <= 0`) (S16).
- **Un valor nuevo en un `String` de contrato** (`trade_type = "loan"`) solo es seguro si se comprueba quién escucha la señal (S16).
- **Un solo punto de entrada y salida de un estado:** activar y desactivar algo ligado a `COMBAT_ACTIVE` en `_transition_game_state()` cubre victoria, derrota, huida y cualquier cambio directo; emparejar `start_combat()`/`end_combat()` deja fugas si el estado cambia por otro camino (IA-0b).
- **Mismo nombre, dos buses:** `SkillSystem.skill_used` (local) y `EventBus.skill_used` (sin emisor) conviven y el HUD escuchaba la segunda; igual que el puente de `resource_changed` (S5): al conectar una señal, comprobar quién la emite (IA-0b).
- **Un contador, una fuente:** el HUD llevaba sus cooldowns en rondas y `SkillSystem` los suyos en segundos, dos verdades que nunca se hablaban. El dato vive en el sistema y la UI solo lo lee (IA-0b).
- **Refrescar por señal propia, no por orden de conexión:** el sistema emite al terminar de actualizarse (`combat_cooldowns_ticked`) y el HUD se engancha a esa señal, no a `round_started` (IA-0b).
---

## Sesión, guardado y entidades

- **Un guard `has_entity` que no recrea hace que una sesión nueva herede la entidad vieja** (jugador muerto con HP 0 y stats viejos): el guard protege del doble registro, no de la herencia entre sesiones (S14).
- **La carga sobrescribe, no borra:** todo lo que no está en el guardado sobrevive a una carga; el reinicio debe ocurrir antes (S14).
- **La lista de `get_save_state()` es la lista de control de un reinicio:** todo sistema que guarda estado hay que vaciarlo; añadir a mano los diccionarios runtime que no se guardan (`CombatSystem._active_buffs`) (S14).
- **Una baja idempotente necesita guard donde el sistema avisa:** `Characters.unregister_entity()` hace `push_warning` si no existe; los otros cuatro hacen `erase` silencioso (S14).
- **Pasar por `MENU` no limpia al jugador:** lo hace `SceneOrchestrator._handle_main_menu()` + `SessionReset` (S14).
- **Una skill aprendida en runtime se pierde al cargar si `load_save_state()` no puede recrearla** (S10).
- **Un sistema que solo mejora lo que ya existe no cubre «aprender lo nuevo»:** necesita su propio camino de alta (`learn_skill()`) con persistencia (S10).
- **Un consumible con efecto condicional no emite `item_use_success` incondicionalmente:** el consumo cuelga de esa señal (S10).
- **Mover objetos entre entidades invalida las acciones narrativas que asumen el inventario del jugador:** `take_item` falla en silencio (S16).
- **Un `CharacterState.character_name` vacío para toda entidad no-jugador** requiere fallback explícito a `tr(CharacterDefinition.name_key)` (S8).
- **`PartyManager.MAX_PARTY_SIZE` cuenta solo compañeros** (no al jugador): el máximo de 2 es decisión de diseño (S19).
- **Un helper estático (`GameSettings`) comparte la configuración entre ViewModels sin autoload ni core:** `apply_saved()` al arrancar y las intenciones del panel de opciones usan el mismo código, y sin fichero no cambia nada (S23).
- **`playtime_seconds` de `SaveSystem` suma también el tiempo de menú y no se reinicia en una partida nueva:** no se muestra hasta arreglarlo (S23).
- **Una intención que pide una transición a `GameLoop` compara `current_game_state` antes y después:** `enter_*` ignora el `bool` de `request_state_change()`, y si se rechaza nadie emite `game_state_changed`; el ViewModel debe volver por sí mismo a su estado (`MAIN` en el menú, `opened` en el Game Over) (S24).
- **Un estado puesto al preparar la escena sin emitir señal es invisible para quien solo escucha cambios:** la orden inicial de Mira no emite `mira_order_changed`, así que una interfaz necesita además consultarlo o recibirlo al abrirse (IA-3a).
- **Una carga sin líneas de migración significa que el fichero ya estaba en la versión nueva:** la migración se valida con una copia anterior guardada fuera de `saves\`, y con otra editada cuando el valor migrado coincide con el valor por defecto (IA-3c).
---

## Combate y narrativa

- **Un listener de `combat_ended` sin desconectar resucita contenido:** cualquier combate posterior reactiva un guard que solo comprueba flag + «¿existe el nodo?». Desconectar al completar el arco (G3C). *(Con el ciclo actual de `combat_victory_scene_id` este patrón ya no se usa; la lección vale para cualquier listener global.)*
- **Un listener filtrado por `flag_name` no necesita desconectarse,** pero un interactuable de recompensa sin retirar permite repetir oro/ítems sin límite: siempre un segundo listener del flag de cierre del arco (G3D).
- **Limpiar un interactuable de reconexión se engancha a `narrative_flag_set`, no a `narrative_scene_closed`:** una escena que encadena a otra por `next_scene_id` no cierra el panel ni emite el cierre con su `scene_id` (G3C).
- **`NarrativeSceneViewModel` y `ExplorationController` pre-registran `Characters`/`Resources` para enemigos, nunca `Skills`:** no asumir que «la entidad ya está registrada» cubre los tres registros (G5).
- **Una escena de prueba nueva usa nombres de `.gd` y `.tscn` distintos a los de producción** (`combat_production_scene.gd`, no `combat_test_scene.gd`) (G5).
- **Todo lo que libere recursos al acabar un combate se difiere (`call_deferred`):** `character_died` → `GameLoop` → `end_combat()` puede dispararse a mitad de una acción y `Combat` sigue leyendo al objetivo y al atacante; dar de baja en el mismo momento dejó `Resources` y `Characters` sin la entidad (IA-0a).
- **Un `await` después de `combat_ended` no es fiable:** `SceneOrchestrator` hace `queue_free()` de `CombatScene` en esa misma emisión y la corrutina de un nodo liberado no continúa; una llamada diferida a una función estática no depende de la escena (IA-0a).
- **El flujo de una petición del jugador es síncrono** (petición → fase → ejecución → posible fallo → recuperación, todo dentro del `emit_signal`): el controlador apaga el input **antes** de emitir, porque la recuperación lo reactiva dentro de esa llamada (IA-0a).
- **Las señales que `Combat` reenvía se filtran por estado de juego:** `skill_failed` también salta con las skills de exploración (IA-0a).
- **Una guarda que sale si «ya está en el estado» no puede ser la que cambia ese estado:** `_incapacitate_player()` salía siempre porque el jugador ya estaba a 0 PV y sus señales no se emitían nunca; la guarda usa un indicador por combate (IA-0a).
- **Un reloj oculto puede sostener una regla de diseño.** La estamina se regeneraba en tiempo real (10/s): el resultado de una pulsación dependía del reloj y enmascaraba que con 0 de regeneración por ronda el jugador se quedaba sin aguante en 3-4 rondas y que un actor de IA sin estamina cuelga el turno. Al quitar un reloj, revisar los datos y los caminos de fallo que tapaba (IA-0a, IA-0b).
- **Dentro del combate, un cooldown se avanza solo por rondas:** `SkillSystem._process` tiene que salir en modo combate, o los segundos reales descuentan además del tick por ronda (valores fraccionarios, la skill libre antes de tiempo) (IA-0b).
- **El golpe que mata termina el combate dentro de `request_use`** (`character_died` → `GameLoop.end_combat()`): todos los oyentes de `combat_ended` corren antes de que la acción se cierre. El reseteo de cooldowns ocurre antes del `print` (sale `(cooldown 0.0 s)`, esperado) y lo que se notifica después ya no encuentra combate (el golpe letal no cuenta para progresión, y por tanto no sale en las mejoras del resumen) (IA-0b, IA-4c, S25d).
- **Un `Skill not found for entity` al terminar combate** significa que `register_entity_skills()` recibió una lista distinta a `list_known_skills()` (S3B).
- **Una cadena multi-escena cortada antes de tiempo se delata por el `scene_id` de `narrative_scene_closed` en el log** (G3D).
- **Dos sistemas narrativos distintos son fáciles de confundir:** `narrative_event_id` dispara `NarrativeSystem.apply_event()`, no `enter_narrative_scene()` (G3B).
- **Un modificador multiplicativo de combate y un mini-acertijo de objeto sobre objeto se descartaron explícitamente** por falta de un segundo caso real (G3C, G3D).
- **`CharacterState` guarda la referencia a la definición, no una copia:** modificar `Characters.get_character_definition(id)` cambia el `.tres` cargado para todas las entidades que lo usan. Un dato por entidad no puede vivir ahí, y una prueba que lo necesite asigna antes una `duplicate_definition()` al estado (IA-4a).
- **Lo que cambia al evaluarse (moral) se calcula una vez por turno, fuera de la función que repiten los reintentos,** y se guarda en el estado del combatiente (IA-4a).
- **Un combatiente que sale sin morir (`FLED`) sale de todas las listas de objetivos con el mismo criterio:** `PlayerCombatController` seguía apuntando al lobo huido, `Combat` respondía `INVALID_TARGET` y el jugador repetía la misma petición. Se filtra con `Combat.is_fled()` y se escucha `enemy_fled`; releer la lista de `GameLoop` no basta, porque la retirada ocurre después de la señal (IA-0c).
- **Retirar a alguien de una lista de turnos mientras se recorre corrige el índice:** si no, el siguiente se salta. Vale para la huida (aplazada hasta cerrar la acción) y para la muerte por tick, también con listas filtradas al vuelo como `get_active_members()`, donde basta caer para salir de ellas (IA-0c, IA-4c).
- **Una rama genérica que reacciona a la señal de uso de cualquier skill comprueba que la acción en curso es esa skill** (`_pending_skill_context`); hasta IA-0c una skill `SELF` distinta de `dodge` colgaba el turno porque nadie la cerraba (IA-0c).
- **Un daño con una función no lineal (armadura `max(1, daño − armadura)`) se estima grado a grado con las probabilidades de `SkillRoller`, no con un daño medio:** y el camino real llama a las mismas funciones puras, para tener una sola fórmula (IA-0c).
- **Una rama especial se unifica con el constructor genérico declarando en los datos lo que antes deducía por su cuenta:** el buff de `dodge` pasó a `_build_buff()` con `expires_on: "use"` en su `.tres` (el constructor respeta el campo explícito y deduce de `duration` solo si falta), sin cambiar el resultado jugable (IA-0d).
- **Una skill multi-objetivo se resuelve respecto al bando del atacante** (`_get_hit_pool(attacker_id)`): con un conjunto fijo («los enemigos») un barrido enemigo golpearía a sus propios compañeros; el fallo es latente hasta que existe una skill así, y se prueba con una skill real leída de su definición, no con el tipo supuesto (`sweep` es `MULTI_ENEMY`, no `AREA`) (IA-0d).
- **Una prueba con entidades inventadas hereda las reglas de bando del sistema que prueba:** tras hacer `_get_hit_pool()` relativo al atacante, `ia0c_test` rompió porque su barrido lo lanzaba un aliado; se ajustó a un atacante no aliado y el caso de aliado lo cubre `ia0d_test` (IA-0d).
- **Un módulo de defensa debe calcular el desbordamiento antes de gastar el recurso:** si resta primero y `ResourceState` recorta a 0, el exceso nunca se detecta y la defensa absorbe gratis (IA-0d).
- **Un dato que la IA necesita y el sistema solo tiene privado se expone con un envoltorio público mínimo, no leyendo el miembro privado:** `Combat.get_side()` y `get_combatant_ids()` envuelven `_is_ally()` y la misma lógica de `_get_opponents()`; la lógica queda duplicada y se anota para unificarla. La prueba de contrato escanea `core/ai/` buscando `\b(Combat|GameLoop|Party|Resources|Characters|Skills)\._[A-Za-z]` (IA-1a).
- **Lo que se necesita al cerrar un combate se captura antes de `combat_ended`:** `end_combat()` vacía `participants`, `turn_order` y la ronda, y los oyentes se atienden en orden de conexión (primero los autoloads, en el orden de `project.godot`): cuando la escena escuchaba, `Combat` ya había borrado huidos y buffs y la telemetría nunca registró `fled`. El dato se construye en el dueño y se entrega en una señal anterior (`combat_result_ready`) (IA-1b, IA-4c).
- **Lo que se sortea al ganar se sortea en core, en la señal de resultado, no al pintar:** el botín se tira en `CombatLootSpawner` al recibir `combat_result_ready` de una victoria y queda a la espera; la interfaz solo lo lee (`take_rolled_loot()`) y lo entrega. Así el azar no depende de si hay arena y el banco de pruebas es determinista; el coste es que sin arena (escala 0) no hay resumen y no se entrega nada (S25e).
- **Un observador que escribe nunca altera lo observado:** el logger usa su propio `RandomNumberGenerator` (nunca `randi()`/`randf()` globales ni el RNG de IA), no hace `await`, no lanza excepciones y ante un fallo de escritura se desactiva con un aviso; una prueba lo verifica con la semilla global (IA-1b).
- **Un estado que vive por combate y otro por combatiente son dos objetos:** el RNG de IA es por combate y el perfil por combatiente, así que un contexto por combate (`CombatAIContext`) reúne ambos; lo crea y libera la escena de combate, que ya spawnea cada IA (también los refuerzos) (IA-1a).
- **Un fallo de acción tiene un único gestor y un único sitio que cierra el turno:** si `Combat` cierra el turno por su cuenta ante `INVALID_TARGET` y la IA también reintenta, el reintento llega tarde o se cierra dos veces. El gestor es la IA (`AIActionRequester`), `Combat` solo informa del fallo, y una prueba comprueba que toda acción acaba en exactamente un `combat_action_completed` (IA-1c).
- **Un reintento anidado es una petición dentro de la emisión de la anterior:** el `request_id` pendiente se guarda antes de emitir y las respuestas con un id ajeno se ignoran; el cierre de la petición fallida no debe contar como resultado de la recuperada. Por eso el OK de un reintento puede quedar en el log con un `event_seq` menor que el fallo que lo causó: se correlaciona por `decision_seq`/`request_id`, no por el orden de línea (IA-1c).
- **En una selección ponderada, si la flexibilidad supera la dispersión de las puntuaciones, la elección es casi uniforme** (incluidas las acciones sin efecto): flexibilidad, pesos y escalas se revisan juntos con las puntuaciones reales, no por separado (IA-2a).
- **Una consideración normalizada contra una referencia muy distinta de la escala real queda inerte** (daño ≈0,5 frente a una referencia de 10, mientras la defensa estimada satura a 1): antes de fijar pesos se vuelcan las candidatas reales con una sonda (IA-2a).
- **Reutilizar una función que consume RNG para algo que el llamador no usa cambia las decisiones siguientes:** se añade un parámetro para saltarlo, con el valor por defecto que conserva el comportamiento anterior, y la prueba compara el estado del RNG (IA-2a).
- **Lo que no tiene sentido hacer se filtra antes de puntuar, en la capa de decisión:** una candidata sin efecto que sigue en la lista compite en el sorteo y hasta recibe bonus; el filtro va en `decide()` y `evaluate()` sigue puro (IA-2b).
- **Una señal de «empieza el turno» puede llegar antes de que se pueda actuar:** `player_turn_started` precede a `PLAYER_ACTION_SELECT`, y que un menú exista y responda no prueba que esté bloqueado por turno. Quien necesita saber si se puede actuar escucha el cambio de fase y pregunta a la autoridad (IA-3b).
- **Un estado inicial que no emite señal necesita una API de lectura** en su dueño, y la interfaz debe saber en qué orden entran ambos en el árbol (IA-3b).
---

## UI y Design System (solo lo no cubierto en ui_architecture)

- **Un componente del DS lee sus propiedades en `_ready()`:** fijar `variant`, `btn_size`, `min_square`, `icon_backdrop` antes de `add_child()`; un `custom_minimum_size` previo se pisa en parte (S13).
- **Una raíz que `extends UIPanel` fija `padding` antes de `super._ready()` y siempre llama a `super._ready()`** (S16, S18).
- **Tipar un `@onready` con la clase del componente delata una instancia equivocada:** falla en `@implicit_ready` con «Trying to assign value of type 'Button'…» (S16).
- **Un `Label` con elipsis tiene anchura mínima 0:** poner un suelo de anchura o expandir el contenedor (S16).
- **Estado visual por fila con tokens y `disabled`, no con `modulate` del contenedor** (S16).
- **No comprobar métodos por nombre** (`has_method("_update_display")`): método público explícito (S16).
- **Mensajes con altura reservada:** vaciar el texto en lugar de ocultar el `Label` (S16).
- **`mouse_exited` llega al padre al entrar en un hijo:** comprobar `get_global_rect()` antes de apagar el hover (S16).
- **`ScrollContainer` + `size_flags_vertical = 3` reparte el hueco a partes iguales:** reservar la altura natural con `custom_minimum_size` (S15).
- **Un margen en píxeles atado a un hermano proporcional se rompe al cambiar de tamaño:** calcular desde el borde real del hermano y recalcular en `resized` (S15).
- **Sin foco inicial, el teclado no tiene a quién llegar:** `grab_focus()` diferido; el estilo `focus` por defecto puede recortarse, usar el `hover` del propio botón (S15).
- **`stretch/mode = canvas_items` ablanda el texto (≈15 %):** descartado. Verificar que la configuración se guardó (`Select-String` sobre `project.godot`) antes de medir un experimento (S15).
- **Un icono claro sobre fondo claro no destaca por sí solo:** disco oscuro o interior más oscuro en el arte (S13).
- **Un panel proporcional sin tamaño máximo se ve vacío a pantalla completa:** tope + centrado + fondo opaco con `mouse_filter = STOP` (S18).
- **Una etiqueta bajo cada slot de equipo no cabe en 648 de alto con seis slots:** va dentro del slot (S18).
- **Una rejilla con columnas variables usa el ancho real del `ScrollContainer` menos una reserva para la barra de scroll** y un pool de slots (S18).
- **Lo que no cabe en la capacidad se muestra con borde de desbordamiento, no se descarta** (S18).
- **Los bonos de equipo suman solo `add`;** `mul` y `override` no se pueden sumar sin ambigüedad. Las estadísticas mostradas son valores **base** (S18).
- **Un `.tscn` creado a mano sin UID:** Godot lo regenera y avisa; es inofensivo (S18). Lo mismo un `.tres` de skill sin `uid` en la cabecera (IA-0d).
- **Una clase interna de la View (`ColumnView`) evita duplicar el pintado de dos columnas idénticas** (S19).
- **Una View puede pintar sin `ItemInstance`:** `UISlot.set_definition(definition, quantity)` basta (S19).
- **Un widget con ocultado automático lleva su propio `Timer` hijo:** un mensaje nuevo reinicia la cuenta (S17).
- **`ui_cancel` se consume con `set_input_as_handled()` en la propia pantalla;** el input no manejado se propaga de hijo a padre, y en anidado cierra la capa más profunda (S17).
- **El puente de ítems emite `item_use_success` también al equipar:** el mensaje de «equipado» sale del evento de equipo (S17).
- **Un snapshot de mochila no asume que el equipo sale del inventario:** un ítem equipado aparece también en la mochila (S17).
- **Un ViewModel nuevo no se instala antes que su View** si la View antigua usa su API (el proyecto dejaría de compilar): se entregan juntos; lo que se puede validar antes (un `.csv`) se instala aparte (S19).
- **Al reconstruir un ViewModel muerto, comprobar qué cubre frente a lo que hace la pantalla real** (S17).
- **Dos compañeros de prueba con la misma definición se llaman igual:** para probar pestañas, nombres distintos (S19).
- **Un componente compartido gana una señal nueva y mantiene la antigua** (`slot_item_dropped` tras `slot_drop_received`) (S19).
- **Un control con anclas opuestas distintas ignora `size`** y avisa en cada cambio: se mueve `offset_right` (o `offset_bottom`); la animación también apunta a la propiedad `offset_*`, no a `size:x` (S19b).
- **Un componente sin consumidores previos esconde defectos en su `.tscn`** (raíz `visible = false`, relleno de 40 px fijos, ancho calculado antes del layout): al adoptarlo se revisa la escena además del script (S19b).
- **`tr()` no existe en funciones estáticas:** un helper que traduce es una instancia `RefCounted` (S19b).
- **Extraer un cálculo compartido entre dos ViewModels obliga a mover sus clases de datos a un fichero propio:** si siguen siendo internas de uno, el helper y el ViewModel se referencian en círculo (S19b).
- **Un recurso que se regenera (estamina) emite sin parar:** va con razón propia agrupada por frame, no repinta la pantalla entera (S19b).
- **Resaltar los destinos de un arrastre** se hace desde `NOTIFICATION_DRAG_BEGIN/END` con `gui_get_drag_data()`, y es opt-in: un slot que acepta cualquier cosa resaltaría siempre (S19b).
- **Un `Label` ignora el ratón:** para un tooltip, `mouse_filter = STOP` (S19b).
- **El estado de selección vive en el ViewModel y un error de asignación no lo limpia:** si lo hace la View, cambia el estado sin repintar y la pantalla miente (S20).
- **Una acción destructiva no se esconde en un segundo clic:** botón explícito; el clic sobre lo ya seleccionado solo deselecciona (S20).
- **Filtrar los candidatos por compatibilidad en vez de listar todo y rechazar** vuelve inalcanzables los errores de asignación; se conservan como salvaguarda del ViewModel, y no se pueden validar desde la interfaz (S20).
- **Un clic que nace en un nodo que el repintado destruye** exige repintado diferido (`call_deferred`) (S20).
- **Una View que muestra costes de recursos traduce `RESOURCE_<ID>_NAME` con fallback a `id.capitalize()`:** un recurso sin clave (`focus`) no sale crudo, pero conviene darla de alta (S20).
- **Dos líneas (etiqueta + nombre) caben donde una sola línea con todo no:** para tarjetas anchas con dos datos, apilarlos (S20).
- **`UIResourceBar` fija su alto mínimo en 14 px en su `_ready()`:** una barra fina se rebaja después de ese `_ready` (en el `_ready()` del padre; si la barra se añade más tarde, `bar.ready.connect(…, CONNECT_ONE_SHOT)`) (S21).
- **Un `Label` con elipsis junto a otro `Label` expansivo se queda sin sitio (ancho mínimo 0):** los valores cortos (porcentajes, cantidades) llevan `OVERRUN_NO_TRIMMING`; el elástico es el nombre (S21; reapareció en S26b con los valores de los derivados, que se quedaron sin ancho).
- **Un `UIButton` `PRIMARY` deshabilitado es ilegible:** la View cambia a `SECONDARY` mientras esté deshabilitado (el arreglo de raíz está en el componente y afecta a todas las pantallas) (S21).
- **Seleccionar no repinta:** cambiar la selección actualiza el estilo de las fichas existentes; repintar la lista pierde el scroll. Cuando hay que repintar, se guarda el scroll y se restaura tras `await get_tree().process_frame` (S21).
- **Informar del resultado real del core, no de que la llamada no falló:** `execute_learning_session` devuelve `improved`/`roll_failed`/…; mostrar «Mejoró» tras una tirada fallida miente (S21).
- **Una definición única de «puede hacerse» en el ViewModel** (`is_trainable`) y un motivo con prioridad; la View ni la recalcula ni la reordena (S21).
- **Un coste ≤ 0 no se muestra** («Coste: 0 Estamina» en una habilidad pasiva) (S21).
- **Un componente de pantalla de solo script (`PlayerMenuRow`) evita `Label.new()` en la View** y permite actualizar en sitio sin crear nodos (S22).
- **Las acciones con `physical_keycode` se muestran con `DisplayServer.keyboard_get_keycode_from_physical()`:** si no, la letra mostrada depende de la disposición del teclado (S22).
- **`UIResourceBar` pinta su valor a 10 px:** para un texto legible, «actual / máx» va en una etiqueta aparte (S22).
- **Centrar un panel que sigue a su contenido:** anclas al centro + `grow_horizontal/vertical = BOTH` + offsets a 0. `set_anchors_and_offsets_preset(…, MINSIZE)` congela los offsets con el mínimo provisional del momento (paneles descentrados, un modal que se estira en vertical) (S23).
- **Un `Label` con `autowrap` en un modal corto puede dar un mínimo enorme si se mide antes de recibir su ancho:** sin autowrap en textos cortos de modales (S23).
- **Una View con subpaneles oculta la columna de botones mientras hay un subpanel** (velo + foco): si solo se apaga con un velo, los botones de detrás siguen enfocables por teclado y se ven al fondo (S23).
- **Un panel anidable con señal `closed` y sin autoliberación sirve para varios huéspedes:** `OptionsPanel` vive hoy en el menú principal y mañana puede vivir en un menú de pausa sin cambios (S23).
- **Al volver al panel principal, el foco vuelve al botón que abrió el subpanel,** y en un modal destructivo empieza en la acción segura (Cancelar) (S23).
- **Un control de opciones sin sistema detrás no se enseña:** los sliders de volumen no controlaban nada porque no hay buses ni audio. se dejan en la escena, ocultos tras una constante, y se anota el pendiente (S23).
- **Un `Control` con `mouse_filter = IGNORE` (`TitleBackdrop` y sus hijos) deja pasar los clics:** la pantalla que debe bloquearlos pone `STOP` en su instancia, sin tocar el componente compartido (S24).
- **Un valor de escena que el script sobrescribe en `_ready()` es un literal muerto** (el color del `Backdrop` de inventario y Party): ensucia la auditoría de `Color(` y se quita del `.tscn` (S24).
- **Un botón con ancho por fracción de pantalla (`custom_minimum_size.x` desde la View, recalculado en `size_changed`) y `SHRINK_CENTER` no depende del idioma ni del texto** (S24).
- **Una pantalla que arranca oculta y la muestra el orquestador se previsualiza con una escena temporal en `test/`** (con una constante de idioma); la retira el propio spike (S24).
- **`OptionButton.select()` reescribe el texto del botón:** un texto propio («Orden: X») y su tooltip se ponen después; con ids de texto, la entrada se identifica por metadato y se fija un ancho mínimo para que no baile (IA-3c).
- **Un panel que debe resistir los clics durante un retardo se desactiva con una bandera propia (`_input_enabled`) y se reactiva a la vez que toma el foco:** deshabilitar solo los botones deja pasar Intro; el resumen de combate espera 0,8 s para que el jugador no cierre sin verlo (S25d).
- **Un texto de botón que cambia con el estado (con o sin atajo) lleva dos claves, no una concatenación:** «Continuar (Intro)» y «Continuar» son claves distintas, porque el atajo pasa a otro botón cuando hay botín pendiente (S25e).
- **Una sección que puede quedar vacía no aparece, o se vuelve visible con una línea explícita:** el resumen oculta «mejoras» cuando no hay ninguna y el jugador creyó que fallaba; queda como pendiente decidir la línea «Ninguna mejora» (S25d).
- **Un `Label` con `autowrap` y recorte (`text_overrun_behavior`) en un contenedor sin ancho propio se queda sin texto visible** (el nombre del personaje en el resumen): para un valor que siempre debe verse se desactivan ambos en código (S26c).
- **`UIPanel` no tiene variante con borde de color de grupo:** se sustituye su stylebox con `UITokens.make_stylebox()` **después** de su `_ready()`; nada de `StyleBoxFlat.new()` en la View (S26b).
- **Lo que el ViewModel no guarda y la pantalla necesita para pintar vive en la View como estado de presentación,** fijado al recibir la razón que lo origina (el orden visual de los dados se fija en `rolled`/`rerolled`; el ViewModel solo conserva los dados sin asignar) (S26b).
---

## Proceso y herramientas

- **Cuando una spec da una hipótesis como causa, reproducir antes de arreglar** (16c) (S19). Las cifras de una spec se comprueban contra el árbol de nodos real (S15).
- **Una línea que falta en el Output delata un bug:** comparar el Output con la secuencia esperada, no solo buscar errores (S19). En IA-0b la ausencia de `🔋` y de `disponible de nuevo` en el log reveló el campo sin guardar y el parche omitido.
- **Los parches «buscar → sustituir» usan anclas de una sola línea:** las de varias líneas fallan con tabuladores y finales de línea de Windows, y un ancla mal aplicada puede borrar otra línea sin aviso (IA-0a).
- **Para renombrar una señal, buscar `emit_signal("x"`, `x.emit(` y `x.connect(` por separado:** el HUD de combate emitía con `.emit({` y la primera búsqueda no lo vio (IA-0a).
- **Los parches «buscar → sustituir» comprueban que el ancla aparece exactamente una vez y no asumen la sangría;** en funciones largas, vigilar las comas al añadir claves a un diccionario. Mismo criterio para parchear documentación (S18, S19, S16).
- **Un script de PowerShell 5.1 sin BOM corrompe los acentos literales:** escribirlos con `[char]0xE9` o mantener el script en ASCII; los CSV se leen y escriben como UTF-8 conservando BOM y saltos de línea (S15).
- **Las rutas relativas de .NET (`[IO.File]::…`) se resuelven contra `C:\Windows\system32`, no contra `Get-Location`:** un script de PowerShell las construye con `Join-Path (Get-Location) …`. Y un bloque de GDScript pegado en la consola pierde las tabulaciones: el código va al editor, no a un here-string (IA-0d).
- **`Select-String` no distingue mayúsculas por defecto:** `Items\.` casa con `bag_items.`; para auditar el contrato MVVM usar `-CaseSensitive` (S17). Un patrón también casa con líneas preexistentes parecidas: contar bien el número esperado de coincidencias antes de dar un parche por mal aplicado (IA-0d).
- **`Get-ChildItem data\characters\*.tres` no entra en subcarpetas:** para localizar un recurso usar `-Recurse` (`companion_mira.tres` está en `companions/`) (IA-0d).
- **Una prueba aislada de un componente con ítems de respaldo** evita depender del estado del juego (`ui_slot_drag_test`) (S18).
- **Un script de depuración temporal (autoload con teclas) permite probar casos que el juego no produce** (0 y 2 compañeros), pero sus acciones destruyen estado: no se guarda con él activo, se restaura el guardado después y se retira (con su autoload) antes de cerrar el spike (S19).
- **Un dato de prueba de un spike anterior altera la siguiente validación** (`inventory_slots` reducido, `Huecos 6/7`): devolverlo a su valor real (S19).
- **Un spec puede dar por hecho un comportamiento que nadie implementó** (Esc en el inventario): comprobar con `Select-String 'ui_cancel'` antes de validar (S17, S20: Esc en el Loadout).
- **Un contexto de apertura sin llamadores ni acción de input no se puede validar en partida:** se verifica por inspección y se registra como código muerto (`open_loadout()`) (S20).
- **Un conteo de claves o de campos en una spec se comprueba contra el código** (6 `LOADOUT_ERROR_*` en la spec, 7 en el código) (S20).
- **Una prueba con un id mal escrito se hace a propósito** para validar el fallback (S13).
- **Un script de reinicio con simulación previa y copia `.bak`** antes de cualquier borrado masivo (S15).
- **Las teclas F5-F8 son atajos del editor** (F8 detiene la ejecución, F5 la lanza): las herramientas de depuración usan otras (Insert, Inicio) (S19b).
- **Una hipótesis de la spec se prueba con un caso que de verdad la ejerza:** la primera prueba de la 16c tenía la lanza en el jugador y funcionaba; el fallo solo aparece con ella en un compañero (S19b).
- **Seis parches en un mismo fichero se entregan como fichero completo:** un parche mal colocado da un error de compilación en un sitio que no es el del cambio (S19b). Desde el Spike 25 las entregas son zips de ficheros completos con ruta relativa al proyecto (`Expand-Archive … -Force` sobre la carpeta del proyecto).
- **Una herramienta de depuración que mete el juego en estados imposibles** (lanza prestada en un compañero tras bloquearlo en la interfaz) es la única forma de probar una corrección de compatibilidad con partidas antiguas (S19b).
- **Un parche de un fichero lleva un único camino:** dos instrucciones solapadas (un parche con ancla y un bloque «pégalo al final») dejan constantes duplicadas. Si una ancla no coincide, se comprueba primero qué hay (`Select-String`) antes de pegar nada (S23).
- **El editor ejecuta el juego incrustado en la pestaña Game, que solo admite modo ventana** («Embedded window only supports Windowed mode»): la pantalla completa se prueba con el juego en ventana propia o exportado (S23).
- **Una comprobación del paquete Fase 0 con `Select-String` sobre las líneas clave (`_feedback_timer`, `consume_pending_quickload`) confirma si el paquete adjunto coincide con el código actual** antes de fiarse de él (S23).
- **Quitar un nodo de depuración referenciado por `$Nombre`:** primero el script (`@onready` y usos), después los `.tscn`; al revés da error al cargar (S24).
- **Tras aplicar un parche, comprobar con `Select-String` que su identificador nuevo está en el fichero antes de probar:** una prueba «ok» no demuestra que el cambio estuviera aplicado (el `_recover_if_transition_rejected()` del menú, S24; el `if _combat_mode: return` de `SkillSystem._process`, IA-0b, que se delató porque el número de línea de `process_cooldown` no coincidía con el esperado).
- **Un setter temporal con `print_stack()` sobre el campo sospechoso** (`current_cooldown`) dice quién lo cambia sin leer todo el código; se retira al cerrar el spike (IA-0b).
- **Los cambios temporales de validación llevan una marca fija (`TEMPORAL IA-0c`, `TEMPORAL IA-0d`, `TEMPORAL IA-1c`) y su retirada se comprueba con `Select-String` sobre la marca y sobre `seed(`** antes de cerrar el spike (IA-0c, IA-0d, IA-1c).
- **Una comparación de cifras con semilla solo vale con el mismo estado inicial completo:** si cada ejecución crea un personaje distinto, no es comparable; la prueba automática con ids de definición fijos sí (IA-0c).
- **Una prueba de Monte Carlo silencia el Output (`Engine.print_to_stdout = false`) y lo restaura al terminar;** usa ids de definición reales (`companion_mira`, `telmori_wolf_base`; el jugador no tiene `.tres`) (IA-0c).
- **Una prueba automática lee los datos reales en lugar de suponerlos** (tipo de objetivo de `sweep`, kit de cada enemigo): una prueba que asume el dato falla por la suposición y esconde si el código está bien (IA-0d).
- **`Resources.get_resource_state` da error si el recurso no existe:** una comprobación silenciosa (costes de las candidatas) usa `has_resource` (IA-0c).
- **Un `print` al cargar un recurso con el valor leído** (`Loaded definition: stamina (combat_regen_per_round=…)`) separa «dato no guardado» de «código equivocado»; es inocuo y se queda (IA-0b).
- **Un patrón de auditoría amplio (`Label.new`) da falsos positivos en listas dinámicas:** el que cuenta es `Color\(|modulate`; los ficheros `*_test*` y `*_bak*` se filtran por nombre, no solo por carpeta (S24).
- **Un informe puede listar como pendiente algo que ya no existe** (`DebugPartyTool`): comprobar antes de planificar su retirada (S24).
- **Una sonda `EditorScript` (Ctrl+Shift+X) con líneas `[PASS]/[FAIL]/[INFO]` contrasta hipótesis de motor** (congelado, `duplicate`, RNG) antes de diseñar sobre ellas; es temporal, marcada `TEMPORAL IA-<x>`, y se borra al cerrar. En una sonda no se pueden usar métodos de comprobación por nombre sobre tipos nativos (`PackedStringArray.has_method` da error) (IA-1a).
- **Un registry de recursos exige que el id coincida con el nombre del fichero:** así copiar un `.tres` no crea duplicados silenciosos, y la prueba de carga usa un directorio temporal en `user://` con casos buenos y rechazados (IA-1a).
- **Una prueba que provoca errores a propósito lo anuncia en su salida:** crear un directorio bajo un fichero o lanzar un comando inexistente deja líneas rojas en el Depurador; se marcan como esperadas para no confundirlas con fallos (IA-1b). Lo mismo las líneas `pasa el turno (...)` de `ia1c_test` (IA-1c).
- **Un fichero entregado que «no hace nada» puede ser un fichero no copiado:** el `combat_production_scene.gd` de la entrega no estaba en la carpeta (mismo tamaño y fecha que el anterior). Antes de depurar, el `Select-String` del identificador nuevo y, si falta, comparar tamaño y fecha de modificación (IA-1b).
- **Tras entregar un fichero por el puente del dispositivo, se re-stagea y se compara el tamaño en bytes:** la caché de outputs/staging puede servir contenido viejo (el mismo tamaño que antes delata que el commit no llegó); se espera unos segundos, se re-stagea y se vuelve a entregar con el `mtime` nuevo. Una copia staged antigua tampoco se lee sin re-stagear antes (IA-1c). Antes de parchear un fichero se re-stagea desde la carpeta del usuario: puede haber cambiado desde la última lectura (S25).
- **Un valor de la spec que no discrimina el caso no sirve como prueba:** `0.0012345` frente a `0.0012346` no distinguía `full_precision`; `0.1 + 0.2` frente a `0.3` sí (IA-1b).
- **En una prueba, una línea `[SKIP]` no es un fallo de código:** significa que no se pudo preparar el escenario (por ejemplo, no hay protagonista); se informa y se pregunta, no se da por buena (IA-1a).
- **Un fallo de IA se fuerza con un parche marcado en el productor de la petición** (una skill inexistente o un objetivo inválido en la primera petición de un enemigo): ejercita la recuperación real de punta a punta, que una prueba con combate simulado no cubre; la validación es el log con los ids correlacionados (IA-1c).
- **Al retirar un bloque temporal se comprueba la línea contigua:** junto con el parche se borró el comentario que servía de ancla (IA-3b).
- **Al cambiar un contrato se vuelven a pasar las pruebas de las fases anteriores que lo tocan:** IA-1c quitó un cierre de `Combat` y `ia0c_test` quedó rota sin que se notara hasta IA-2a (IA-2a). `.\test\run_ia_tests.ps1` ejecuta todas las `ia*_test.tscn` y se da por buena con «0 fallos» y «errores de script: 0» en cada una (S25).
- **Una prueba de «el código de producción no conoce el banco» busca cadenas concretas** (`SimPlayer`, `CombatSimRunner`, `CombatReport`, `res://test/tools`, `combat_sim`) en `core/`, `scenes/` y `ui/`: un comentario nuevo que las nombre la rompe, así que antes de entregar se busca con `grep` esas cadenas también en los comentarios (S25e).
- **Una prueba que comprueba un «valor por defecto» leyendo un `.tres` real se rompe cuando alguien lo rellena:** el defecto se lee en un recurso nuevo (`CharacterDefinition.new()`). Estuvo rota desde IA-1a sin que se viera (IA-2b).
- **Una acción que depende del sorteo no se valida esperando a que salga:** se fuerza una vez con un parche marcado y se comprueba por log (`recover` no salió en una partida de 13 rondas) (IA-2b).
- **Un modificador de la puntuación se valida en el desglose, no en lo que la IA acaba eligiendo:** el sorteo puede escoger otra candidata y la orden puede quedar sin efecto porque la candidata marcada no es pagable; se comprueban `order_applicable`, `order_reason` y `order_bonus` por candidata en el `.jsonl` (IA-3a).
- **Un umbral que casi nunca se alcanza se valida subiéndolo en la copia del perfil de ese combate** (`state.profile` es un duplicado), con un parche marcado: ejercita el camino real sin tocar los `.tres` (IA-4a).
- **Una entrega de muchos ficheros se aplica con un script que comprueba el SHA-256 de todos antes de copiar ninguno** (se puede repetir sin riesgo); la carpeta del paquete lleva `.gdignore` y se borra después, o duplica las búsquedas (IA-4a).
- **`user://` de este proyecto en Windows es `%APPDATA%\Godot\app_userdata\Athelia_Desa`:** `use_custom_user_dir` en `project.godot` no lo cambia; no se deduce la ruta, se comprueba (IA-4a).
- **Para probar un método de una escena sin ejecutar su `_ready()`,** se añade un `Node` vacío al árbol y después se le asigna el script: las rutas `/root/...` funcionan y no arranca nada más (IA-3c).
- **Para retirar un elemento de un `GridContainer` sin mover al resto, se oculta el hijo y no su envoltorio:** el envoltorio visible conserva el hueco (IA-4b).
- **Un desbordamiento de layout calculado sobre el papel no sustituye a una captura:** se estimaron ~12 px y en pantalla se perdía media ficha o más; la resolución mínima se mira con el máximo de enemigos (IA-4b). Lo mismo con un panel «centrado» creado por código: solo una captura (la 25d lo mostró arriba a la izquierda) distingue lo que el árbol de nodos da por bueno (S25d).
- **Un parche temporal que sustituye todos los usos de un parámetro provoca `UNUSED_PARAMETER`:** al validar parece un aviso nuevo del cambio; se deja el parámetro en uso o se avisa al entregarlo (IA-4c).
- **Antes de dar una cifra de un log, comprobar en el código si es previa o posterior a la mitigación:** el `damage` de `action_result` es la tirada antes de armadura; el aplicado sale de `before.target_health − after.target_health`. Una conclusión sacada del bruto fue falsa dos veces (IA-5a).
- **Una métrica saturada deja de discriminar:** con armadura ≥ 4 las victorias valen todas 100 %; la comodidad (PV finales) sigue moviéndose. Se miden los dos y se afinan los pasos (armadura 1, 2, 4) donde cambia la curva (IA-5a).
- **Una serie comparable usa la misma semilla por combate** (`seed-base` + índice) y un `scenario_hash` que incluya lo que varía (perfil, encuentro, orden, armadura): dos variantes se comparan combate a combate y no se mezclan por error (IA-5a).
- **En `--headless` un `class_name` nuevo puede no resolverse** (caché de clases sin regenerar): las herramientas de `test/tools/` se enlazan con `preload` (IA-5a).
- **Una prueba de «el código de producción no conoce el banco» busca rutas concretas** (`res://test/tools`), no `res://test/`: escenas de prueba antiguas de `scenes/` referencian scripts de `test/` y no tienen que ver (IA-5a).
- **`skill.combat.defend` y `skill.combat.flee` no tenían `.tres`** hasta la 25a: una prueba que exige definición para toda skill de una política los trataba como acciones especiales (IA-5a, S25a).
- **Un `Callable` por nombre de método privado de otro sistema se anota como acoplamiento:** el runner desconecta manejadores de `SceneOrchestrator` por nombre de método privado; pendiente de un método público (IA-5a). El nombre `SceneOrchestrator._on_combat_ended` no se renombra por eso (S25d).
- **`apply_buff` marca `skip_first_tick`:** una prueba que quiera ver el efecto de un tick tiene que contar con el primero, que no hace nada (IA-4c).
- **Las series de combates aislados son un techo optimista:** cada combate empieza con la salud al máximo; con el mismo equipo 96–99 % de victorias aislado frente a 27 % encadenado sin pociones. El equilibrio se mide con cadenas que arrastren la salud (IA-5b).
- **El banco de pruebas parte del personaje real, no de uno inventado:** los atributos de referencia infravaloraban al protagonista de la partida guardada y desplazaban toda la curva; se copian de la partida (IA-5b).
- **El `scenario_hash` incluye valores que cambian durante una cadena** (progresión de skills): una cadena fragmenta el informe en muchos hashes (24 en `b2_chain`); las cifras agregadas se sacan de `runs.jsonl` (IA-5b).
- **Entre dos `start_combat` hay que llamar a `GameLoop.enter_exploration()`:** `end_combat("victory")` deja el estado en VICTORY. `PartyManager` revive a los companions con 1 PV en victoria o escape (IA-5b).
- **Un parche con anclas de varias líneas o con tabuladores contados a ojo falla:** se reconstruye el fichero entero con un script y se entrega completo, o se usan anclas de una línea solo ASCII y se comprueba su unicidad antes de escribir (IA-5b).
- **Un informe de cierre solo lleva cifras que salen de una serie citada:** las demás se remiten al `report.md` de la serie (IA-5b).
- **Un rediseño de interfaz que no debe cambiar las reglas se prueba con la misma serie del banco antes y después:** la 25a, 25b y 25c dieron series idénticas (238/300 en la 25c); si la serie se mueve, el rediseño tocó reglas (S25).
- **La huida por moral con sucesos acumulativos que no caducan es un suceso de final de combate:** el valor solo baja por aliados muertos, golpes grandes y salud, así que un enemigo se rompe cuando ya han caído casi todos los demás; mover el umbral cambia la probabilidad de sobrevivir hasta ese punto, no el momento de la primera huida (IA-5c).
- **Un umbral que coincide con un escalón de penalización no cambia nada con `≤`:** `broken` 25 con 15 por aliado muerto rompía exactamente al quinto muerto; se comprueba `value_after` en `morale_change` del log antes de lanzar la serie (IA-5c).
- **Tocar el umbral de un perfil mueve la tasa de huida de los demás** (`outnumbered`, aliados activos): cada serie mide todos los perfiles, y la tasa se calcula sobre los enemigos del perfil, no sobre sus acciones (IA-5c).
- **Una métrica se implementa con la magnitud que dice la decisión:** el reparto de daño se midió como infligido cuando la decisión pedía recibido, y la conclusión quedó coja; el informe lleva las dos y los PV recibidos por combate de cada personaje (IA-5c).
- **El daño recibido por combate está sesgado por la supervivencia:** quien vive más recibe más golpes; se compara por ronda y junto con la tasa de incapacitados (IA-5c).
- **Un buff de combate caduca al inicio del siguiente turno de su dueño** (`_expire_turn_buffs`), no del jugador: `duration: 1` en una skill de Mira cubre una fase enemiga completa; su huella en el log es el aumento de impactos al mínimo (1 PV) (IA-5c).
- **Una prueba de techo (llevar un valor a un extremo, como `protect` de 8 a 20) distingue «magnitud insuficiente» de «diseño que no puede»:** si empeora de forma monótona, el problema es el diseño. Después se restaura el dato y se comprueba con `Select-String` antes de la serie siguiente (IA-5c).
- **Con N ≈ 300 el error estándar de una tasa de victorias es ≈ 2,5 puntos y el de una diferencia entre series ≈ 3,5:** lo que queda por debajo de unos 7 puntos se apoya en el mecanismo visible en las acciones por perfil, no en la tasa (IA-5c).
- **La carpeta de una serie es solo una etiqueta:** la orden y la configuración reales van dentro del informe (`orden de Mira: …`); si el nombre es erróneo, se anota en el informe y no se renombra el log (IA-5c).
- **Un campo añadido al contrato de un ViewModel se prueba en cada método que lo devuelve:** `skill_name_keys` solo se comprobaba en `get_summary_data()` y no en `get_attribute_info()`; la prueba mira además que cada clave traduzca (`tr(clave) != clave`), que es lo que delata un «Falta la clave» (S26d).
- **Tras insertar líneas en un `match` o en un bloque con tabuladores, se comprueba la indentación:** un tabulador sobrante en `_on_vm_changed` dio un parse error lejos de la edición (S26c).

- **Una prueba de integridad separa lo que falla por el cambio de lo heredado:** los datos antiguos sin uso (`wolf_test.tres`, `skill.any`) salen como informativos con la marca `[heredado]` y el resto sigue siendo un fallo; así la prueba queda en verde sin ocultar nada (S27b).
- **Un cambio de datos sin Godot en la entrega se valida con volcados antes y después:** una herramienta vuelca valores e instancias de las entidades a `user://dumps/` en tres situaciones (personaje nuevo, partida antigua cargada, partida guardada tras el cambio) y compara que todo lo anterior sigue idéntico y solo hay añadidos. Dos volcados con la misma etiqueta y modo se pisan (S27b).
- **El ejecutor del banco silencia el Output (`Engine.print_to_stdout = false`) hasta acabar toda la serie:** lanzado desde el editor sin argumentos parece colgado; se lanza por consola con `--label`, `--n` y `--seed-base`, y se compara `runs.jsonl` combate a combate (S27b).
- **La serie «antes» de un cambio ya hecho se obtiene con `git stash -u` y `git stash pop`:** el stash también devuelve los ficheros borrados y retira los nuevos; se cierra el editor antes, y si falla una `class_name`, `--import` regenera la caché (S27b).
- **Una acción de pantalla debe actuar sobre lo que se ve:** si el foco del teclado y la selección son estados distintos, «Entrenar» puede actuar sobre otra habilidad que la mostrada; la selección sigue al foco y la View no guarda un segundo estado (S27d).
- **Un destello se calcula donde están los datos, no donde se pinta:** el ViewModel compara el valor anterior y el nuevo **de la misma entidad** y entrega los ids; no se destella al abrir, cambiar de entidad ni al retraducir, y el tween se cancela en `_exit_tree()` (S27d).
- **Una prueba en vivo que modifica el repo lo restaura por copia byte a byte (en `finally`) y no con `git checkout`**, que descartaría cambios sin confirmar del usuario; imprime `git status --porcelain` antes y después y no se combina con la prueba de integridad si crea datos que la incumplen (una general al 0 %) (S27d). una función añadida a `_create_player_entity` del ViewModel no está en `_create_player()` del runner; se anota qué cubre el banco y qué no (S27b).

- **Meter una habilidad en un área materializada cambia reglas, no solo la ventana:** todos los aliados pasan a tenerla, así que un libro que la enseñaba pasa a mejorarla y los `required_skill` se cumplen solos. Buscar el id en ítems, escenas y objetos de mundo antes de moverla (S28).
- **La Salida del editor trunca con «output overflow»** si una prueba imprime mucho de golpe: esperar un momento antes del resumen y repetir ahí los fallos (S28).
- **Una reproducción separa las comprobaciones de validez de las de observación:** sin demostrar que el orden exigido ocurrió, un resultado no prueba nada (I-3).
- **Un resumen de prueba con texto fijo puede decir «validado» con un test en rojo:** mirar las líneas `PASS/FAIL`, no el banner (`test_item_integration`).

---

- **Una prueba con combate real puede mejorar habilidades:** el valor esperado se lee antes del combate o se compara con el actual, no con una cifra fija (S29).
- **`GameLoop` ignora `combat_action_requested` fuera de combate:** una prueba sin combate llama a `Combat` directamente (S29).
- **Cuando cambian a la vez el código y la política del jugador automático, se miden por separado:** primero el código con la política anterior (debe dar la línea base) y después la nueva; cada técnica aislada señala cuál mueve la cifra (S29).
- **`duplicate_definition()` de `SkillDefinition` había perdido `weapon_skill_id` y `requires_weapon`:** al añadir un campo, repasar también los anteriores (S29).

- **El depurador del editor corta con «output overflow» si recibe más de ~32 KB por segundo:** una prueba que da de alta muchos personajes (cada alta imprime ~100 líneas) espacia las altas con `await get_tree().create_timer(0.4).timeout` (S30b).
- **Un dato de prueba no vive en `data/` del juego:** la selección provisional que usaba la pantalla se retiró de `data/` y pasó a `test/tools/data/`, con un ayudante (`CreationDriver`) que completa las elecciones por las intenciones públicas del ViewModel (S30c).
- **Una lista que se rehace al elegir pierde el scroll y el foco:** se guardan y se restauran dos fotogramas después, y la vista previa (foco u hover) repinta solo la hoja de habilidades, no las tarjetas (S30c).
- **Un elemento condicional se pinta solo en su paso:** el bloque de armas colgaba de «opción elegida» en todos los pasos y aparecía bajo el origen; se condiciona al paso (S30c).
- **Volver atrás conserva lo válido, y lo conservado hay que decirlo:** sin un aviso («esto lo elegiste antes») un paso con una opción ya marcada parece un fallo; el ViewModel marca `revisiting` y lo apaga al cambiar algo (S30c).
- **El banco de equilibrio por profesión parte de personajes creados con `CharacterBuilder`, con atributos medios y elecciones fijas anotadas,** y solo vale con la misma semilla por celda; una serie A (solo técnicas antiguas) y una B (todas) separan lo que mueve el código de lo que mueve la política (S30d). Un banco de 20 series de 300 cadenas tarda ~2,5 h con dos núcleos: se lanza en segundo plano y se leen `runs.jsonl` (los pasos de la cadena dan emboscada y guarida por separado).

- **Un estado que debe estar listo antes de que lo lea otro nodo se inicializa con una señal propia previa, no con el orden de conexión:** `combat_preparing` se emite justo antes de `combat_started` (emisión síncrona), así que cuando corre cualquier oyente de `combat_started` las casillas ya están. Un getter no coloca «a demanda»: no tiene efectos laterales (M-1A).
- **Lo que no cabe se queda pendiente de forma explícita, nunca con un valor centinela dado por bueno:** una entidad sin casilla queda en `pending`, da un `push_error` una vez y se reintenta en cada `round_started`; la ficha con `INVALID_CELL` no se dibuja. Un `INVALID_CELL` en una entidad que no está pendiente es un error de programación (M-1A).
- **Un dato que la View necesita y no puede pedir al core llega por el ViewModel:** `ia4b_test` escanea el panel y prohíbe `Combat.`/`EventBus.`, así que el tamaño del tablero pasa de `Combat` al ViewModel y de ahí a `configure()` (M-1A).
- **Un atajo de depuración para un camino que el juego aún no produce destapa fallos anteriores:** F3 (unir a Piku en combate) mostró que un companion que llega a mitad de combate se cuelga en su turno porque no tiene IA; era anterior a M-1A y la prueba con señales emitidas a mano no lo veía. Un camino «probado» solo por señal directa no está validado en partida (M-1A).
- **Un error de parseo que no se ve en el editor sale al importar en headless:** `ui_button.gd` tenía un `var pad_h := …` con ternario sin tipo que solo falló en `--import`. Antes de dar por sana una base, `--headless --import` y buscar `SCRIPT ERROR` y `Parse Error` (M-1A).
- **Para comparar antes y después de un cambio de código se copia el estado limpio de git a otra carpeta y se lanza el mismo banco con la misma semilla en ambas:** `runs.jsonl` idéntico combate a combate prueba que no cambian reglas. Hay que esperar a que la serie termine antes de comparar (con 57 de 60 filas parecía distinta) (M-1A).
- **El bloqueo de entrada por una animación lo lleva quien recibe la entrada, con su propio temporizador y no con un aviso de la vista:** el controlador sabe cuánto dura (misma función que la vista, `CombatMovementTiming`), así que se libera aunque la vista no exista o se interrumpa. Cada bloqueo lleva un número de serie para que un temporizador viejo no libere uno nuevo, y cambiar de fase lo libera (M-1B).
- **Una animación interrumpida deja el objeto en su estado final, nunca a medias:** un cambio de tamaño o `clear()` mata el Tween y coloca la ficha en la casilla del core; mientras anima, el ancla de efectos sale de la casilla destino (M-1B).
- **Una razón nueva de `changed` se trata en el `match` del panel en el mismo parche,** o sale «Razón desconocida»; y si la vista debe animar antes de repintar, esa razón se emite antes de `"tokens"` (M-1B).
- **Una aserción de «no existe X» sobre código puede chocar con un nombre nuevo legítimo:** `iam1a_combat_test` prohibía `_cell_at(` en la vista y mi función de ratón se llamaba así; se renombró en vez de relajar la prueba. Los ajustes de una prueba antigua se anotan en el informe (M-1B).
- **En el entorno de pruebas headless, tras un ataque del jugador el combate se queda en el turno enemigo** (también en el commit anterior, con o sin arena), así que una prueba no puede esperar «el siguiente turno» de una partida real: se emite `player_turn_started` o se arranca un combate nuevo (M-1B).
- **Dos botones o un fotograma más ancho se pagan en la resolución pequeña:** una fila nueva en la barra de acciones solapó la ficha del personaje en 1152×648; se retiró el botón y se dejó la tecla (M-1B).
- **Una regla que aún no se puede exigir se entrega completa y apagada por datos:** la condición del interruptor va primero (`is_range_enforced` antes de mirar tablero o habilidad), las consultas para la UI no dependen de él y las pruebas lo encienden por rol para cubrir el camino que producción no usa (M-1C).
- **Renombrar un campo que entra en el volcado de configuración cambia `config_hash` sin cambiar ninguna regla:** al comparar el banco se separa la cabecera de los eventos; si solo difiere la cabecera y se sabe por qué campo, los combates son los mismos (M-1C).

- **Si el emisor debe esperar a la vista, la retención se toma dentro de la emisión síncrona, antes de que el emisor recupere el control:** el ViewModel la toma antes de `changed.emit`, la vista avisa en todos los finales (también sin animar y cancelada; no al sustituir la animación de la misma ficha) y quien espera tiene un tope. Pasar esa conexión a diferida rompe la espera sin ningún error (M-2A).
- **Una prueba headless que necesita el turno de un enemigo o de un compañero crea su nodo de IA:** sin `EnemyAI`/`CompanionAI` en el árbol nadie cierra ese turno y el combate se queda parado (M-2A).

- **Un estado que «se gasta al intentar actuar» no se gasta en un turno saltado:** `staggered` con la reserva en recarga dejaba al actor quieto indefinidamente. Al añadir una condición que impide hacer algo, seguir todos los finales del turno (actuar, cancelar, saltar) y comprobar cuál la limpia (M-2B).
- **Una regla apagada puede pasar todas sus pruebas y bloquear la partida al encenderla:** los caídos que ocupan casilla más un planificador que no rodea dejaban combates enteros sin ataques. Antes de dar por lista la activación se juegan series completas con los interruptores encendidos, también en los escenarios grandes (M-2B).
- **Un recurso que sube desde 0 necesita un veto en quien lo guarda, no solo en quien lo pide:** los caídos se levantan por una sola puerta (`request_stand_up`); un `restore_resource` perdido los resucitaba sin pasar por ella. `ResourceSystem.raise_guard` lo cierra para todas las rutas (M-2R).
- **Reservar antes de pagar:** si el coste de una acción compuesta emite señales (retirar un objeto), un oyente puede ocupar el recurso que la acción iba a usar. Reservar la casilla antes del coste y revertir si falla (M-2R).
- **Un estado único con un solo punto de decisión:** `_check_stagger()` sustituyó a tres ramas que gastaban el aturdimiento cada una a su manera. Con el marcador de «ya gastado» y su limpieza al empezar el turno, atacar, Defender, Huir y saltar quedan iguales (M-2R).
- **Una prueba que llama al ViewModel no prueba el ratón:** el clic sobre un caído lo capturaba su ficha y el movimiento no podía acabar encima; las pruebas pasaban porque llamaban a `request_move_to` directamente. Al cambiar quién dibuja o tapa una casilla, comprobar también qué nodo recibe el clic (M-2R).
- **Un fallo que se repite igual en la base no es del cambio, pero tampoco tiene por qué ser del test:** `iam2a_arena` fallaba 6 de cada 12 veces también en la base y se anotó como deuda del test; era un defecto del producto (una espera de turno de un combate anterior actuaba sobre el siguiente). Ejecutar el mismo test sobre la base descarta el cambio nuevo, no la causa. Para encontrarla, perturbar el tiempo (`--fixed-fps 500`, retardos aleatorios), aislar secciones del test y trazar quién crea y quién despierta cada espera (M-2R).
- **Un `await create_timer` en un autoload sobrevive a lo que lo creó:** el temporizador de `GameLoop` seguía vivo tras `end_combat` y actuaba sobre el combate siguiente. Toda espera que avanza el flujo captura un identificador del paso y lo comprueba al despertar (`_turn_step_id`). Una espera obsoleta que cae en un estado sin combate es inofensiva, y por eso el fallo parecía aleatorio: depende de dónde aterrice (M-2R).
- **La identidad de una continuación no puede ser un índice:** la huida, la caída y el levantamiento ajustan `current_turn_index` y `_companion_turn_index` mientras la espera pende, y `round_number` vuelve a 1 en un combate nuevo. Un contador de paso que solo sube al empezar un paso nuevo sobrevive a esos ajustes (M-2R).
- **Una guarda se prueba con una regresión que falle sin ella y que compruebe su propia validez:** `iam2r_continuations` deja una espera pendiente, termina el combate, empieza otro y comprueba que este llegó a su turno antes de que venciera la espera; sin esa comprobación la prueba podría pasar sin ejercitar nada. Además se verificó que 10 comprobaciones fallan al quitar el parche (M-2R).

- **Una función de GDScript que recibe `null` donde espera texto aborta con un error de script, no el programa:** `String(null)` en `CombatReport._read_action` rompió solo la generación de `report.md/json` de las series con la emboscada (un `action_result` con `action_id: null` por el aturdimiento); `summary.json`, `runs.jsonl` y los logs quedaron íntegros. El informe ignora ese evento y una prueba de regresión lo cubre (M-2C.1b).
- **Un fallo determinista no se reintenta:** repetir cuatro veces una serie de ~25 minutos que fallaba siempre costó ≈1,7 h. El script reintenta solo con código de salida distinto de 0 o resumen incompleto, y el motivo del bloqueante incluye la causa (M-2C.1b).
- **En una cadena, `runs.jsonl` guarda la semilla del último paso jugado (`run_seed + k*100000`):** emparejar por ella dejó entre 91 y 288 de 300 cadenas emparejadas. La herramienta deshace el desplazamiento para volver a la semilla base. Una prueba con semillas sintéticas simples no lo detectaba; las pruebas de una herramienta de análisis usan los datos que de verdad produce el simulador (M-2C.1b).
- **Una etiqueta de serie repetida sobrescribe la anterior:** `m2c1b_samp_on` se lanzó dos veces y la comparación de reproducibilidad quedó sin serie B. Cada serie de comprobación lleva una etiqueta propia (M-2C.1b).
- **Una cifra de «victorias» se divide por el total real de lo contado:** `1437/300` dividía por N por escenario en vez de por 1500 combates; los conteos dicen siempre si son cadenas, combates o eventos (M-2C.1b).
- **Las pruebas fijan su propio estado de los interruptores:** tres daban por hecho que el movimiento de IA estaba apagado y fallaron al encenderlo en datos. Solo una comprobación de «producción» debe mirar el fichero (M-2C A1).
- **Antes de citar una cifra de un muestreo, comprobar en qué momento se lee:** las filas de la IA se tomaban con el turno ya cerrado y sus motivos agregados no valían (M-2C.2a).
- **Una prueba headless con el panel de la arena instanciado retiene la presentación y retrasa los turnos de la IA:** si la prueba juega turnos de enemigos o compañeros, hay que contar con esa retención además de crear sus nodos de IA (M-2C A2).
- **Una caché `.godot` obsoleta es un problema del entorno de importación, no del juego:** una carpeta con copias del código dentro del proyecto (`Claude outputs/`) duplicó UID y la clase global `CombatReport`; se resolvió con `.gdignore` y excluyéndola de git. Quedó un aviso de UID desde `.godot/uid_cache.bin`, que se elimina borrando la caché (M-2C.1a).
- **Saber qué no permiten inferir los datos antes de citarlos:** el `defend` del jugador no genera `action_result` (solo el cancelado por aturdimiento), así que contar turnos por eventos deja fuera sus defensas; los turnos de IA `SKIPPED no_candidates` no tienen fila de muestreo y su «reserva por distancia» es una deducción, no una observación; y E0 se ejecuta sin muestreo (M-2C.2a §2.3).
- **Victorias iguales no demuestran identidad:** `combat_compare` empareja desenlaces y no compara daño ni eventos; para detectar una regresión mecánica se comparan los `.jsonl` evento a evento, excluyendo identificadores, tiempos y versión, y se comprueba que la comparación detecta una alteración deliberada. `config_hash` depende de los valores efectivos, no de si vienen de `data/` o de argumentos (M-2C.4).

---

- **Lo que una herramienta de análisis lee de los argumentos de una serie deja de valer cuando el valor pasa a `data/`:** la extracción marcaba `sin_exigencia` a los enemigos al exigirles alcance por datos. La configuración efectiva se lee de la cabecera `combat_start` del log (M-2D.3).
- **Una regla puede quitar un defecto sin recuperar lo que se había perdido:** el desempate eliminó todos los turnos P y los enemigos casi no atacaron más (más turnos pasaron a no tener casilla alcanzable). Se mide el efecto que se buscaba, no solo que el defecto desaparezca (M-2D.2).
- **Que una función acepte un parámetro no prueba que el juego se lo pase:** la spec daba por hecho que las órdenes llegaban al planificador como `target_override`, pero el runner nunca lo pasa. Se sigue la llamada real desde quien la hace (M-2D.2).
- **Una serie de referencia se identifica por su configuración, no por el nombre que le da la spec:** la de E3 estaba en `m2c1b_E3_*` y no en `m2d0_*`. Se comprueba `config_hash` y la cabecera `combat_start` antes de comparar (M-2D.4).
- **Una regla nueva puede dejar una prueba en verde sin probar nada:** `ia0c` medía ataques entre entidades del mismo bando; con la regla de I-1 habría comparado 0 con 0. Se exige que la medida de partida sea mayor que 0 y la prueba reconstruida debe pasar también con el código anterior.
- **Filtrar en el selector de la IA o de la interfaz no sustituye a validar en el núcleo:** las candidatas salían de `_get_opponents()` y la interfaz no dejaba elegir a un aliado, pero una petición directa contra el propio bando no se rechazaba (I-1).
- **Un `.gd.uid` sin comprometer ensucia una copia limpia y el simulador se niega a empezar la serie:** el fichero se compromete junto con su script (I-1).
- **El simulador equipa armas solo al protagonista:** lo que se cambia a mano en la partida (el arco de Mira) no entra en las series (P-1).

## Convenciones de ficheros

- `*_bak.gd`/`*_bak.tscn` son backups; `.gd.uid` es metadato de Godot. `_definition.gd` = Resource estático; `_state.gd` = Resource runtime; `_system.gd` = sistema lógico (autoload o manager). `test/` y `debug/` no se usan en producción.
- Main Scene del proyecto: `res://ui/main_menu/main_menu_screen.tscn`.
- La localización cubre ES y EN: CSV compilados a `.translation`.

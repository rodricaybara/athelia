# Athelia — IA-3c: orden por defecto en Party y migración (especificación)

**Cierre:** implementada y validada el 2026-11-29 (`docs/ia_combate_ia3c_informe.md`). Desviación: el selector mide 210 px de ancho mínimo.

**Fecha:** 2026-11-29 · **Base:** `docs/ia_combate_ia3_spec.md` §5, informes de 3a y 3b, `ia_combate_spec_v1_7_1.md` §4.2 y §8
**Estado:** cerrada. Fase 0 hecha contra el código; **decisiones cerradas por Fernando el 2026-11-29: todas las recomendadas, layout A.**

## 0. Objetivo y alcance

El jugador elige en la pantalla Party la orden por defecto de cada companion; se guarda con la partida; cada combate empieza con ella; las partidas antiguas migran desde la estrategia y `CompanionStrategy` desaparece. Con 3c se cierra IA-3.

**Fuera:** moral y huida (IA-4); magnitudes, pesos y `kill_possible` (IA-5); órdenes para varios companions en el selector de combate; rediseño de la pantalla de combate (Tab, claves sin traducir del registro); deuda de Party ajena al selector.

## 1. Resultado de la Fase 0

**a) Usos de `CompanionStrategy`** (búsqueda en los `.gd`, `.tscn`, `.tres`, `.json` y CSV leídos)

| Fichero | Uso |
|---|---|
| `core/companions/party_manager.gd` | Enum, `_strategies`, alta en `join_party`, borrado en `leave_party` y `die_permanently`, `get_strategy`, `set_strategy`, guardado, carga y `print_party_state` |
| `core/ai/combat_orders.gd` | `from_legacy_strategy()` compara con `Party.CompanionStrategy` |
| `scenes/combat/combat_production_scene.gd` | `_set_initial_order()` llama a `get_strategy` |
| `ui/party/party_viewmodel.gd` | `StrategyOption`, `strategies`, `ColumnData.active_strategy`, `request_set_strategy`, `_rebuild_strategies` |
| `ui/party/party_ui.gd` y `.tscn` | Nodo `%StrategyOption`, estilo, render y handler |
| `localization/party.csv` | 5 claves `PARTY_STRATEGY_*` |
| `test/ia3a_test.gd` | 4 comprobaciones de migración con el enum |

`PartyEventHandler`, los datos de aventura y el resto de pruebas no la usan. En documentación aparece en referencia y estructura.

**b) Guardado.** La estrategia **sí persiste**: `Party.get_save_state()` escribe `strategy` (entero) por miembro; `SaveSystem` lo mete en `player_state.party`; `load_save_state()` lo restaura (si falta, `AGGRESSIVE`). `SAVE_VERSION = 6`. JSON devuelve el número como decimal; hoy se convierte al asignarlo a un `int`. La carga no escribe en disco.

**c) Estrategia inicial de Mira.** Solo código: `join_party()` pone `AGGRESSIVE`. `AdventureStarter` llama a `join_party` con el id de `telmori.json`, sin dato de estrategia. Hoy Mira empieza toda partida nueva en `attack_weakest`.

**d) Pantalla.** `OptionButton` (`%StrategyOption`, ancho mínimo 150) en `CompanionHeader`, entre el nombre y las barras, estilado con tokens en `_style_strategy_option()`. El ViewModel traduce los nombres; no emite `changed` al elegir.

**e) `from_legacy_strategy()`.** Sin el enum **no compila**. Necesita sus propias constantes con los enteros antiguos (0 `AGGRESSIVE`, 1 `DEFENSIVE`).

**f) Skills de un guardado antiguo.** **Sí recibe `skill.attack.heavy`**: `_register_in_systems()` registra el kit actual de la definición y lo desbloquea antes de `Skills.load_save_state()`, que solo toca las skills presentes en el guardado. Su valor (60) sale de la definición. Se cubre con una prueba. Aparte: el guardado no incluye los `skill_values` de los companions (deuda previa, fuera de 3c).

**Documentación.** Las copias del Project de `estado_actual.md`, la spec de IA-3 y la referencia todavía dan 3b por pendiente; las de `docs\` están al día. Al cierre se parte de las de `docs\`.

## 2. Decisiones (cada una con la recomendada)

| # | Cuestión | Recomendación | Alternativa |
|---|---|---|---|
| D1 | Dónde vive el valor inicial | **Datos:** `@export var default_order: StringName` en `CharacterDefinition` (con su línea en `duplicate_definition()`), `attack_weakest` en `companion_mira.tres` y `companion_base.tres`. Vacío = `free` | Constante en `Party`: contradice data-driven |
| D1b | Qué valor | **`attack_weakest`:** el juego se comporta igual que hoy | `free` (cambiaría el comportamiento) |
| D2 | Compartir las claves `COMBAT_ORDER_*` | **`CombatOrders.name_key(id)` y `description_key(id)` estáticas;** `CombatOrderViewModel` delega y Party las usa. Los textos siguen solo en `combat.csv` | Duplicarlas en `party.csv` |
| D3 | `SAVE_VERSION` | **Subir a 7.** `SaveData._migrate_from_version()` cambia `strategy` por `default_order` con `from_legacy_strategy()`. `Party` no conoce el formato antiguo | Mantener 6 y migrar dentro de `Party.load_save_state()` |
| D4 | `AI_VERSION` | **No subir (0.4.0).** No cambian evaluador, pesos, órdenes ni telemetría; solo de dónde sale una elección del jugador, ya registrada en `combat_start.mira_order`. Nota de una línea en `ai_changelog.md` | 0.5.0: separaría logs que son comparables |
| D5 | Migración sin enum | **Constantes `LEGACY_STRATEGY_*` en `CombatOrders`;** sigue siendo la única tabla | — |
| D6 | Valor no válido | `set_default_order()` **rechaza** (devuelve `false`, con aviso). Al cargar, un valor desconocido pasa a `free` con aviso; si falta la clave, el de la definición | Normalizar también en el setter |
| D7 | Texto del selector | **«Orden: X»**, tooltip «Orden al empezar cada combate» y la descripción de cada orden como tooltip de su entrada | Solo el nombre |
| D8 | Disposición | **A** de la maqueta (en la cabecera, sin altura añadida) | B o C |

## 3. Contrato

- **Party:** `get_default_order(id) -> StringName` (`free` si no es miembro) y `set_default_order(id, order_id) -> bool`.
- **Ciclo del campo:** declaración `_default_orders`; alta en `join_party` (de la definición); baja en `leave_party` y `die_permanently` (así lo cubre `SessionReset`); `clear()` y lectura en `load_save_state`; escritura en `get_save_state` (como `String`).
- **Combate:** `_set_initial_order()` lee `Party.get_default_order()`. Cambiar la orden en combate no escribe en `Party`.
- **ViewModel:** `OrderOption {id, name, description}`, `order_options`, `ColumnData.default_order`, `request_set_default_order(id)`. Razón nueva `default_order`, con su caso en la View (repinta solo el selector).
- **CSV:** salen las 5 claves `PARTY_STRATEGY_*`; entran `PARTY_ORDER_TOOLTIP` (ES/EN). El resto reutiliza `COMBAT_ORDER_*`.
- **IA y telemetría:** sin cambios.

## 4. Orden de implementación

1. **Base, sin romper nada:** `combat_orders.gd` (constantes antiguas y claves), `combat_order_viewmodel.gd` (delegar), `character_definition.gd` y los dos `.tres`.
2. **Sustitución, en una sola entrega** (a medias no compila): `party_manager.gd`, `save_data.gd`, `combat_production_scene.gd`, `party_viewmodel.gd`, `party_ui.gd`, `party_ui.tscn`, `party.csv`, `ia3a_test.gd`.
3. **`ia3c_test`** (`.gd` y `.tscn`).
4. Validación y cierre.

## 5. Pruebas

`ia3c_test`, **sin escribir en `user://saves/`**:

- A. Tabla de migración con enteros, decimales de JSON y valores fuera de rango.
- B. `SaveData.from_dict()` de un v6 en memoria: las cuatro estrategias y la ausente; no queda `strategy`; un v7 no se toca.
- C. `Party`: valor inicial, setter, rechazo, baja y realta.
- D. Ida y vuelta `get_save_state`/`load_save_state`; Mira sin `skill.attack.heavy` en los datos la recibe desbloqueada.
- E. El combate empieza con `default_order`; cambiarla en combate no la modifica; el siguiente vuelve a ella.
- F. ViewModel: seis opciones, petición y razón.
- G. Contratos: sin `CompanionStrategy` ni `get_strategy` en el código, CSV correcto, `SAVE_VERSION` 7, `AI_VERSION` 0.4.0.

## 6. Validación en partida

**Antes de tocar nada** (el único slot es `quicksave`):

- Guardar la copia antigua y el `quicksave.save` actual **fuera** de `saves\`.
- Sobrescriben el slot: colocar la copia en `saves\` y la opción del sheriff que guarda (que además pisa `quicksave.backup`). Cargar no escribe.

La partida real disponible es v6 con `strategy` 0, cuya migración coincide con el valor por defecto: para distinguirlas se usa además una copia editada con `strategy` 1 (debe dar «Al más peligroso»).

Pruebas: partida nueva (Mira en «Al más débil»); carga de la antigua (Output con la migración 6 → 7 y orden correcta); cambiar en Party, guardar, cargar y combatir; cambiar en combate y comprobar el siguiente; Party en ES y EN a 1152×648 y 1680×1050; `ia3a_test`, `ia3b_test` y resto de IA en verde; Depurador sin avisos nuevos.

## 7. Cierre

`docs/ia_combate_ia3c_informe.md`, IA-3 cerrada, y actualización de historial, referencia, `ui_architecture`, lecciones, estructura, `estado_actual`, spec de IA-3, spec v1.7.1 (§8 y §15) y `ai_changelog.md`.

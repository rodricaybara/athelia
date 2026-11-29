# Athelia — IA-3c: orden por defecto en Party, guardado y retirada de `CompanionStrategy` (informe de cierre)

**Fecha:** 2026-11-29 · **Spec:** `docs/ia_combate_ia3c_spec.md` · **Base:** `docs/ia_combate_ia3b_informe.md`
**Estado:** cerrada y validada. `AI_VERSION` sigue en 0.4.0 (no cambia lo que decide la IA ni la telemetría). **Con ella se cierra IA-3.**

## Qué se hizo

El jugador elige en Party la orden por defecto de cada companion, se guarda con la partida y cada combate empieza con ella. Las partidas anteriores migran desde la estrategia y `CompanionStrategy` ya no existe.

| Fichero | Cambio |
|---|---|
| `core/characters/character_definition.gd`, `companion_mira.tres`, `companion_base.tres` | `default_order` (`attack_weakest`) |
| `core/ai/combat_orders.gd`, `ui/combat/combat_order_viewmodel.gd` | `name_key()`, `description_key()` y constantes `LEGACY_STRATEGY_*` compartidas |
| `core/companions/party_manager.gd` | `get_default_order()`/`set_default_order()`; el enum y su API desaparecen |
| `core/save/save_data.gd` | `SAVE_VERSION` 7; migración `strategy` → `default_order` |
| `scenes/combat/combat_production_scene.gd` | La orden inicial sale de `Party.get_default_order()` |
| `ui/party/party_viewmodel.gd`, `party_ui.gd`, `party_ui.tscn` | `OrderOption`, razón `default_order`, selector «Orden: X» |
| `localization/party.csv` | Fuera las 5 claves `PARTY_STRATEGY_*`; nueva `PARTY_ORDER_TOOLTIP` |
| `test/ia3c_test.gd` / `.tscn` (nuevo), `test/ia3a_test.gd` | 51 comprobaciones; la tabla de migración se prueba con enteros |

## Fase 0: hallazgos

- La estrategia se guardaba como entero y la inicial salía solo del código (`join_party`: `AGGRESSIVE`).
- `from_legacy_strategy()` dependía del enum que había que retirar: antes se le dieron constantes propias.
- Un guardado anterior a IA-0d recibe `skill.attack.heavy` desbloqueada al cargar (el kit se registra desde la definición y la carga solo pisa lo guardado).

## Contrato

- `Party` es el dueño: `get_default_order(id)` (`free` fuera del grupo), `set_default_order(id, orden) -> bool` (rechaza no miembros y órdenes desconocidas).
- Ciclo del dato: se toma de la definición al unirse, se borra al salir o morir, se guarda como texto en `default_order` y al cargar un valor desconocido es `free` (con aviso) y una clave ausente, la de la definición.
- Cambiar la orden en combate no modifica `Party`.
- La migración vive en `SaveData._migrate_from_version()` y usa solo `CombatOrders.from_legacy_strategy()`; sin estrategia se asume `AGGRESSIVE`. `Party` no conoce el formato antiguo.
- La View solo habla con el ViewModel; las órdenes llegan con nombre y descripción traducidos (claves `COMBAT_ORDER_*` de `combat.csv`).

## Decisiones

Las ocho de la spec (D1–D8) con la opción recomendada y layout A (el selector ocupa el sitio del de estrategia, sin altura nueva). Única desviación: el ancho mínimo es 210 px (la spec decía ≈190) para que el botón no cambie de tamaño con «Orden: Al más peligroso».

## Validación

| Prueba | Resultado |
|---|---|
| `ia3c_test` | 51 OK, 0 fallos; las 4 advertencias provocadas |
| `ia3a_test`, `ia3b_test` | 54 y 54 OK |
| Resto de pruebas de IA (`ia0c` a `ia2b`) | En verde (confirmado por Fernando) |
| Combate real | `IA-3a orden inicial: companion_mira → defensive` tras elegirla en Party |
| Guardar y cargar | Sin errores |

Confirmado por Fernando en partida (sin salida adjunta): migración de la partida v6 original y de una copia editada a estrategia defensiva, orden guardada y aplicada tras cargar, cambio en combate que no afecta al siguiente, Party en ES y EN a 1152×648 y 1680×1050 y Depurador sin avisos nuevos.

La prueba automática no escribe en `user://saves/`.

## Pendientes que deja

- Las mejoras de habilidad de los companions (`skill_values`) no se guardan (anterior a 3c).
- El selector de combate sigue cubriendo un solo companion.
- `kill_possible` con PV reales: corregir antes o durante IA-5, antes de ajustar los pesos.

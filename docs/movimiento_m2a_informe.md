# Athelia — M-2A: informe (núcleo del movimiento de IA, sin activar)

Fecha: 2026-12-17. Base: `f6dfbdb` (M-1C). Spec: `docs/movimiento_m2_spec.md`. **Estado: cerrada; validada en el equipo de Fernando el 2026-12-17.**

## 1. Resultado

Enemigos y compañeros saben acercarse antes de actuar, y la ventana de combate sabe esperar a que la ficha termine de moverse. Está apagado (`ai_movement_for: []`): el juego y el banco se comportan como tras M-1C.

| Pieza | Qué hay |
|---|---|
| Datos | `data/combat/movement_rules.json` y su lector `CombatMovementRules` |
| Planificador | `CombatMovementPlanner` (puro, determinista, sin RNG) |
| `Combat` | `request_move` por actor y turno, presupuesto por actor, `is_ai_movement_enabled`, `is_ai_turn_of`, `get_opponent_ids`, `get_board_snapshot`, `get_offensive_ranges`, `get_unarmed_range` |
| IA | `AIDecisionRunner` con paso de movimiento antes de decidir; `EnemyAI` y `CompanionAI` lo esperan |
| Presentación | Retenciones en `GameLoop`; `move_presented` en `CombatBoardView`; el ViewModel toma y suelta, el panel conecta |
| Telemetría | `SCHEMA_VERSION` 2, `config.rules` y campo `moves` en `action_result` |

No se han tocado `CombatAI`, `CombatSnapshot`, `CombatOrders`, `scenario_hash`, `TargetPicker`, `AIActionRequester`, el controlador del jugador ni `SimPlayer`.

## 2. Verificación

### Probado en la nube (Godot 4.8 stable, headless)

Sobre un clon limpio de `f6dfbdb` con los zips y parches entregados aplicados:

- `test/ia*_test.tscn`: **27 de 27 en verde, 0 errores de script.** Las 24 anteriores conservan sus recuentos. Nuevas: `iam2a_test` 60, `iam2a_combat_test` 107, `iam2a_arena_test` 33.
- `test_range_integrity` 10, `test_skill_catalog_integrity` 22, `test_movement_rules` 5: 0 fallos.
- `get_candidates` antes y después de extraer `_is_usable_now`: salida **byte a byte idéntica** (180 casos, 492 candidatas; seis armas, tres niveles de estamina, con y sin alcance exigido).

Con los interruptores encendidos dentro de las pruebas:

- Un lobo a (puntos + 1) casillas se acerca y ataca en el mismo turno; su decisión es la #0, es decir, moverse no gasta `decision_seq`.
- Si no llega, el turno se cierra igual; un guerrero usa su `defend` de reserva.
- Mira se acerca en su turno.
- Cuatro guerreros contra el protagonista en un rincón: nadie comparte casilla, el combate termina y con la misma semilla se repite evento a evento.
- El ataque se pide después de que acabe la animación; una vista que nunca avisa se resuelve por el tope.
- El mismo combate sin vista y con arena da las mismas casillas, decisiones y peticiones.

### En el equipo de Fernando

- `.\test\run_ia_tests.ps1`: 27/27. `test_movement_rules`: 5/0.
- Combate normal: la primera partida mostró un aviso de `AttributeResolver` al abrir la telemetría (`build_rules()` evaluaba la fórmula sin todos sus atributos). Corregido en `combat_telemetry_header.gd`, con `config.rules` idéntico; la partida siguiente salió sin avisos.
- El aspecto de un enemigo moviéndose no se puede ver en partida todavía (está apagado); en M-2A lo cubre `iam2a_arena_test`.

## 3. Compuerta del banco

Mismos argumentos y semilla (1000) sobre `f6dfbdb` sin tocar y sobre la versión con M-2A. Comparación de todos los `.jsonl`, excluyendo tiempos e id de combate.

| Serie | Combates | Eventos comparados | Combates con algún evento distinto |
|---|---|---|---|
| `--scenario=all --n=50` | 250 | 28.397 | **0** |
| `--scenario=chain_forest_lair --n=60` | 117 | 17.374 | **0** |

Diferencias en `combat_start`, completas, iguales en los 367 combates:

```
combat_start.config.rules          (clave nueva)
combat_start.version.config_hash   (cambia por la clave anterior)
combat_start.version.schema_version (1 → 2)
combat_start.version.git_dirty     (la copia de trabajo tenía cambios sin commitear)
```

`config` no difiere en nada más que `rules`; `scenario_hash` no cambia. `git_dirty` no lo preveía la spec y es propio de haber medido antes del commit.

## 4. Desviaciones y decisiones de implementación

1. **`iam1b_combat_test`: dos aserciones cambian** de `NOT_PLAYER` a `NOT_ENABLED`. Es la consecuencia directa del motivo nuevo.
2. **`Combat.get_board_snapshot()`.** La spec pasa un `CombatBoardState` al planificador, pero `Combat` no expone el suyo (contrato de M-1A). Se entrega una copia.
3. **`rules.weapon_ranges` sí entra.** Comprobado: `scenario_hash` cubre qué objeto lleva cada combatiente (su id), no el `weapon_range` de ese objeto.
4. **`moves` va en el `action_result`.** La telemetría no tiene un evento «turno»; los movimientos se enganchan al primer `action_result` posterior del actor. El movimiento del protagonista no se registra.
5. **Actor desarmado.** La spec dice que sí se mueve (§2) y a la vez que `get_offensive_ranges` excluye lo bloqueado por desarme (§4.2). Manda §4.2: se mueve solo si le queda alguna acción ofensiva utilizable.
6. **Actor que cae o huye durante la animación:** el runner cierra el turno con `skipped` (`actor_out_after_move`). Sin ese cierre, `GameLoop` esperaría para siempre.
7. **`test_movement_rules` es una escena nueva**, en lugar de ampliar `test_range_integrity` (la spec permitía ambas).

## 5. Riesgos abiertos para M-2B y M-2C

- **Moral rota.** La moral se evalúa antes del runner y el movimiento va antes de la decisión: un enemigo `BROKEN` puede acercarse y huir después, en el mismo turno. D11 deja la huida fuera de M-2, pero conviene decidirlo antes de encender `enemy` en M-2C.
- **Actor aturdido (`staggered`).** Por lectura del código, podría moverse y perder después la acción. No tiene prueba propia; decidir si debe moverse.
- **El planificador es voraz.** Mide en línea recta (Chebyshev): detrás de un grupo de fichas puede quedarse en `no_path` aunque exista un rodeo que primero se aleje. Medir «turnos sin alcanzar objetivo» en M-2C.
- **Se para según el mayor alcance.** Con acciones de alcances distintos (lanza 2 y una técnica de 1, o piedra 3) se detiene donde alcanza la más larga, y el evaluador solo verá esa.
- **`OUT_OF_RANGE` sigue fuera de `STALE_REASONS`** (es de M-2B). No encender `enforced_for` para la IA en partida antes.

## 6. Cómo validar

1. Descomprimir `M2A_bloque1_ficheros_nuevos.zip`, aplicar `M2A_bloque1_parches.md`, aplicar `M2A_bloque2_parches.md` y descomprimir `M2A_bloque3_pruebas.zip`.
2. Abrir el editor una vez (hay un `class_name` nuevo).
3. `.\test\run_ia_tests.ps1` → 27 en verde, «errores de script: 0». `iam2a` e `iam2a_arena` provocan a propósito avisos de «retenciones de presentación sin soltar».
4. `test/test_movement_rules.tscn` con F6 → 5 correctas, 0 fallos.
5. Jugar un combate normal. Debe verse igual que antes: los enemigos no se mueven, sin avisos nuevos en Output ni en Depurador → Errores.

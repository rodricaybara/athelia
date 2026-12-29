# I-2, Fase 0 — Informe: integridad del actor

**Fecha:** 2026-12-29
**Spec:** `docs/integridad_i2_spec.md` (versión 2), §3
**Commit auditado:** `ed5c1a9` (`main`, igual que la referencia local `origin/main`)
**Método:** lectura del código, los datos y las pruebas. No se ha ejecutado Godot, ninguna prueba ni serie. No se ha modificado código.

## Conclusión

**(b) Validación incompleta, no vista alcanzable desde el juego ni desde la simulación.**

- Un actor caído o huido por la vía real no puede atacar mientras se exija alcance a su rol: pierde su casilla y la comprobación de alcance lo rechaza.
- Hay huecos en las acciones `SELF`, en Defender y Huir y en la comprobación de turno, solo con peticiones directas.
- **Límite de la conclusión:** no cubre las continuaciones antiguas de la IA (C-04), que quedan fuera de esta fase.

«Leído» es lo comprobado en el código. Lo marcado como **deducido** no se ha observado.

## 1. Commit de partida

`HEAD` → `refs/heads/main` = `ed5c1a9d80dbfee6ea173ab6974946bf0de2ee62` («docs: I-2, spec y prompt»), leído de los ficheros de `.git`.

**Comprobado por Fernando en Windows** (2026-12-29, tras `git fetch`): `main` al día con `origin/main`, último commit `ed5c1a9`, y como único cambio este informe, sin seguimiento.

## 2. Puntos de entrada

| Recorrido | Estado del actor | Pertenencia | Autorización |
|---|---|---|---|
| Acción: `GameLoop._on_combat_action_requested` (l. 877) | Nada | Solo elige rama: jugador, grupo o «enemigo» (cualquier otro id) | Solo fase. No compara con quien tiene el turno |
| Acción: `CombatSystem._on_execute_combat_action` (l. 266), no `SELF` | Indirecto: casilla (`NO_ATTACKER_CELL`) | `_has_side` (I-1): registrado y en `participants` o grupo | Nada |
| Acción `SELF` por petición | Nada | Nada | Nada |
| Defender y Huir (l. 435 y 450) | Nada | Solo `entity_id == "player"` | La fase solo cuenta si está aturdido |
| Movimiento: `request_move` (l. 1507) | Indirecto: casilla (`NO_CELL`) | Rol habilitado y casilla | Turno (no jugador) y fase |
| Objetos: controlador y `ItemCharacterBridge` | Controlador: PV > 0. Puente: registrado y no caído (solo consumibles) | Nada | Controlador: su turno y uno por turno. Puente: nada |

- **Orden en una acción:** aturdimiento, desarme, objetivo presente, objetivo válido, adversario, arma, alcance y `Skills.request_use`. En `SELF` solo actúan aturdimiento, desarme y `request_use`.
- `GameLoop` guarda `request_id` sin comparar el actor. Un actor sin registrar o vacío entra por la rama «enemigo».

## 3. Qué pasa con un actor no apto

Petición directa, sin aturdimiento ni desarme:

| Caso | Ataque (no `SELF`) | `SELF` por petición | Movimiento |
|---|---|---|---|
| Caído por la vía normal | `NO_ATTACKER_CELL`, no cobra | Se ejecuta y cobra | `NO_CELL` (o antes turno o fase) |
| 0 PV puestos a mano, sin caída | Se ejecuta | Se ejecuta | Se mueve |
| Enemigo muerto | `INVALID_TARGET` (fuera de `participants`) | Se ejecuta | Rechazado |
| Enemigo huido | `NO_ATTACKER_CELL`; tras retirarlo, `INVALID_TARGET` | Se ejecuta | Rechazado |
| Registrado, fuera de `participants`, no del grupo | `INVALID_TARGET` | Se ejecuta | Rechazado |
| Del grupo, fuera de `participants`, con casilla | Se ejecuta (legítimo) | Se ejecuta | Según turno |
| Vivo, sin ser su turno | Se ejecuta si la fase coincide, o directo a `CombatSystem` | Se ejecuta | `NOT_YOUR_TURN` o `WRONG_PHASE` |
| Id vacío o sin registrar | `INVALID_TARGET` | `SKILL_NOT_FOUND` | Rechazado |

- **`NO_ATTACKER_CELL` depende del alcance (leído):** solo lo emite `_range_block_reason` (l. 1940), y antes sale sin mirar la casilla si la skill es `SELF` o `_range_applies` es falso (rol exigido en `range_rules.json`, combate activo y tablero con alguien colocado). No hay otra comprobación de casilla en la ruta de la acción.
- **PV negativos:** `ResourceState` recorta a 0 y no se encontró ningún recurso con `allow_negative = true`.
- **Rechazo en `GameLoop` por fase:** solo un aviso. Sin evento, sin gasto de turno ni efectos.
- **Rechazo en `CombatSystem`:** `combat_action_started` y `combat_action_failed`, sin coste ni cooldown. El jugador recupera la selección. En la IA, `NO_ATTACKER_CELL` no es reintentable y pasa a la reserva o a `skipped`.
- **Aturdimiento y desarme actúan antes:** un no apto que los tenga gasta el estado y emite sus eventos.
- **`SELF` de un no apto:** cobra estamina y cooldown, aplica sus efectos y emite `combat_action_completed`. No notifica progresión. **Deducido:** un enemigo muerto podría ejecutar `FLEE`, quedar como huido y emitir `enemy_fled`.
- **Fuera de turno:** `GameLoop` ignora el cierre de un actor de IA ajeno, pero daño y costes ya están aplicados.

### Defender y Huir

El comentario de `_special_action_staggered` (l. 412) dice que fuera de fase la petición se descarta. El código solo la descarta si el actor está aturdido o ya gastó el aturdimiento. Si no, activa la defensa o deja la huida pendiente, aunque `GameLoop` rechace cerrar el turno.

**Ciclo de vida (leído):** `DefenseModule` y `EscapeModule` se limpian al terminar un combate (`_on_combat_ended`), no en `combat_preparing` ni en `combat_started`. La defensa caduca además al empezar el turno del jugador, y la huida pendiente se resuelve o cancela entonces. **Deducido:** una huida pedida fuera de combate quedaría pendiente y se resolvería en el primer turno del jugador del combate siguiente. El único emisor encontrado es `PlayerCombatController`, filtrado por entrada activa y fase.

### Objetos

A un caído no se le gasta la poción. No se miran turno, huida ni `participants`, y el equipamiento no se bloquea. **Deducido:** con 0 PV puestos a mano, la poción se consumiría sin curar.

## 4. Vías reales

| Vía | Filtro antes del núcleo |
|---|---|
| Teclas y botones | Entrada activa y fase `PLAYER_ACTION_SELECT`. **Deducido:** allí el protagonista está vivo |
| IA | `get_candidates` devuelve vacío para caídos y huidos, también en reintentos y reserva |
| Compañero muerto por sangrado al empezar | `CompanionAI` lo ve incapacitado y pasa turno |
| Enemigo muerto por sangrado al empezar | Sin candidatas, cierra con `skipped`. Antes emite `ai_decision_made` (ruido) |
| Simulador | Usa el controlador |
| Órdenes | Solo puntúan candidatas |
| `combat_hud.gd` | Sin uso: su escena no tiene script |
| Inventario y grupo | Cerrados en combate por `SceneOrchestrator` |

No se encontró daño reflejado ni respuestas. La huida de un enemigo es su propia acción; la del protagonista termina el combate.

## 5. Reparto entre capas

`GameLoop` comprueba la fase. `CombatSystem` comprueba bando y casilla. **Ninguna comprueba el turno de una acción ni la vida del actor.** La única comprobación síncrona de turno está en `request_move`.

## 6. Excepciones legítimas

- No se encontró ninguna acción que un caído o un huido deba ejecutar.
- La recuperación (M-2R) va por `request_stand_up` y `commit_stand_up`, sin llamadas desde el juego. No es una acción del caído.
- **Caído:** 0 PV, en `_fallen` y sin casilla; en compañeros, además, `Party._incapacitated`.
- **Huido:** en `_fled`; al enemigo se le retira después de `participants`.
- Al objetivo se le miran vida, huida y pertenencia (`_is_valid_target`); al actor, no.

## 7. Cobertura de pruebas

- **Cubierto:** rechazos de movimiento (`iam1b`, `iam2a`), `NO_ATTACKER_CELL` con protagonista vivo sin casilla (`iam1c`), poción sobre un caído (`iam2r_fall`) y bando del actor (`ia_i1`).
- **No encontrado:** ataque de un caído o huido, `SELF` de un no apto ni acción fuera de turno.
- **Riesgo al corregir:** `ia_i1` ejecuta acciones de compañera y enemigos directamente en `CombatSystem` sin ser su turno. `ia0c`, `ia0d` e `ia4b` también ejecutan directamente.

## 8. Plan de reproducción (diseñado, no escrito)

En todos: objetivo adversario adyacente, arma correcta, estamina suficiente, sin aturdimiento ni desarme.

| Caso | Esperado hoy |
|---|---|
| Actor vivo y en turno | Se ejecuta |
| Caído por `character_died`, ataca | `NO_ATTACKER_CELL` |
| 0 PV puestos a mano, ataca | Se ejecuta |
| Enemigo huido ataca, antes y después de retirarlo | `NO_ATTACKER_CELL` / `INVALID_TARGET` |
| Enemigo sin el turno, por `GameLoop` | Se ejecuta |
| `SELF` de caído, huido, ajeno y fuera de turno | Se ejecuta |
| Grupo y no grupo fuera de `participants` | Se ejecuta / `INVALID_TARGET` |
| Defender y Huir en turno enemigo y fuera de combate | Cambian estado |
| Mover: caído y huido / 0 PV a mano | `NO_CELL` / se mueve |
| Poción: caído / 0 PV a mano | No se gasta / se gasta sin curar |

## 9. Corrección mínima propuesta (no implementada)

Toca `core/`: requiere otra fase con su spec. Prioridad baja.

1. **`combat_system.gd`:** en combate, rechazar al actor sin PV, caído o huido antes de cobrar, también en `SELF`. Por decidir: si va antes del aturdimiento (recomendado) y el código de motivo.
2. **`combat_system.gd`:** descartar Defender y Huir fuera de fase o de combate, esté o no aturdido.
3. **`game_loop_system.gd`:** exigir que el actor de IA sea `_current_acting_entity`. En esta capa, `ia_i1` no se ve afectada.

La corrección 1 no debe depender del alcance: la protección actual de caídos y huidos al atacar desaparece si un rol sale de `range_rules.json` o si el fichero no se puede leer (ver D-03 abajo).

## Contraste con la auditoría de Codex

Codex examinó `bcf77e9`, anterior a I-1. Solo se contrasta lo que toca a I-2.

| Punto | Contraste |
|---|---|
| **B-01**, bando del objetivo | Superado: las acciones no `SELF` pasan por `_is_adversary`, que rechaza al propio actor y a su bando |
| **C-04**, esperas de IA sin identidad | Descripción del código confirmada. El fallo temporal sigue siendo hipótesis |
| **D-03**, reglas de alcance ilegibles | Confirmado por lectura: `load_file` devuelve `enforced_for` vacío y `_ready` avisa de que no se exige a nadie |
| **H.2**, comprobar actor y turno | Coincide con las correcciones 1 y 3 |

**C-04 en detalle (leído):**
- `EnemyAI` y `CompanionAI`, tras su temporizador, solo comprueban que siguen en el árbol y que hay combate.
- `AIDecisionRunner._movement_step()` devuelve `true` si no es el turno del actor, y entonces decide y pide la acción. Sin movimiento activado ni siquiera se consulta.
- La corrección 3 pararía la petición de otro actor, pero no la de una IA antigua cuyo id coincida con el del turno en un combate nuevo. Eso exige identificar combate o turno.

C-01, C-02, C-03, C-05, D-01 y D-02 quedan fuera de esta fase y no se han revisado.

## Diferencias con los documentos

- **Spec I-2 §1 y §2:** dicen que no se mira el actor. I-1 comprueba su pertenencia en las no `SELF`, y el alcance cubre de forma indirecta caída y huida.
- **Informe I-1 §5:** es literalmente cierto, pero no menciona esa cobertura indirecta.
- **Fase 0 de I-1:** dice que los consumibles van siempre sobre el jugador. Es así desde el controlador; el puente acepta cualquier entidad.

## Pendiente

- Ejecutar los casos del §8 y la batería tras cualquier corrección.
- Decidir si se abre una fase de corrección y si C-04 entra en ella.

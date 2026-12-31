# I-3 — Spec: continuaciones de turno de la IA y comprobación de turno (Fase 0)

**Versión:** 2 (revisada por ChatGPT: aprobable con seis precisiones, ya incorporadas; pendiente de aprobación final)
**Fecha:** 2026-12-30
**Base:** auditoría de Codex (C-04 y C-05), `docs/integridad_i2_fase0_informe.md` §9 y «Contraste», `docs/movimiento_m2r_continuaciones_informe.md` §5, `athelia_referencia_sistemas.md` («Continuaciones de turno (M-2R)») y `estado_actual.md` («Motor»)
**Autorización:** solo lectura y diseño. Ninguna modificación de código ni de datos, ninguna ejecución de Godot, ninguna serie. La fase termina con un informe y una parada.

## 1. Objetivo

Saber, con el código delante, si una espera o continuación asíncrona de la IA (o un cierre de turno duplicado) puede hoy **actuar sobre un turno, un actor o un combate que ya no es el suyo**, y por qué vía real.

La protección de M-2R cubre las esperas de `GameLoop` con el contador `_turn_step_id`. Las esperas de `EnemyAI` y `CompanionAI` quedaron fuera («solo comprueban `is_in_combat()`»), y `AIDecisionRunner._movement_step()` devuelve `true` si no es el turno del actor. Eso es una descripción del código, no un fallo comprobado.

**No se decide aquí** qué corrección aplicar. Eso va en una fase posterior con su spec.

## 2. Tres tiempos

| Fase | Contenido | Estado |
|---|---|---|
| **0 (esta)** | Lectura, inventario de esperas, diseño de reproducciones (sin escribirlas ni ejecutarlas) | por autorizar |
| 1 | Pruebas nuevas, solo en `test/`, que reproducen cada hipótesis sin cambiar el juego; ejecución en Linux y Windows | futura, con su propia autorización |
| 2 | Corrección, si procede, con su spec | futura, depende de la 1 |

## 3. Qué se sabe y qué no

| Origen | Afirmación | Estado |
|---|---|---|
| Referencia, M-2R | `GameLoop` captura `_turn_step_id` en sus cuatro esperas y en el `process_frame` del turno del jugador, y descarta las obsoletas | **Documentado**; prueba `iam2r_continuations` (32) |
| Referencia, M-2R | Fuera del contador: las esperas de `EnemyAI` y `CompanionAI` solo comprueban `is_in_combat()` | **Documentado**; leído en I-2 Fase 0 («descripción confirmada») |
| I-2 Fase 0 | `AIDecisionRunner._movement_step()` devuelve `true` si no es el turno del actor y entonces decide y pide la acción | **Leído** (sin líneas citadas en esta spec) |
| `estado_actual.md`, «Motor» | (1) un cierre de turno duplicado sube un índice dos veces; (2) una muerte durante la espera retrocede el índice de más; (3) las esperas de `decision_delay` no tienen identidad de combate | **Documentado como riesgo, no reproducido**; ninguno con vía de producción comprobada |
| I-2 Fase 0 | La única comprobación síncrona de turno está en `request_move`; ni `GameLoop` ni `CombatSystem` comparan el actor de una acción con quien tiene el turno | **Leído** |

Hipótesis a comprobar (ninguna está confirmada):

- **H1.** Una espera de `EnemyAI` o `CompanionAI` de un combate anterior puede pedir una acción **y que se ejecute** en el combate siguiente. Que el id del actor coincida es condición necesaria, no suficiente (ver bloque B).
- **H2.** Una espera de la IA que despierta tras cambiar el turno (no el combate) puede pedir una acción fuera de su turno.
- **H3.** Un cierre de turno duplicado salta o repite a un actor.
- **H4.** La muerte de un actor durante una espera deja un índice mal ajustado.
- **H5.** Exigir en `GameLoop` que el actor de una acción de IA sea `_current_acting_entity` basta para H2, pero no para H1.

## 4. Fase 0 — qué hay que averiguar

Solo lectura del código, los datos y las pruebas. «Leído» es lo comprobado en el código; lo que se deduzca se marca como **deducido**. Citar fichero y línea en cada punto.

### A. Inventario de esperas y continuaciones

Una tabla con **todas** las esperas asíncronas del flujo de combate, no solo las de `GameLoop`: `await`, `create_timer`, `call_deferred`, `process_frame`, señales a las que se espera y reintentos. Mirar al menos `GameLoopSystem`, `EnemyAI`, `CompanionAI`, `AIDecisionRunner`, `AIActionRequester`, `PlayerCombatController`, `CombatSystem`, `combat_production_scene.gd` y la presentación de la arena (`wait_presentation`).

Para cada una: qué espera, qué captura al empezar (combate, paso, actor, nada), qué comprueba al despertar y qué hace si el contexto cambió. Marcar las que ya cubre `_turn_step_id`.

### B. Qué identidad existe

- Qué cambia entre un combate y el siguiente: `_turn_step_id`, `round_number`, ids de enemigos. Qué lo expone (`get_turn_step_id()`) y quién lo puede leer sin romper la regla de no acoplar.
- **Ids de actor repetidos:** ¿los enemigos de dos combates distintos pueden tener el mismo id (por ejemplo `telmori_warrior_1`)? ¿Y la compañera? Esto decide si H1 es posible.
- **Tres identidades distintas, que no se dan por equivalentes:**

  | Identidad | Qué permite detectar |
  |---|---|
  | Actor | Quién intenta actuar |
  | Paso de turno | Si sigue vigente el mismo turno o fase |
  | Combate | Si la continuación pertenece a la misma instancia de combate |

- **¿`_turn_step_id` es monotónico entre combates o se reinicia?** No basta con que suba durante un combate: hay que leer dónde se inicializa, si `start_combat` o `end_combat` lo reinician o solo lo suben, y si una instancia nueva de `GameLoopSystem` o de la escena de producción podría reutilizar valores. Decir qué detecta hoy (cambio de turno, cambio de combate o ambos).
- **Condiciones de H1 además del id:** ¿la instancia antigua de `EnemyAI`/`CompanionAI` sigue viva y conectada a señales tras acabar el combate (la escena de producción se libera sola en `combat_ended`: ¿se liberan también sus IA y sus temporizadores)? ¿Conserva una referencia válida al sistema de combate? ¿El combate nuevo admite su petición? ¿Se valida contra el actor registrado ahora, o contra el del combate anterior?
- Qué identidad mínima haría falta (combate, paso o actor) y dónde viviría.

### C. C-04, camino por camino

- Línea temporal de `EnemyAI` y `CompanionAI`: desde `enemy_turn_started` hasta la petición de acción, con cada espera intermedia.
- `AIDecisionRunner._movement_step()`: cuándo devuelve `true` por «no es mi turno». Separar los casos **legítimos** (movimiento desactivado, entrada correcta) de los que serían una continuación obsoleta.
- `AIActionRequester`: reintentos y reserva; qué ocurre si el motivo del fallo es `ACTOR_CANNOT_ACT` (I-2) o `INVALID_TARGET` (I-1) cuando la petición es obsoleta.
- **Seguir cada posible continuación obsoleta hasta el final**, sin dar por ejecutada una acción por haber visto una señal o una petición. Para cada una, en cuál de estos pasos se detiene y qué consecuencias tuvo hasta ahí: (1) despierta la continuación; (2) la IA decide qué pedir; (3) `AIActionRequester` construye y envía la petición; (4) `GameLoop` la recibe; (5) `CombatSystem` la valida; (6) la acción se ejecuta y aplica efectos; (7) se cierra el turno. Indicar si llega a producir **costes, efectos o cambios de índice**.
- Qué ocurre hoy si una continuación obsoleta llega a `execute_combat_action`: qué comprobaciones de `GameLoop` y `CombatSystem` la paran y cuáles no (turno no se compara; fase sí; actor no apto sí desde I-2).

### D. C-05: las tres afirmaciones de «Motor»

Para cada una, verificar en el código si la descripción es cierta y si hay una **vía de producción**:

1. Un cierre de turno duplicado sube `current_turn_index` o `_companion_turn_index` dos veces. **Distinguir tres formas de «duplicado»**, con consecuencias distintas: (a) dos llamadas al método de cierre para el mismo actor y paso; (b) dos señales de cierre emitidas por rutas diferentes; (c) una señal antigua que llega cuando ya ha empezado otro turno. Rastrear quién puede invocar el cierre, qué comprueba cada ruta y si algo impide procesar dos veces el mismo paso.
2. Si muere durante la espera el enemigo que actúa a continuación, `_on_character_died` retrocede el índice de más.
3. Las esperas de `decision_delay` de `EnemyAI` y `CompanionAI` comprueban `is_in_combat()` pero no la identidad del combate.

Distinguir entre «el código lo permite» y «una partida real o el simulador lo produce».

### E. Interacción con I-1 e I-2

- Qué pasa ahora si una continuación obsoleta pide una acción con un actor caído, huido o ajeno: ya hay rechazo (`ACTOR_CANNOT_ACT`, `INVALID_TARGET`). ¿Qué queda sin cubrir (un actor vivo y apto pero fuera de turno)?
- **La corrección 3 de la Fase 0 de I-2** (`GameLoop` exige que el actor de IA sea `_current_acting_entity`): qué pruebas existentes pedirían una acción fuera de turno y se romperían. Citarlas (la Fase 0 de I-2 ya dijo que `ia_i1` no se ve afectada en esa capa; comprobar `ia0c`, `ia0d`, `ia4b` y las `iam*`) y **clasificarlas**, para no tomar una prueba de integración artificial por prueba de que el juego necesita permitir acciones fuera de turno:
  1. simulan deliberadamente una IA fuera de turno;
  2. crean actores sin pasar por el ciclo normal de turnos;
  3. llaman directamente a `CombatSystem`, sin `GameLoop`;
  4. usan una señal o callback que no representa una continuación real.

### F. Plan de reproducción (diseñado, no escrito)

Una tabla de casos con: hipótesis, disparador determinista, resultado esperado hoy y resultado que descartaría la hipótesis. Aprovechar lo que ya existe en `iam2r_continuations` (retención y liberación de esperas, `--fixed-fps`, retardos aleatorios) y decir qué habría que añadir. Cada caso debe poder reproducirse **sin tocar `core/`**, solo con pruebas.

- **Caso obligatorio (el más representativo de H1):** una continuación obsoleta que despierta **después de que el combate haya terminado y haya empezado otro con los mismos ids de actor**.
- **Qué registra cada reproducción, como mínimo:** id o generación de combate (si existe), id del actor, paso de turno, número de llamadas a `execute_combat_action`, acciones completadas, costes aplicados e índice de turno antes y después. Sin esto, un mensaje raro en Output no distingue entre una petición descartada y una consecuencia real.

### G. Opciones, sin elegir

Una tabla corta, con coste y qué toca (`core/` o `test/`), sin recomendación. Como mínimo:

- identidad de paso capturada por `EnemyAI` y `CompanionAI`, como ya hace `GameLoop`;
- que `GameLoop` compare el actor con `_current_acting_entity` (corrección 3 de I-2);
- que el fin de combate cancele las esperas de la IA;
- solo pruebas de regresión y documentación;
- no hacer nada.

Para cada una: qué cubre de H1–H5 y qué mediría la validación posterior.

## 5. Fuera de alcance

- Cambios de código o datos, y cualquier serie de combates.
- Ejecutar Godot, ni siquiera las pruebas existentes (se leen, no se lanzan).
- Crear o modificar pruebas.
- **D-03** (reglas de alcance ilegibles): es robustez de datos, no temporal, y va en una fase aparte.
- C-01, C-02 y C-03 (planificador y órdenes), D-01 y D-02.
- Defender y Huir fuera de fase, movimiento con 0 PV puestos a mano, y objetos (pendientes de I-2).
- Si se encuentra un defecto evidente, se anota; no se corrige.

## 6. Informe

`docs/integridad_i3_fase0_informe.md`, con:

1. Commit auditado y estado del árbol (`git status`, `HEAD` frente a `origin/main`). Si no hay consola, decirlo y pedir a Fernando que ejecute `git status` y `git log -1`.
2. La tabla del bloque A y las respuestas a B–E, con fichero y línea.
3. **Conclusión** por hipótesis (H1–H5): confirmada por lectura, descartada o sin poder decidir, con la evidencia. Distinguir «el código lo permite» de «hay una vía real».
4. **Conclusión general**, una sola: (a) hueco real con vía de producción; (b) hueco real sin vía conocida; (c) ya cubierto por `_turn_step_id` y los rechazos de I-1 e I-2; (d) otra.
5. Diferencias con los documentos.
6. La tabla de reproducción del bloque F y la de opciones del bloque G.

**Parada.** Al terminar el informe, el agente se detiene. No se abre ninguna fase posterior sin una decisión de Fernando.

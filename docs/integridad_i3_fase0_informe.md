# I-3, Fase 0 — Informe: continuaciones de turno de la IA y comprobación de turno

Solo lectura. No se ha ejecutado Godot ni ninguna prueba, y ninguna hipótesis se da por reproducida. «**Ded.**» marca lo deducido y no comprobado leyendo (casi siempre, comportamiento del motor o tiempos).

> **Estado (2026-12-31):** Fase 0 aceptada y cerrada. Fase 1 pendiente de decisión; ningún cambio de código autorizado. Tras la revisión se corrigieron en §6 F-H1a, F-H1b y la lista de datos a registrar.

## Resumen

**(b) Hueco real sin vía de producción conocida.**

- El código permite que una petición de IA obsoleta, o fuera de turno, se ejecute con coste y daño. `GameLoop` solo comprueba la fase y `CombatSystem` no comprueba el turno.
- No se ha encontrado nada en el juego que provoque las condiciones: ni una IA que sobreviva a su combate, ni un cierre ajeno o doble, ni una muerte entre un cierre y el turno siguiente.
- `_turn_step_id` cubre las esperas de `GameLoop`, no las de la IA.

| | Veredicto | El código lo permite | Vía de producción |
|---|---|---|---|
| H1 | Falta de identidad confirmada; la ejecución exige una IA superviviente | Sí, si el nodo sobrevive | No encontrada |
| H2 | Confirmada por lectura | Sí | No encontrada (nada cierra el turno durante la espera) |
| H3 | Confirmada por lectura | Sí: salta un actor | No encontrada |
| H4 | Confirmada por lectura | Sí: repite un actor | No encontrada |
| H5 | Cierta solo en parte | — | — |

## 1. Commit auditado y estado del árbol

- `HEAD` → `refs/heads/main` = `refs/remotes/origin/main` = `e7b4565cd656c2934a4092bb4292949530c92dc3` («docs: cierre de P-1 y commits de I-2»), leído de `.git` (sin consola durante la auditoría).
- `git status`, ejecutado por Fernando el 2026-12-30 tras la auditoría: rama `main` al día con `origin/main` (referencia local); sin cambios en ficheros seguidos. Solo sin seguimiento: `docs/integridad_i3_fase0_informe.md` (este informe), `docs/integridad_i3_prompt.md` y `docs/integridad_i3_spec.md`.
- Único fichero escrito en el repositorio: este informe.

## 2. Bloques A–E

### A. Inventario de esperas del flujo de combate

«Paso» = `_turn_step_id`.

| Espera (fichero:línea) | Qué espera | Qué captura | Qué comprueba al despertar | Si algo cambió | ¿La cubre el paso? |
|---|---|---|---|---|---|
| `game_loop_system.gd:725` | un frame, inicio del turno del jugador | paso (:723) | paso (:726) | se descarta | **Sí** |
| `:846` | `ROUND_END_PAUSE` | paso (:842) | paso (:847) | se descarta | **Sí** |
| `:963` | `companion_turn_delay` | paso (:962) | paso (:964) | se descarta | **Sí** |
| `:978` | `enemy_turn_delay` | paso (:977) | paso (:979) | se descarta | **Sí** |
| `:995` | `companion_turn_delay`, ruta directa | paso (:994) | paso (:996) | se descarta | **Sí** |
| `:444-446` `wait_presentation` | retenciones o tope | nada | retenciones y `time_left` | `start_combat`/`end_combat` limpian retenciones (:309, :359) | No; no la necesita para sí, la necesita quien la llama |
| `combat/enemy_ai.gd:46` | `decision_delay` 0,5 s | nada | en el árbol y `is_in_combat()` (:48) | otro turno u otro combate: **pasa** | **No** |
| `companions/companion_ai.gd:45` | `decision_delay` 0,6 s | nada | igual (:47) | **pasa** | **No** |
| `ai/ai_decision_runner.gd:116/118` | animación del movimiento | nada | `is_in_combat()` e `is_ai_turn_of` (:120), aptitud (:122) | otro actor: no decide. Mismo id en su turno en otro combate: **pasa** | **No** |
| `ai/ai_decision_runner.gd:53`, `enemy_ai.gd:51`, `companion_ai.gd:49` | las corrutinas anteriores | — | — | — | No |
| Reintentos y reserva (`ai_action_requester.gd:142-193`) | nada: síncronos, anidados en el `emit` | `_pending_id` | id y actor (:143), combate (:145) | — | No hay espera |
| `scenes/combat/combat_production_scene.gd:190` | `call_deferred`: cierre de telemetría | grabadora y datos | no afecta a turnos | — | No aplica |
| `:405` | `call_deferred`: baja de enemigos | id | salta los reutilizados (:403) | — | No aplica |
| `scenes/player/player_combat_controller.gd:333` | bloqueo de movimiento | `_lock_serial` | el serial (:336-343) | se ignora | No; identidad propia |
| `ui/combat/combat_arena_viewmodel.gd:292`, `:311` | un frame (compañero, refuerzo) | id | tokens; no identifica el combate | solo presentación | No |
| `combat_arena_viewmodel.gd:239, 759, 800, 1188` | `call_deferred` | — | guardas locales | solo presentación | No |
| `combat_board_view.gd:187-190` | fin de tween (suelta la retención) | id | — | solo presentación | No |
| `combat_hub_viewmodel.gd:241, 247`; `combat_summary_view.gd:258, 273`; `combat_arena_panel.gd:198`; `damage_number.gd`; `entity_animation_controller.gd` | diferidos y tweens | — | — | solo presentación; no piden acciones | No aplica |
| `core/scene_orchestrator.gd:216` | un frame, reinicio de sesión | nada | estado MENU o creación | fuera de combate | No aplica |
| Escenas de prueba: `combat_test.gd:114`, `combat_arena_test_scene.gd:28` | arranque del combate | nada | — | — | No aplica |

`combat_system.gd` no tiene `await`, temporizadores ni `call_deferred`.

### B. Identidad

**Qué cambia entre combates**

| Dato | Entre combates | Dónde |
|---|---|---|
| `_turn_step_id` | **Solo sube.** Se inicializa una vez y el único escritor es `_begin_turn_step()`; no se reinicia | `game_loop_system.gd:111, 630-632` |
| `round_number`, índices | A 0 | `:323-325, 378-380` |
| `_current_acting_entity` | **No se reinicia**; conserva el último actor | `:126, 800, 823` |
| `request_id` de `Combat` | Solo sube | `combat_system.gd:213, 220-222` |
| Ids de enemigo | **Se repiten**: cadenas fijas en datos (p. ej. `telmori_warrior_1…3` en `data/narrative_scenes/telmori_day2_approach.json:18-21, 43-45`) | — |
| Id de la compañera | **Se repite**: `companion_mira` | `data/characters/companions/companion_mira.tres` |

`get_turn_step_id()` (`:636`) es público. Cualquier nodo puede leerlo por el autoload `GameLoop`, que las IA ya usan, sin acceder a miembros privados.

**Las tres identidades**

| Identidad | Hoy | ¿Sirve el contador de paso? |
|---|---|---|
| Actor | id (cadena) | No |
| Paso de turno | `_turn_step_id` | Sí para «ya se abrió otro paso». **No para «este turno ya está cerrado»**: tras un cierre, el paso no cambia hasta el siguiente `_process_next_*`, y durante la espera sigue siendo el mismo |
| Combate | ninguna explícita | Sí de forma indirecta: es monótono y `start_combat` (:297) y `end_combat` (:358) lo suben, así que un paso capturado nunca coincide con uno de otro combate |

**Condiciones de H1** (hacen falta todas):

1. Id repetido: se da.
2. El nodo de IA antiguo sigue vivo y conectado. En producción no: `combat_production_scene.gd:407` y `scene_orchestrator.gd:647-649` liberan la escena en `combat_ended`, y `_exit_tree` llama a `shutdown()` (`enemy_ai.gd:36-38`, `companion_ai.gd:30-32`). **Ded.:** la corrutina de un nodo liberado no se reanuda.
3. El combate nuevo empieza antes de que venza la espera (≤ 0,6 s). **Ded.:** en producción exige una entrada del jugador (pantalla de resultado o escena narrativa).
4. El combate nuevo está en la fase de ese bando.

La petición **no se valida contra ningún actor** de turno: `_on_combat_action_requested` (`game_loop_system.gd:877-905`) usa `actor` solo para elegir la fase, y `combat_system.gd:266-387` ejecuta el `actor` recibido.

**Identidad mínima necesaria:** el paso capturado al recibir `*_turn_started` (el paso se abre en :782/:811, antes de emitir en :801/:825), guardado en la propia IA. No cubre «turno cerrado y aún sin avanzar».

Notas sobre H1:
- `shutdown()` desconecta las respuestas (`ai_action_requester.gd:57-65`) pero `_send` (:113-126) no mira `_connected`: un solicitante apagado aún podría emitir.
- Escenas de prueba: `combat_arena_test_scene.gd:94-99` no libera sus IA, pero arranca un solo combate. Simulador: libera la escena y espera varios frames (`combat_sim_runner.gd:417-445`).

### C. Cronología de las IA y destino de una continuación obsoleta

**Turno de enemigo, legítimo**

1. `GameLoop` abre paso (:811), fija actor y fase (:823-824) y emite (:825).
2. `Combat` escucha primero (autoload): `_begin_ai_turn` y ticks (`combat_system.gd:475-478`).
3. `EnemyAI` filtra por id (:42), espera (:46), comprueba (:48), moral (:50) y `decide_and_act` (:51).
4. Con movimiento, `_movement_step` (`ai_decision_runner.gd:89-126`); después `_decide` → `begin` o `begin_fallback` (:57-62).
5. `_send` emite `combat_action_requested` → `GameLoop` (:877) → `execute_combat_action` → `Combat` (:266) → `Skills.request_use` (:383) → `combat_action_completed` (:632 o :1382) → `GameLoop` (:948).

La compañera es igual (`companion_ai.gd:35-49`); si está incapacitada pasa turno de forma síncrona (:39-42).

**`_movement_step()`**

| Devuelve | Caso | ¿Legítimo? |
|---|---|---|
| `true` (:90-91) | no apto, o no es su turno: **después decide y pide** | Para no apto en su turno, sí (acaba en `skipped`). «No es mi turno» no es un fallo del movimiento, pero la función no corta la petición |
| `true` (:93-94, :107-108, :111-113) | aturdido, moral rota, sin movimiento o rechazado | Sí |
| `false` (:120-121) | combate acabado o turno de otro tras animar | Corta lo obsoleto |
| `false` (:124-125) | cayó al moverse: `skip` | Sí, cierra el turno |

Con el movimiento desactivado, `decide_and_act` no comprueba el turno en ningún punto (:52).

**Continuación obsoleta, paso a paso** (1 despertar, 2 decidir, 3 enviar, 4 `GameLoop`, 5 validar, 6 ejecutar, 7 cerrar)

| Caso | Dónde se para | Efectos |
|---|---|---|
| Nodo liberado (producción) | en 1 (**Ded.**) | Ninguno |
| Fase de otro bando | en 4, con aviso | Ninguno. El solicitante queda con petición pendiente y sin `skip` |
| Misma fase, **otro** actor de turno | llega a 6; se para en 7 (`:954`, `:969`) | **Coste, cooldown y daño. Sin cambio de índice** |
| Misma fase, **mismo** id de turno | recorre los 7 | Coste y daño, y **cierra el turno** (`index += 1`) |
| Actor no apto | en 5 (`ACTOR_CANNOT_ACT`, `combat_system.gd:280-286`) | Ninguno; no es STALE, va a reserva y `skipped`, que `GameLoop` ignora si no es su turno |
| Objetivo ya no válido | en 5 (`INVALID_TARGET`, :342-357) | STALE: re-decide y **puede ejecutar** otra cosa |

**Consecuencia del caso «mismo id».** La continuación legítima del combate nuevo despierta después: pasa su guarda, `_movement_step` devuelve `true` (el turno ya consta cerrado) y vuelve a pedir. Si aún corre `enemy_turn_delay`, la fase sigue siendo la suya y el actor también: se **ejecuta una segunda acción** y su cierre vuelve a sumar al índice, saltando un actor. **Ded.** (tiempos): con 0,5 s de decisión y 0,8 s de pausa es posible en enemigos. Si la habilidad está en cooldown, el reintento STALE elige otra.

**Qué frena hoy un `execute_combat_action` obsoleto:** turno, no; fase, solo en `GameLoop`; aptitud (I-2), sí; objetivo (I-0c, I-1), sí; alcance y arma, sí.

### D. Cierres y muertes («Motor»)

**1. Cierre duplicado sube el índice dos veces: confirmado por lectura.** `:954`/`:969` solo comparan el actor, que no cambia hasta el siguiente `_process_next_*`; `:961`/`:976` suman **antes** de la espera. La guarda de paso descarta la segunda continuación (el flujo avanza una vez), pero el índice ya va en +2.

| Forma | Qué ocurre |
|---|---|
| (a) Misma llamada dos veces, mismo actor y paso | +2: **se salta un actor** |
| (b) Dos rutas de señal (compañero: `combat_action_completed` y `companion_action_completed`) | +2. La ruta directa (`:984-998`) **no comprueba el actor ni el `request_id`**. No tiene emisor en `core/`, `scenes/` ni `ui/`: solo las pruebas |
| (c) Señal antigua tras empezar otro turno | Otro actor: ignorada en `:954`/`:969`. Mismo id (otro turno o combate) con `request_id` −1 o el vigente: aceptada (`:869-874`). Por la ruta directa: aceptada siempre |

Quién puede cerrar un turno de IA: `AIActionRequester._skip` (`ai_action_requester.gd:207`) y `CombatSystem` (:294 aturdimiento, :547 esquiva, :632 ataque, :1382 `SELF`). En :317 solo el jugador. (:434 es Defender/Huir, fuera de alcance.) No se ha encontrado un turno que se cierre por dos de ellas.

Relacionado: una **segunda petición** del mismo actor tras su cierre, durante la espera, pasa `GameLoop` (fase y actor coinciden). Solo la frena el aturdimiento ya gastado (`:290-292`).

`iam2r_continuations_test.gd:394-399` envía dos cierres y comprueba que hay **un** `enemy_turn_started`, no de quién. No contradice la lectura; no la cubre. El informe M-2R §5 ya describe el salto.

**2. Muerte del siguiente durante la espera: confirmada por lectura.** `:1066-1068` resta si `position <= current_turn_index`. Tras cerrar, el índice apunta ya al **siguiente**: si muere ese (`position == index`), retrocede y **repite el que acaba de actuar**. Con compañeros igual (`:1040-1042`), hacen falta dos o más.

- Correcto: muerte antes del cierre (tick al empezar su turno) y muerte del que ya actuó (T6b, `iam2r_continuations_test.gd:352-366`).
- Producción: el daño de una acción se aplica antes de `combat_action_completed` (`combat_system.gd:609` frente a :632) y los ticks al empezar turno (:475-483). No se ha encontrado nada que mate en la ventana.

**3. `decision_delay` comprueba `is_in_combat` pero no el combate: confirmado** (`enemy_ai.gd:46-48`, `companion_ai.gd:45-47`).

### E. Relación con I-1 e I-2 y corrección 3

- I-1 e I-2 limitan **qué** puede hacerse (objetivo adversario, actor apto), no **cuándo**. Queda un actor vivo y apto fuera de turno.
- Un enemigo muerto por tick **cierra su propio turno** con su petición (`ACTOR_CANNOT_ACT` o sin candidatas → `skipped`). Cancelar las esperas de IA por muerte del actor dejaría el combate parado.

**Pruebas y la corrección 3** (`GameLoop` exige actor de IA == `_current_acting_entity`). **No se ha encontrado ninguna que se rompa.**

| Clase | Pruebas (`test/`) | ¿Le afecta? |
|---|---|---|
| 1. IA fuera de turno deliberada | Ninguna que **pida una acción**. `iam2a_combat_test.gd:275-317` prueba movimiento fuera de turno (`request_move`) | No |
| 2. Actores sin ciclo de turnos | `ia1c_test.gd:299-306, 317-460` (solicitante con emisor falso) | No llega a `GameLoop` |
| 3. Llamada directa a `CombatSystem` | `ia0c:295`, `ia0d:150`, `ia4b:200`, `ia_i1:199`, `ia_i2:279`, `test_spike28_armas:238, 509`, `test_spike29_tecnicas:440` | No |
| 4. Señal que no es una continuación real | `iam2a_combat:285` (`enemy_turn_started`), `:337` y `iam2r_continuations:317` (`companion_action_completed`), `iam2r_continuations:395` | No: no son peticiones |
| Peticiones por `GameLoop` dentro de turno | `ia0c:621`; `iam2d3:111, 118, 133`; `iam2d4:129, 136, 143, 225, 231`; `iam2r_stagger:337, 381, 388`; `iam2b:424`; `ia_i2:175, 191`; `test_spike29:574`; los `decide_and_act` de `iam2a_*`, `iam2b`, `iam2r_*` | No |

`iam2r_stagger:337` envía dos peticiones seguidas; la segunda llega con el turno cerrado y **seguiría pasando** la corrección 3 (mismo actor).

## 3. Veredicto por hipótesis

- **H1.** Confirmado que las esperas de IA no identifican el combate (`enemy_ai.gd:48`, `companion_ai.gd:47`, `ai_decision_runner.gd:120`). La petición en el combate nuevo es posible **solo si la IA antigua sobrevive**; producción la libera. Que la corrutina no se reanude es **Ded.**: lo decide F-H1b.
- **H2.** Confirmada en el código (`ai_decision_runner.gd:90-91`; `game_loop_system.gd:877-905`; `combat_system.gd:266-387`). Requiere que el turno avance durante la espera, y en el juego solo lo cierra el propio actor.
- **H3.** Confirmada en el código (:954-961, :969-976, :984-993). Sin vía de producción.
- **H4.** Confirmada en el código (:1040-1042, :1066-1068). Sin vía de producción.
- **H5.** Comprobar actor == `_current_acting_entity` basta para H2 **cuando el actor es otro**. No basta para H1 (mismo id), ni para un turno posterior del mismo actor, ni para una segunda petición del mismo turno, y no toca la ruta `companion_action_completed`.

## 4. Conclusión general

**(b) Hueco real sin vía de producción conocida.** No es (c): `_turn_step_id` y los rechazos de I-1 e I-2 no impiden que un actor vivo y apto actúe fuera de turno, ni los saltos o repeticiones de índice (H3, H4).

## 5. Diferencias con los documentos

No se ha encontrado ninguna afirmación falsa en `athelia_referencia_sistemas.md` (M-2R), en `estado_actual.md` («Motor»), en el informe M-2R §5 ni en C-04 del informe I-2. Matices que no recogen:

1. El caso «mismo id» puede acabar en **dos acciones ejecutadas en un turno**.
2. Una segunda petición tras el cierre pasa `GameLoop`, también con la corrección 3.
3. `companion_action_completed` no comprueba el actor.
4. `_turn_step_id` distingue combates, pero no un turno cerrado que aún no ha avanzado.
5. La prueba F de M-2R no comprueba qué actor sigue.

## 6. Reproducciones (F) y opciones (G)

### F. Reproducciones diseñadas (no escritas ni ejecutadas)

Todas en pruebas nuevas, sin tocar `core/`, con la técnica de `iam2r_continuations` (esperas reales, `presentation_time_scale` 1 al capturar el temporizador y 0 después, `--fixed-fps` y retardos aleatorios). Las que usan nodos de IA les ponen un `decision_delay` grande.

| Id | Disparador determinista | Resultado esperado hoy | Qué la descartaría |
|---|---|---|---|
| F-H1a (**obligatoria**) | `EnemyAI` de E1 como hijo de la prueba. Combate A en turno de E1; con la espera en curso, desconectar el nodo antiguo de `enemy_turn_started` (no cancela la corrutina); `end_combat`; combate B con los mismos ids hasta el turno de E1 antes de que venza; la IA de B con retardo mayor | La antigua ejecuta en B y cierra; la del nodo nuevo ejecuta una segunda; índice +2 | La antigua no pide nada |
| F-H1b | Liberando el nodo como la escena de producción (`queue_free` en `combat_ended`), con el orden forzado por la prueba y no por el reloj. (1) El nodo se libera y después vence la espera. (2) La espera vence con la liberación aún pendiente | (1) No hay petición. (2) **Ded.:** el nodo sigue en el árbol; `is_in_combat()` la corta salvo que B ya esté en marcha | Que pida en (1), o en (2) sin combate activo |
| F-H1c | F-H1a con compañera (`CompanionAI`) | Igual para Mira | No pide |
| F-H2 | E1, E2; IA de E1 esperando; cerrar su turno desde la prueba (`skipped`); E2 de turno antes de que venza | E1 ejecuta en turno de E2, paga y daña; índice sin cambios | Rechazo o ningún coste |
| F-H3a | E1, E2, E3: dos cierres de E1 | Sigue **E3** | Sigue E2 |
| F-H3b | A1, A2: un cierre por cada ruta | Se salta a A2 | Actúa A2 |
| F-H3c | En el turno de A2, emitir `companion_action_completed(A1)` | Cierra el turno de A2 | Se ignora |
| F-H3d | E1 cierra con ataque y, durante la espera, se envía otra petición suya | Segunda ejecución y salto de E2 | Rechazo |
| F-H4 | E1, E2, E3: cierra E1 y muere **E2** durante la espera (variante con A1, A2, A3) | Vuelve a actuar E1 | Actúa E3 |

**F-H1a, variante con el nodo conectado.** `EnemyAI` se conecta a `enemy_turn_started` en `_ready` y `_exit_tree` solo apaga el runner (`CompanionAI` hace lo mismo con `companion_turn_started`): un nodo antiguo que sobreviva recibe también el turno de B. Hay entonces tres invocaciones (antigua iniciada en A, antigua iniciada en B y la del nodo nuevo), y las dos del nodo antiguo comparten solicitante; `begin()` no comprueba si ya está activo. Es lo que haría un superviviente real. Cada petición se atribuye a su invocación (p. ej. cambiando `decision_delay` del nodo antiguo entre A y B).

H5 no necesita reproducción propia: se mide en F-H1a, F-H2 y F-H3d anotando si el actor que pide coincide con el que tiene el turno.

**Cada reproducción registra:** número de combate (contador de la prueba; no existe id de combate), actor, `get_turn_step_id()`, llamadas a `execute_combat_action`, acciones completadas, PV, estamina y cooldown antes y después, y `current_turn_index` / `_companion_turn_index` antes y después (lectura con `get()`, solo en prueba). En F-H3 y F-H4 se registra además la **secuencia real de actores** que reciben turno: el índice solo no muestra la consecuencia sobre el orden.

**Para validez:** comprobar, como `iam2r_continuations` B, que el segundo turno empieza antes de que venza la espera.

### G. Opciones (sin recomendación)

| Opción | Toca | Coste | Cubre | No cubre | Qué mediría la validación |
|---|---|---|---|---|---|
| A. `EnemyAI`/`CompanionAI` capturan el paso y lo comparan al despertar | `core/` (dos IA; y el runner para la espera de animación) y `test/` | Pequeño. No se ha visto prueba que rompa | H1; H2 cuando ya se abrió otro paso | Turno cerrado sin avanzar, segunda petición, H3, H4 | F-H1a/c y F-H2 sin petición; batería igual |
| B. `GameLoop` exige actor de IA == `_current_acting_entity` | `core/` (un fichero, pocas líneas) y `test/` | Mínimo. Ninguna prueba leída rompe | H2 con otro actor, de cualquier origen de la petición por `GameLoop` | H1, turno posterior del mismo actor, segunda petición, H3, H4, llamadas directas a `Combat` | F-H2 rechazada; F-H1a sigue fallando |
| C. El fin del combate cancela las esperas de IA | `core/` (dos IA) y `test/` | Pequeño. Producción ya libera los nodos. No debe cancelar por muerte del actor | H1 | H2, H3, H4 | F-H1a/c sin petición |
| D. Solo pruebas de regresión y documentación | `test/`, `docs/` | Las F; quedan documentando el comportamiento actual | Nada; detecta | H1–H4 | Que F-H1b siga sin petición |
| E. No hacer nada | nada | Cero; queda el riesgo si aparece otra fuente de cierres o una IA que sobreviva | Nada | H1–H4 | — |

Ninguna de A, B o C cubre H3 ni H4: el origen está en el recuento de índices de `GameLoop`, no en las esperas.

## Otros hallazgos (anotados, sin investigar)

- `AIActionRequester._send` no comprueba si el solicitante está apagado.
- `CombatArenaViewModel._on_reinforcement_spawned` (:306-318) no vuelve a comprobar, tras su frame, que el combate siga.
- `_current_acting_entity` no se limpia al empezar ni al acabar un combate.

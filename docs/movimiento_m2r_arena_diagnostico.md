# M-2R — Diagnóstico de `iam2a_arena_test` (fallo intermitente)

Diagnóstico de solo lectura. No se entrega ningún parche ni se ha tocado el repositorio. La instrumentación vive en una copia descartable (`/tmp/work`); `/tmp/base` no se ha modificado.

**Convención.** «Medido» = ejecutado en la nube (Linux, 2 núcleos, Godot 4.8-stable, `--headless`). «Leído» = deducido del código. «Pendiente» = hay que comprobarlo en el equipo de Fernando (Windows).

---

## 0. Resumen

- **Conclusión: C.** El fallo no lo causa la presentación de la arena, ni las retenciones, ni las animaciones, ni el RNG. Lo causa **estado residual entre combates**: un `await create_timer(enemy_turn_delay)` de `GameLoopSystem` que se creó en un combate anterior sobrevive a `end_combat` y, ~0,8 s después, llama a `_process_next_enemy()` **dentro del combate de la arena**. Eso reinicia el turno de un enemigo (segundo `enemy_turn_started`) o cierra una ronda antes de tiempo.
- Es un defecto latente **del producto** (`GameLoopSystem`), no un reloj de la prueba. La prueba lo destapa porque termina combates a la fuerza con un temporizador de 0,8 s pendiente y arranca el siguiente enseguida.
- Que fallen 6 de 12 en Windows encaja con el mecanismo: depende de la distancia en **tiempo real** entre el final de la sección F y la partida con arena, y esa distancia cambia de máquina a máquina. Medido en la nube: 0 de 20 sin perturbar; 18 de 34 con paradas aleatorias de fotograma.
- **Importa para M-2C:** un `enemy_turn_started` duplicado reasigna el presupuesto de movimiento (`Combat._begin_ai_turn`), así que con el movimiento de IA activado el duplicado se traduce en **movimiento doble**, que es justo lo que se ve en el fallo.

---

## 1. Entorno y tasa de fallos observada

| Dato | Valor |
|---|---|
| Godot | `4.8.stable.official.6b1d9928d` |
| Commit | `9cdd5519fbebc6f1079e832d7926277d50eb75e4` (clon `--depth 1`) |
| ¿Contiene M-2R? | **No** (no existe `test/iam2r_fall_test.gd` ni `Combat.resolve_fall`). Es la base `9cdd551`; el fallo existe ahí, así que el diagnóstico se hizo sobre ella. **Parte B: no realizada.** |
| Máquina | 2 núcleos, sin GPU |
| Importación (`--headless --import`) | `/tmp/base` y `/tmp/work`: **0** `SCRIPT ERROR\|Parse Error`; 88 `Cannot open file …translation` en ambas (ya salían en la base) |
| Línea base `/tmp/base`, 20 ejecuciones | **0 fallos de 20**, rc=0 en todas, 5,9–6,1 s cada una. (Los `FAILURE` del log son tiradas de dado, no fallos de la prueba.) |
| Resumen de la prueba | `=== IA-M2A (arena): 33 OK, 0 fallos ===` en las 20 |

Sin perturbar, en la nube **no se reproduce**. Se reproduce al alterar el tiempo (§3).

---

## 2. Qué hace la prueba y dónde entra el tiempo (Fase 1)

### 2.1 La comparación (leído: `test/iam2a_arena_test.gd`, `_play` y `_test_h_same_combat`)

- Dos combates con los mismos guerreros (`iam2a_ar_e1`, `iam2a_ar_e2`), cada uno con su nodo `EnemyAI`, el protagonista pasando turno (`_auto_pass`) y `context.set_seed(31)`, `seed(4242)`.
- Primero `_play(0.0)` (sin vista: `presentation_time_scale = 0`) y después `_open_panel()` + `_play(0.15)` (con arena).
- «Mismos eventos» = el array `_log`: líneas `move …`, `decision #seq actor skill → target`, `request actor skill → target`, más `ronda N` y la casilla final de cada combatiente. Quedan fuera el tiempo, el fotograma y cualquier señal de presentación.
- El bucle de cada partida termina cuando `round_number >= 6` (tope de 60 s reales).
- Comparten estado: `GameLoop`, `Combat`, `Resources`, `Skills`, `EventBus`, RNG global (re-sembrado) y **los temporizadores pendientes de `SceneTree`**. Cada partida empieza con `_reset()` (`end_combat("defeat")`, 5 fotogramas, estado `MENU`), que **no cancela temporizadores**.

### 2.2 Puntos de espera en el camino prueba → GameLoop → Combat → IA → arena

| # | Punto (fichero · función) | Reloj | ¿Cambia cuándo se decide, mueve o emite? |
|---|---|---|---|
| 1 | `iam2a_arena_test` · `_wait_phase`, `_reset`, bucle de `_play` (`process_frame`) | fotogramas | Solo observa/espera; no altera la lógica |
| 2 | `iam2a_arena_test` · `_on_phase` (`call_deferred` de fin de turno del jugador) | fin de fotograma | Orden fijo; sin variación medida |
| 3 | `GameLoopSystem._start_player_turn` L690 · `await process_frame` | fotograma | Orden fijo |
| 4 | `GameLoopSystem._end_round` L806 · timer `ROUND_END_PAUSE`·escala | **tiempo real** | Separa rondas (45 ms con escala 0,15; 0 sin vista) |
| 5 | **`GameLoopSystem._on_combat_action_completed` L932 (enemigos), L920/L946 (compañeros) · timer `enemy_turn_delay`/`companion_turn_delay`·escala, y luego `_process_next_enemy()`/`_process_next_companion()`** | **tiempo real** | **Sí. Sin comprobar a qué combate/ronda/turno pertenece. Sobrevive a `end_combat`. Es el origen del fallo.** |
| 6 | `EnemyAI._on_enemy_turn_started` L46 · timer `decision_delay`·escala (0 en la prueba) | tiempo real | Solo comprueba `is_inside_tree` e `is_in_combat`; no la identidad del turno |
| 7 | `AIDecisionRunner._movement_step` L109–117 · `await GameLoop.wait_presentation()` | fotogramas + timer de tope | Retrasa la decisión hasta que acaba la animación; no cambia el orden dentro del turno. Tras la espera comprueba `is_in_combat` e `is_ai_turn_of` |
| 8 | `GameLoopSystem.wait_presentation` L427–438 · timer de tope (`3,0`·escala) + `process_frame` | tiempo real | Solo acota la espera |
| 9 | `CombatBoardView.animate_move` L184 · `Tween` (`min(coste·0,12; 0,6)·escala`) | tiempo real (delta) | Su fin suelta la retención |
| 10 | `CombatArenaViewModel._on_combatant_moved` L537 · síncrono | — | Toma la retención **antes** de avisar a la vista; sin diferir |
| 11 | `Combat.request_move` L1431 · síncrono, sin `await` | — | Emite `combatant_moved` dentro de la llamada |
| 12 | `CombatBoardView._layout` · `_finish_all_animations(true)` al redimensionar | evento de UI | Solo suelta retenciones |
| 13 | `Combat._process` | — | `pass` |

### 2.3 Respuestas a las preguntas de la Fase 1 (leído, y medido donde se indica)

- **¿El runner espera a la presentación antes de decidir?** Sí (punto 7): con arena y escala > 0 hay retención y decide tras la animación (≈54 ms reales para coste 3 a escala 0,15). Sin vista no hay retención. Es intencionado (M-2A) y **no cambia ni el orden ni el contenido** de los eventos de un turno.
- **¿Puede la arena retrasar a la IA con efecto en la lógica?** Solo alarga la ventana de tiempo real en la que puede aterrizar un temporizador ajeno (punto 5). Medido: sin ese temporizador, 60 de 60 comparaciones pasan aunque haya arena, retenciones, animaciones y paradas de fotograma (§3, E3).
- **RNG:** en la línea base (20 de 20) las cuatro tiradas de la sección H son `39` (dos ataques por combate, `seed(4242)`), así que entre `seed()` y las tiradas la arena no consume RNG global. En las 14 ejecuciones con jitter de la serie `j2`, 7 tienen alguna tirada distinta de 39 y **las 7 son ejecuciones ya fallidas** (de las 9 fallidas; ninguna ejecución que pasa las tiene): es consecuencia de que el combate diverge (otro orden de ataques), no su causa. En `ui/` el único `randf`/`randi` es el de la creación de personaje, fuera del camino de la arena. El RNG de IA es el propio del contexto.
- **¿Qué es el evento 7?** En la ejecución correcta, `decision #2 iam2a_ar_e1  → ` (ronda 2: `skill.enemy.defend` sigue en enfriamiento de 2 rondas, no hay candidatas, el turno se cierra con `pasa el turno (no_candidates)` y **no hay `request`**). La línea siguiente es `move iam2a_ar_e2 (12,5)→(9,2)`. Por eso está «entre una decisión y un movimiento».

---

## 3. Experimentos (todos en `/tmp/work`)

Instrumentación común: contador monotónico + fotograma + ms en cada evento (`TRACE`), trazas de los temporizadores de `GameLoop` (`GLTRACE`), volcado de ambos registros y un gancho `ATH_JITTER=p,ms,semilla` que, en `_process` de la prueba, hace `OS.delay_msec(rand 1..ms)` con probabilidad `p` por fotograma usando un RNG propio (no toca el RNG global). Comando base:

```bash
/tmp/godotbin/godot --headless --path /tmp/work --log-file /tmp/X.log res://test/iam2a_arena_test.tscn
```

| Exp. | Qué se cambió | N | Resultado |
|---|---|---|---|
| **E0** línea base | nada (`/tmp/base`) | 20 | **0 fallos** |
| **E1a** carga de CPU | 4 bucles ocupados en paralelo | 20 | **0 fallos** (7,2–7,9 s por ejecución) |
| **E1b** `--fixed-fps 30` / `60` | tiempo virtual | 6 + 6 | **12 pasan** |
| **E1c** `--fixed-fps 500` | tiempo virtual | 6 | **6 fallan, siempre igual**: primera diferencia en 11 |
| **E1d** paradas aleatorias de fotograma | `ATH_JITTER=0.05,80,run` | 20 + 14 | **9/20 y 9/14 fallan** (18 de 34). Primera diferencia en 7 (9 veces), 4 (4), 6 (3), 8 (2) |
| **E2** orden real | trazas con contador y fotograma | — | §4 |
| **E3a** solo sección H, sin A–G (`ATH_ONLY_H=1`), jitter | `HA` / `AA` / `HH` | 20 / 20 / 20 | **60 de 60 pasan** |
| **E3b** prueba completa, jitter, arena **contra arena** | `ATH_H_MODE=AA` | 14 | **8 fallan** (arena vs arena difiere) |
| **E3c** prueba completa, jitter, sin vista **contra sin vista** | `ATH_H_MODE=HH` | 14 | **1 falla** (mismo mecanismo, §4) |
| **E4a** llamada inyectada | una sola llamada a `GameLoop._process_next_enemy()` a +0…2300 ms del inicio de la arena, solo-H, sin jitter | 17 | **Falla con +100, 200, 300, 500, 700, 900 ms**; pasa con 0, 400, 600, 800 y 1000–2000 ms (con +2300 ya no hubo llamada: la partida había terminado). Mismas firmas (7, 11, 17, 4) |
| **E4b** espera previa | 1000 ms antes de la partida con arena (jitter, prueba completa) | 14 | **0 fallos** |
| **E5** producto | simulador `combat_sim_runner` (motor real: `GameLoop`, `Combat`, `CombatProductionScene`, IA), `--ai-movement=enemy --enforce-range=enemy`, semilla fija, 5 escenarios × 4; serie normal frente a serie con 4 bucles de CPU | 20 combates | **20 de 20 idénticos** (2585 líneas de evento) |
| **E6** base frente a M-2R | — | — | **No aplicable** (el clon no contiene M-2R) |
| **E7** prototipo de guarda (descartable) | época de combate + ronda + índice capturados al crear el temporizador y comprobados al dispararse | 20 | **0 fallos**; 40 disparos descartados |

Notas:
- E1a: la carga uniforme desplaza todo a la vez y el temporizador sigue cayendo en un tramo inocuo (ver §4). No es que el tiempo no importe: el jitter aleatorio sí lo cambia.
- E1b/E1c: con `--fixed-fps` el resultado es determinista **según el valor**. Con tiempo virtual el reparto entre fotogramas y temporizadores es fijo; eso demuestra dependencia del tiempo, no del azar. En esas ejecuciones `rc=1` viene de otros chequeos de la prueba que miden `Time.get_ticks_msec()` real (sección F); la línea de la sección H es la que se contó.
- E4a: no sé por qué pasan los desfases 600 y 1000 ms. En ambos la llamada cae ~4 ms después de empezar el turno legítimo de e2 y no deja huella en el registro. **Hipótesis sin comprobar:** el segundo turno corre antes de que el primero haya consumido presupuesto y acaba sin emitir nada propio.
- No se hizo: ejecución sin `--headless`, `--disable-vsync` ni `xvfb`. Fernando ejecuta con `--headless` (`run_ia_tests.ps1`), así que no era la condición relevante.

---

## 4. La primera divergencia, con eventos concretos

Ejecución fallida de la nube (`j2_3`, firma «diferencia en 7»). Tiempos en ms, fotograma `f`.

**Origen (en la propia prueba, antes de H):**
1. Sección F (`_test_f_view_never_answers`): el lobo ataca a escala 1,0. Al completarse la acción, `GameLoopSystem._on_combat_action_completed` crea un timer de **0,8 s** (`tid=2`, t=3603).
2. Sección G: `_wolf_turn` → `_reset()` → `end_combat("defeat")`. El timer sigue vivo; nadie lo cancela. (Pasa lo mismo con el de la sección B: `tid=1`, que dispara dentro de la sección F.)
3. Se juegan H (sin vista, ~0,25 s reales, termina antes de que dispare nada) y después la arena (≈2 s reales).

**En la partida con arena (ronda 1 → 2):**

| t | f | Evento |
|---|---|---|
| 4379 | 407 | e2 completa su acción; se crea su timer legítimo `tid=14` (0,12 s) |
| **4397** | 410 | **Dispara `tid=2` (heredado, creado en el combate del lobo)** con `idx=2`, fase `ENEMY_ACTION_RESOLVE` → `_process_next_enemy()` ve `idx ≥ n` y llama a `_end_turn()`: **`TURN_END` llega 18 ms después de la acción de e2, no a los 120 ms** |
| 4458 | 417 | Empieza la ronda 2, 79 ms después de la acción de e2 (con el temporizador legítimo habría sido a ≥165 ms) |
| 4468 | 418 | `enemy_turn_started e1`; `Combat._begin_ai_turn` le da su presupuesto (3) |
| 4470 | 418 | `move e1 (12,0)→(9,0)` (coste 3); espera la animación |
| **4492** | 422 | **Dispara `tid=14`** (el legítimo, creado en la **ronda 1**) con `idx=0` → `_process_next_enemy()` relanza a e1 |
| 4493 | 422 | **Segundo `enemy_turn_started e1`**; `_begin_ai_turn` **reasigna el presupuesto** de e1 |
| 4500 | 423 | `move e1 (9,0)→(6,0)` (coste 3): **e1 se mueve dos veces en el mismo turno** |
| 4576 | 429 | `decision #2 e1` |

Registro `_log`: sin vista, índice 7 = `decision #2 iam2a_ar_e1  → `; arena, índice 7 = `move iam2a_ar_e1 (9, 0)→(6, 0) (3)`. A partir de ahí todo va desplazado. Es la firma que describe Fernando (evento 7, entre una decisión y un movimiento).

**Por qué a veces pasa.** El temporizador heredado siempre existe: también en las ejecuciones que pasan (en la ejecución sin perturbar de la nube dispara a +355 ms de empezar la arena y la prueba pasa). Que falle depende de en qué punto de la ronda 1 aterriza: durante `ROUND_END` el propio código lo descarta (`_end_turn() ignorado: transición a TURN_END rechazada`, hay un comentario sobre «llamada duplicada/tardía»); durante el turno de un enemigo lo reinicia. Ese punto es la diferencia, en tiempo real, entre el final de F y el inicio de la arena. El barrido E4a lo reproduce a voluntad.

**Por qué H casi nunca falla:** con escala 0 el combate dura unos 250 ms, mucho menos que 0,8 s, y suele acabar antes de que dispare. La arena, a escala 0,15, dura ≈2 s: es la que recibe el temporizador. Es una cuestión de ventana, no de inmunidad: en `HH` (sin vista contra sin vista) falló 1 de 14, y la traza muestra el mismo mecanismo (el `tid=2` de la sección F, creado en t=3601, disparó en t=4387 dentro de la **segunda** partida sin vista, ronda 5, `idx=0`, y relanzó a e1; primera diferencia en 23: un `decision #9 e1 basic_attack` de más).

---

## 5. Conclusión: C

**Hechos que la sostienen.** (1) El temporizador de `enemy_turn_delay` creado en la sección F dispara dentro de la partida con arena en 14 de 14 ejecuciones con jitter, y también en la ejecución sin perturbar que pasa (traza por época de combate: `HEREDADO DE OTRO COMBATE`, con otro heredado de la sección B que dispara dentro de F). Existe siempre; que falle depende de dónde aterrice. (2) Inyectar **una sola** llamada a `_process_next_enemy()` reproduce el fallo con las mismas firmas, y quitar el temporizador heredado —omitiendo A–G, esperando 1 s, o con la guarda— da 0 fallos en 60, 14 y 20 ejecuciones respectivamente, con arena, retenciones, animaciones y jitter presentes.

**Lo que sigue siendo hipótesis.**
- Que los fallos de Fernando sean exactamente este mecanismo. La firma coincide (diferencia en 7, decisión frente a movimiento) y la tasa del 50 % es la esperable de un efecto que depende de una distancia en tiempo real, pero **no se ha medido en Windows**. Lo comprueba el paquete adjunto (`athelia_arena_diag_windows.zip`): cada ejecución indica cuántos temporizadores heredados dispararon y en qué ms.
- Hasta dónde llega en el producto. Para darse hace falta terminar un combate (`end_combat`) con un temporizador de ritmo pendiente y empezar otro antes de que expire (≤0,8 s a escala 1). En el flujo normal `_check_combat_conditions()` corta antes de crear el temporizador; podrían alcanzarlo un `end_combat` forzado, una carga rápida (F9) o un cambio de escena. **No lo he medido.**

**A, B, C.** No es **A** (no hay reloj ni `await` propios de la prueba que decidan el orden; el origen está en `GameLoopSystem`). No es **B** en el sentido de la pregunta: la presentación no influye en cuándo decide o se mueve la IA salvo ampliar la ventana. Es **C**: estado residual entre dos ejecuciones comparadas (temporizadores de un combate que actúan en el siguiente). El defecto está en el producto, pero lo expone la prueba.

---

## 6. Opciones de solución (solo descritas)

1. **La más simple, solo prueba: aislar la sección H.** Ejecutarla primero, o en su propia escena (proceso nuevo), de modo que no herede temporizadores de A–G.
   - Cambia: solo `iam2a_arena_test`. Riesgo: oculta el defecto; A–G siguen recibiendo temporizadores ajenos (ya ocurre con `tid=1` dentro de F). Pierde: la detección de este tipo de fallo en el resto de pruebas.
2. **Solo prueba: drenar antes de comparar.** Esperar ≥0,8 s·escala máxima tras terminar los combates del lobo (medido: 1 s da 14 de 14).
   - Cambia: `_reset()` o el principio de H. Riesgo: alarga la prueba ~1 s y depende de un valor mágico (si cambia `enemy_turn_delay`, deja de valer). Pierde: tiempo de ejecución.
3. **Producto, mínima: guarda por pertenencia del temporizador.** Cada continuación captura (época de combate, ronda, índice) y se descarta si ha cambiado. Es lo que prototipé (20 de 20 sin fallos).
   - Cambia: los cinco `await create_timer` de `GameLoopSystem` (L806, L920, L932, L946; el prototipo solo cubre el de enemigos). Riesgos: `current_turn_index` se corrige a propósito cuando un enemigo huye (L960–973, L1012); una guarda por índice podría descartar un temporizador legítimo y **parar el combate**. Habría que cubrir ese caso. No se ha probado con huidas ni con compañeros. Pierde: nada funcional; añade estado.
4. **Producto, estructural: un único avance de turno propio y cancelable.** Sustituir los temporizadores sueltos por uno solo que `end_combat` cancele y que `_process_next_*` valide (fase y actor esperados).
   - Cambia: el flujo de turnos. Riesgo: mayor alcance y más superficie de regresión. Ventaja: elimina la clase de errores.
5. **Un reloj compartido** (prueba y producto avanzan por un mismo reloj virtual): **no lo recomiendo**. La evidencia no lo exige: sin temporizador heredado hay 60 de 60 comparaciones idénticas con tiempo real.

---

## 7. Implicación para M-2C

- **Cómo activar el movimiento de IA.** El movimiento no causa el problema, pero lo agrava: `Combat._begin_ai_turn` reasigna el presupuesto en cada `enemy_turn_started`. Con `ai_movement_for` vacío hoy (`data/combat/movement_rules.json`) un turno duplicado solo repite una decisión; con el movimiento activo es **movimiento gratis**. Además, las retenciones (hasta `3,0 s·escala`) alargan cada turno y ensanchan la ventana donde puede caer un disparo ajeno.
- **Conviene** tratar la guarda por pertenencia (opción 3 o 4) como condición previa a activar el movimiento de IA en producción, o al menos decidir conscientemente no hacerlo.
- **Compuerta de pruebas.** Mientras no haya guarda, cualquier comparación entre dos partidas de la misma prueba debe ejecutarse sin temporizadores pendientes (opciones 1 o 2). Una compuerta que falla el 50 % en Windows y nunca en la nube no sirve para M-2C.
- **No cambia** la conclusión del informe de M-2R sobre el diseño del movimiento: es independiente.

---

## 8. Parte B

**No realizada.** El clon contiene la base `9cdd551`, no M-2R (§1). Queda en blanco.

---

## Anexo — qué se entrega con este informe

- `athelia_arena_diag_windows.zip`: dos ficheros instrumentados de la **base** `9cdd551` (`test/iam2a_arena_test.gd`, `core/game_loop_system.gd`), `run_arena_diag.ps1` y `LEEME.md`. Se copian a un worktree de la base, no al repositorio de trabajo. Sin variables de entorno solo imprimen. **No se ha ejecutado en Windows ni en PowerShell.**
- Supuesto no verificado: que `/tmp/work` (base + instrumentación) se comporte en Windows como en la nube.

# I-3, Fase 1 — Spec: reproducciones de continuaciones y cierres de turno (solo pruebas)

**Versión:** v3 aprobada e implementada (informe: `docs/integridad_i3_fase1_informe.md`) (v2 incorporó las seis precisiones de ChatGPT sobre la v1: estado inicial real, inventario completo de ficheros, ventana de F-H4, camino de decisión en F-H2, atribución en la variante conectada y qué se repite; la v3 añade dos más: orden de los dos cierres en F-H3a y validez de F-H1b (2))
**Fecha:** 2026-12-31
**Base:** `docs/integridad_i3_fase0_informe.md` (§2 B–D, §3, §6 F)
**Autorización:** ninguna modificación de `core/`, `ui/`, `data/` ni `scenes/`. Solo se crean ficheros en `test/` y `docs/`. Ninguna corrección, aunque una reproducción muestre un defecto.

## 1. Objetivo

Comprobar ejecutando, y sin cambiar el juego, qué hacen hoy las continuaciones de la IA y los cierres de turno en los casos que la Fase 0 solo pudo describir leyendo. Cada reproducción deja registrado el comportamiento actual, para decidir la Fase 2 con datos y para que, si luego se corrige, la prueba cambie de forma visible.

**No se decide aquí** si se corrige, ni qué opción de la tabla G del informe se aplica.

## 2. Alcance

| Caso (informe §6 F) | Hipótesis | En la Fase 1 |
|---|---|---|
| F-H1a combate antiguo → combate nuevo con ids repetidos, `EnemyAI` | H1, H5 | **Sí** |
| F-H1b nodo liberado como en producción, dos órdenes | H1 | **Sí** |
| F-H1c igual con `CompanionAI` | H1 | **Sí** |
| F-H2 petición de IA tras cerrarse su turno, con otro actor de turno | H2, H5 | **Sí** |
| F-H3a dos cierres del mismo actor | H3 | **Sí** |
| F-H3d segunda petición del mismo actor tras su cierre | H3, H5 | **Sí** |
| F-H4 muerte del siguiente durante la espera (enemigos; variante con compañeros) | H4 | **Sí** |
| **F-H3b** un cierre por cada ruta de señal de compañero | H3 | **Fuera** |
| **F-H3c** `companion_action_completed` ajeno en el turno de otro compañero | H3 | **Fuera** |

**Por qué quedan fuera F-H3b y F-H3c (decisión de Fernando, 2026-12-31).** Ejercitan la ruta directa `companion_action_completed` (`game_loop_system.gd:984-998`), que no tiene emisor en `core/`, `scenes/` ni `ui/`: solo la usan pruebas. Reproducirlas mediría un camino que el juego no recorre. Se reabren si aparece un emisor real. La ruta queda anotada en el informe como hallazgo sin reproducir.

H5 no tiene caso propio: se mide en F-H1a, F-H2 y F-H3d anotando si el actor que pide coincide con el que tiene el turno.

## 3. Diseño de las pruebas

Un fichero nuevo: `test/ia_i3_test.gd` y `ia_i3_test.tscn`, con la línea de resumen que lee `run_ia_tests.ps1` (sería la escena 46). No declara `class_name`, salvo que sea imprescindible; si lo declara, se avisa para abrir el editor una vez.

**Técnica.** La de `iam2r_continuations_test`: esperas reales, `presentation_time_scale` en 1 al capturar el temporizador y 0 después, retardos aleatorios y `--fixed-fps`. Los nodos de IA llevan un `decision_delay` grande para que la prueba, y no el reloj, fije el orden. En la prueba se pueden leer miembros privados con `get()` (índices, contadores); el juego no se toca.

**Dos tipos de comprobación por caso**

| Tipo | Qué es | Si falla |
|---|---|---|
| **V (validez)** | El orden que exige el caso se produjo de verdad (por ejemplo, el segundo turno empezó antes de que venciera la espera, como en `iam2r_continuations` B) | La prueba falla: la reproducción no era válida |
| **O (observado)** | Lo que ocurrió: llamadas a `execute_combat_action`, acciones completadas, costes, índice y secuencia de actores | Ver el §4 |

**Qué registra cada reproducción** (lo fijado en la spec de la Fase 0, bloque F): número de combate (contador de la prueba; no existe id), actor que pide, `get_turn_step_id()`, llamadas a `execute_combat_action`, acciones completadas, PV, estamina y cooldown antes y después, `current_turn_index` y `_companion_turn_index` antes y después, y la **secuencia real de actores** que reciben turno. El índice solo no muestra la consecuencia sobre el orden. En cada caso anota también si el actor que pide coincide con `_current_acting_entity`.

## 4. Qué se afirma en O

- **Casos con resultado esperado leído** (F-H1a, F-H1c, F-H2, F-H3a, F-H3d, F-H4): O afirma el resultado que el informe da como esperado hoy. La prueba pasa documentando el comportamiento **actual**, defectuoso o no, y cambiará cuando se corrija. Cada una lleva un comentario «CARACTERIZACIÓN: describe el comportamiento actual; la corrección de I-3 la invertirá».
- **Si lo observado contradice lo esperado, el agente para.** No reescribe la expectativa para que pase: documenta qué se observó, deja la prueba sin esa afirmación y lo informa. Es un hallazgo, y puede descartar una hipótesis.
- **F-H1b, caso 2 (espera vence con la liberación pendiente):** el resultado esperado es **deducido**, no leído. Aquí O **no afirma nada**: solo registra. El informe dice si se confirma o no la deducción. Es el caso que decide si H1 tiene una vía real.
- F-H1b, caso 1 (nodo liberado antes de vencer): se afirma «no hay petición», pero solo si el orden se ha forzado por la prueba y no por el reloj; si no, es de V.

## 5. Casos

Disparadores y resultados esperados, según la tabla del informe (§6 F). `E1`, `E2`, `E3` son enemigos y `A1`, `A2`, `A3` aliados.

| Id | Disparador | Esperado hoy (O) | Qué lo contradiría |
|---|---|---|---|
| F-H1a | `EnemyAI` de E1 como hijo de la prueba. Combate A en turno de E1; con la espera en curso se desconecta el nodo antiguo de `enemy_turn_started` (no cancela la corrutina); `end_combat`; combate B con los mismos ids hasta el turno de E1, antes de que venza. La IA de B con retardo mayor | La antigua ejecuta en B y cierra; la del nodo nuevo ejecuta una segunda; índice +2 | La antigua no pide nada |
| F-H1a, variante conectada | Igual, pero el nodo antiguo sigue conectado a `enemy_turn_started`: hay tres invocaciones (ver §5.3). Atribución según el §5.3 | Registrar; el informe describe lo que ocurre y declara si la atribución es fiable | — |
| F-H1b (1) | El nodo se libera como producción (`queue_free` en `combat_ended`) y después vence la espera | No hay petición | Que pida |
| F-H1b (2) | La espera vence con la liberación aún pendiente (ver §5.5) | **Solo registrar** | — |
| F-H1c | F-H1a con `CompanionAI` | Igual para la compañera | No pide |
| F-H2 | E1, E2; IA de E1 esperando **sin movimiento** (ver §5.2); se cierra su turno desde la prueba (`skipped`); E2 de turno antes de que venza | E1 ejecuta en turno de E2, paga y daña; índice sin cambios | Rechazo o ningún coste |
| F-H3a | E1, E2, E3: dos cierres de E1, con el orden fijado en el §5.4 | Sigue **E3** | Sigue E2 |
| F-H3d | E1 cierra con un ataque y, durante la espera, se envía otra petición suya | Segunda ejecución y salto de E2 | Rechazo |
| F-H4 | E1, E2, E3: cierra E1 y muere **E2** en la ventana descrita en el §5.1; variante con A1, A2, A3 (`_companion_turn_index`) | Vuelve a actuar E1 | Actúa E3 |

### 5.1 F-H4: la ventana de muerte

La reproducción solo es válida si se cumple este orden, y cada paso lleva su comprobación V:

1. E1 cierra su turno.
2. El índice avanza hacia E2.
3. E2 muere **antes** de que el sistema procese su turno y antes de que se abra el de E3.
4. Se observa qué actor recibe realmente el siguiente turno.

V debe demostrar que la muerte cae exactamente en esa ventana. Si E2 ya había recibido turno, o murió antes de que E1 cerrara, la reproducción no es válida (falla V, no se interpreta O). Lo mismo para la variante con A1, A2, A3 y `_companion_turn_index`.

### 5.2 F-H2: que el movimiento no altere la reproducción

E1 no puede entrar en un recorrido de movimiento que detenga la continuación antes de pedir la acción: `_movement_step()` vuelve a comprobar el turno y un rechazo se atribuiría a una protección que, en el camino sin movimiento, no existe. La prueba configura el combate sin movimiento para E1 (política desactivada) y V comprueba que no hubo recorrido de movimiento. El informe registra **qué camino de decisión se ejercitó**. Si se quiere medir también el camino con movimiento, es un caso aparte, anotado como tal.

### 5.3 F-H1a, variante conectada: atribución

El retardo de una corrutina que ya espera queda fijado al crear su temporizador; cambiar `decision_delay` después **no** modifica esa espera. Por tanto la prueba distingue explícitamente tres continuaciones:

- **(i)** la invocación antigua, iniciada en el combate A;
- **(ii)** la invocación nueva del mismo nodo antiguo, al recibir la señal del combate B;
- **(iii)** la invocación del nodo nuevo.

Atribuir una petición al nodo que la emite no basta: interesa qué continuación concreta la produjo. Se distinguen fijando `decision_delay` **antes de crear cada espera** con valores distintos y suficientemente separados, y comprobando el orden de vencimiento. Si no se puede atribuir de forma fiable sin tocar código de producción, el informe **registra la limitación** y no afirma una atribución que la prueba no demuestra.

### 5.4 F-H3a: que los dos cierres pertenezcan al mismo paso

El resultado esperado (sigue E3 y no E2) depende de que el segundo cierre llegue antes de que cambie el actor activo. Orden que la prueba fija y V comprueba:

1. E1 tiene el turno y su paso está activo.
2. Se envía el primer cierre de E1.
3. El índice avanza, pero E1 sigue siendo `_current_acting_entity`.
4. Se envía el segundo cierre de E1 **antes** de que se active E2.
5. Se registra la secuencia real de actores.

Si el segundo cierre se envía cuando E2 ya es el actor activo, no se ha reproducido el caso de la Fase 0: **falla V**, y no se interpreta como una protección contra el doble cierre.

### 5.5 F-H1b (2): la continuación vence con el nodo vivo

Este caso puede decidir si H1 tiene una vía real, así que V debe demostrar **a la vez**, en el mismo instante de la reanudación:

- se ha solicitado `queue_free()` sobre el nodo;
- el nodo **todavía no** ha sido liberado (`is_instance_valid` verdadero y `is_queued_for_deletion()` verdadero cuando la continuación se reanuda);
- la espera ha vencido y la continuación ha tenido oportunidad de reanudarse.

No basta con que `queue_free()` se llamara antes de terminar la prueba. Si el nodo ya estaba liberado al reanudarse, se midió el caso 1, no el 2. Si con la técnica disponible Godot no permite establecer ese orden de forma determinista, **se documenta la limitación** y el resultado no se presenta como una reproducción válida.

## 6. Comprobaciones previas

Antes de escribir nada:

1. **Estado inicial.** Obtén `HEAD` y la referencia local `origin/main` de los metadatos de Git. Comprueba el estado real del directorio de trabajo y del índice: con Git si está disponible; si no, inspeccionando los ficheros y declarando expresamente la limitación (los metadatos de `.git` no bastan para reconstruir `git status`: los ficheros modificados y no rastreados dependen del contenido del directorio de trabajo). **No empieces a escribir si no puedes establecer el estado inicial con suficiente certeza**, y no presentes como comprobado un `git status` que no has podido obtener.
2. Repetir sobre el commit de partida la lectura de `iam2r_continuations_test.gd` (técnica de retención y de validez) y de los puntos citados del informe (`game_loop_system.gd:954-961, 969-976, 1040-1042, 1066-1068`; `enemy_ai.gd:46-48`; `ai_decision_runner.gd:116-126`). Si alguno no coincide con el informe, **parar e informar** antes de escribir.

## 7. Qué no se hace

- No se modifica ni se crea ningún fichero fuera de `test/` y `docs/`; en particular, ningún `core/`. Se demuestra con el inventario completo del §8, no solo con `git diff --stat`.
- No se toca `run_ia_tests.ps1` salvo para añadir la escena nueva, si es la forma de que entre en la batería.
- No se ejecutan series de combates.
- No se corrige nada ni se «aprovecha» una reproducción para arreglar otra cosa.
- D-03, el planificador y los otros hallazgos del informe siguen fuera.

## 8. Criterio de aceptación

- `ia_i3` pasa en Linux con todos sus V y sus O afirmados.
- **Repeticiones:** se repite la **escena completa** `ia_i3`, con todos sus casos: **retardos aleatorios, 20 de 20**, y `--fixed-fps 500`, **3 de 3**. Cada ejecución registra V y O por separado, para que una reproducción inválida (V) no se confunda con un resultado distinto (O).
- La batería de 45 escenas `ia*` anterior sigue en verde, con «0 fallos» y «errores de script: 0»; con `ia_i3` son 46. Las tres escenas de integridad y los spikes 28 y 29 siguen en verde.
- **Inventario de alcance.** `git diff --stat` solo muestra ficheros rastreados y no los nuevos. La afirmación de alcance se basa en el inventario completo: cambios en rastreados, **archivos nuevos sin seguimiento** (p. ej. `git status --porcelain` o `git ls-files --others --exclude-standard`) y cualquier fichero modificado o creado fuera de `test/` y `docs/` (debe haber cero). Si Git no está disponible, inventario por inspección con la limitación declarada.
- Validación en Windows (Fernando): `.\test\run_ia_tests.ps1` en verde y la prueba repetida.

## 9. Informe

`docs/integridad_i3_fase1_informe.md`, con:

1. Commit de partida, comprobaciones previas, estado inicial establecido (y cómo) e inventario final de ficheros (rastreados, nuevos, y cero fuera de `test/` y `docs/`).
2. Una tabla por caso: validez (V), observado, esperado, y si coincide. Cuando no coincida, qué se observó exactamente.
3. Veredicto por hipótesis (H1–H5) con lo **observado**, distinguiendo lo confirmado ejecutando de lo que sigue deducido. Qué dice F-H1b (2) sobre una vía real de H1.
4. H5: en qué casos pedía un actor distinto del que tenía el turno. Camino de decisión ejercitado en F-H2 y atribución (o limitación) en la variante conectada de F-H1a.
5. Resultados de ejecución: Linux, repeticiones, batería; y lo que valide Fernando en Windows.
6. **Qué dice la Fase 1 sobre la tabla G:** qué opciones habrían impedido cada comportamiento observado, sin recomendar. Añade la opción «cierre idempotente por paso» (cada paso se cierra una sola vez y un segundo cierre se ignora) para H3 y H4, que ninguna de A, B y C cubría.
7. Hallazgos nuevos (lista aparte, sin investigar) y la anotación de F-H3b y F-H3c como no reproducidas.

**Parada.** Al terminar el informe, el agente se detiene. La Fase 2 requiere otra decisión de Fernando.

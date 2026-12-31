# Prompt — Cierre de documentación de I-3 (Fases 0 y 1)

Trabajas en Athelia (Godot 4.8, GDScript). Esta tarea es **solo de documentación**: no toques `core/`, `ui/`, `data/`, `test/` ni `scenes/`, no ejecutes Godot ni series, y no cambies cifras ni líneas base. Un solo commit al final, **sin `push`**.

Contexto: I-3 (integridad temporal: C-04 y C-05) tiene la Fase 0 cerrada (`docs/integridad_i3_fase0_informe.md`, por lectura) y la Fase 1 cerrada (`docs/integridad_i3_fase1_informe.md`, reproducciones ejecutadas en `test/ia_i3_test.gd`). Conclusión de la Fase 1: H1–H4 **confirmadas ejecutando**, ninguna con vía de producción conocida; H5 cierta solo en parte. **No se ha corregido nada.** La **Fase 2 es una decisión abierta de Fernando**; no la decidas ni la recomiendes.

## Qué hacer

0. **Estado inicial.** `git status` y `git log --oneline -8`. Si no tienes consola, **no inventes**: pídele a Fernando que ejecute ambos comandos y espera. Anota los hashes reales de: docs de la Fase 0 (se conoce `38c038f`), spec y prompt de la Fase 1, pruebas e informe de la Fase 1 (se conoce `02646f8`, anterior a anotar la validación en Windows) y cualquier commit posterior del informe.
1. **`estado_actual.md`:**
   - **Tabla:** fila de I-3: Fase 0 y Fase 1 cerradas (con hashes), Fase 2 pendiente de decisión.
   - **Motor / C-04 y C-05:** donde figuren como pendientes, di que están **confirmados ejecutando** (I-3 Fase 1) y **sin vía de producción conocida**, y remite al informe. Edita en su sitio; no apiles notas.
   - **Opciones de la Fase 2** (registrar, sin recomendar): (a) no corregir y conservar las pruebas de caracterización; (b) solo la opción A (la IA compara el paso) para H1 y H2; (c) comprobar antes el fotograma de H1 (el informe lo da por **deducido**: el turno del jugador espera un frame). Añade la anotación de la tabla G del informe: el cierre idempotente por paso cubre F-H3a pero **no F-H4** (en H4 la repetición sale del descuento del índice en `_on_character_died`, no de un segundo cierre), y la opción A solo descarta la continuación antigua en la variante conectada si el paso se guarda en la propia corrutina.
   - **Batería:** donde diga 45 escenas `ia*` como estado actual, 46 con `ia_i3` (61 comprobaciones: V 42, O 19). No toques cifras históricas de informes anteriores.
   - **Pendientes nuevos (registrar, no resolver):**
     - D-03 (`range_rules.json` ilegible → alcance permisivo): fase corta aparte, posible I-4.
     - F-H3b y F-H3c **no reproducidas** (ruta directa `companion_action_completed`, sin emisor fuera de las pruebas); se reabren si aparece un emisor.
     - `combat_action_completed` se emite antes de que conste el cooldown de la habilidad usada.
     - En el clon de Linux, al cargar: `Failed loading resource: res://localization/narrative_scenes.en/es.translation`. **Solo visto en el clon**; en la ejecución de Fernando en Windows no aparece. No lo presentes como defecto del proyecto.
     - **`test_item_integration`:** falla el **Test 6** (equipar un ítem que no está en el inventario no da error), la escena no termina sola (**deducido**: no llama a `get_tree().quit()`) y su resumen imprime conclusiones de texto fijo («FASE 2 VALIDADA») aunque el Test 6 falle. Preexistente y **sin relación con I-3**. Comprueba con `Select-String`/búsqueda en `spike_28.md`, `spike_29.md` y `spike_30.md` si ya constaba; si no está en el Project, dilo y pídeselos a Fernando. Pendiente aparte: ver si equipar sin tener el ítem es un hueco real de `EquipmentManager` o una prueba obsoleta. No lo corrijas.
2. **`docs/integridad_i3_fase1_informe.md`** (solo añadir, sin tocar cifras ni veredictos):
   - cabecera: hash final de los ficheros de la Fase 1;
   - §5, validación de Windows: Fernando ejecutó `ia_i3` en el editor (2026-12-31) y obtuvo `V: 42 OK, 0 fallos | O: 19 OK, 0 fallos` e `IA-I3: 61 OK, 0 fallos`, sin `SCRIPT ERROR`; **los dos avisos esperados se vieron** en Depurador → Errores (`combat_action_completed ignorado: actor 'iai3_e1' no coincide con el enemigo en turno ('iai3_e2')` en `game_loop_system.gd:970` y `Enemy action ignored: wrong phase (PLAYER_TURN_START)` en `game_loop_system.gd:900`);
   - `test_item_integration` en Windows: mismo fallo del Test 6, la escena llega al final y no termina sola; resumen fijo.
3. **`athelia_historial_spikes.md`:** un párrafo «I-3 — Integridad temporal de las continuaciones y los cierres de turno (Fases 0 y 1 cerradas; Fase 2 abierta)», fecha 2026-12-31: qué se investigó, H1–H4 confirmadas ejecutando sin vía de producción conocida, «sin cambios de código ni de datos; solo `test/ia_i3_test.*`», decisión abierta y enlaces a los dos informes. Sin tablas.
4. **`athelia_referencia_sistemas.md`:** en la sección del flujo de turnos / `GameLoopSystem`, **edita en su sitio** el estado: `_turn_step_id` cubre las cinco esperas de `GameLoop`; las esperas de `EnemyAI`, `CompanionAI` y `AIDecisionRunner` no lo capturan; `GameLoop` no valida que el actor que pide sea el que tiene el turno (salvo la fase y el movimiento); el cierre se compara solo por actor; el descuento del índice al morir el siguiente repite al actor anterior. Todo marcado como **confirmado ejecutando, sin vía de producción conocida**, con enlace al informe. No apiles «última actualización».
5. **`athelia_lecciones_tecnicas.md`:** solo las nuevas, en el formato del fichero, **tres como máximo**:
   - una reproducción necesita comprobaciones de **validez** separadas de las de **observación**: sin demostrar el orden, un resultado no prueba nada;
   - en Godot, una corrutina de un nodo con `queue_free()` pendiente **se reanuda** hasta que acaba el fotograma; lo que la corta es el estado del juego (`is_in_combat()`), no la liberación;
   - un resumen de prueba con texto fijo puede decir «validado» con un test en rojo: mirar las líneas `PASS/FAIL`, no el banner.
6. **Comprobaciones:** ningún documento debe seguir presentando C-04/C-05 como «sin reproducir» ni decir que la Fase 1 está «pendiente de aprobación»; la cabecera de `docs/integridad_i3_fase1_spec.md` pasa a «v3 aprobada e implementada (informe: `docs/integridad_i3_fase1_informe.md`)»; sin más cambios en la spec.
7. **Añade al commit** los ficheros sin versionar de la Fase 1 que falten: `docs/integridad_i3_fase1_spec.md`, `docs/integridad_i3_fase1_prompt.md`, este prompt y el informe si está modificado. Mensaje sugerido: `docs: cierre de I-3 Fase 1`.

## Qué entregar

Resumen de lo editado por fichero, hashes anotados (o que esperas a Fernando), qué buscaste sobre `test_item_integration` y su resultado, y cualquier discrepancia con la documentación previa. **Para aquí.**

## Reglas

- No cambies cifras de informes ni líneas base.
- No presentes como hecho lo deducido (el fotograma de H1, el `quit` ausente).
- No abras trabajo nuevo: los pendientes se registran, no se resuelven.
- No decidas por Fernando la Fase 2 ni la corrección de `test_item_integration`.
- No actualices las copias del Project: Fernando las vuelve a subir tras el commit.

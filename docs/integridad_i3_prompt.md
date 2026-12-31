# Prompt — I-3, Fase 0: continuaciones de turno de la IA y comprobación de turno

Trabajas en Athelia (Godot 4.8, GDScript). Esta tarea es **solo de lectura**: no modifiques ningún fichero del repositorio, no ejecutes Godot (tampoco las pruebas existentes: se leen), no crees ni modifiques pruebas, no ejecutes series de combates ni hagas `commit` ni `push`.

## Qué hacer

1. Lee `docs/integridad_i3_spec.md` completa. El alcance está en su §4 y los límites en su §5.
2. Comprueba el estado de partida: `git status`, el commit de `HEAD` y su relación con `origin/main`. Si no tienes consola, léelo de `.git` y dilo; no afirmes que el árbol está limpio sin haberlo comprobado.
3. Responde a los bloques A–G **leyendo el código y los datos reales**. La documentación ha descrito el código de forma incorrecta más de una vez: no te fíes de ella ni de las hipótesis H1–H5 sin comprobarlas.
4. Para cada afirmación indica fichero y línea, y marca como **deducido** lo que no hayas comprobado leyendo.
5. Escribe `docs/integridad_i3_fase0_informe.md` con la estructura del §6 de la spec.

## Precisiones

- Parte de la protección que ya existe: el contador `_turn_step_id` de `GameLoopSystem` (M-2R). Di exactamente qué esperas cubre y cuáles no, y no presentes como hueco lo que ya está cubierto.
- En el bloque A incluye **todas** las esperas del flujo de combate, no solo las de `GameLoop` y las de la IA: `PlayerCombatController`, `CombatSystem`, `combat_production_scene.gd` y la presentación de la arena también.
- En el bloque B comprueba si los ids de actor se repiten entre combates (enemigos y compañera), **y** si `_turn_step_id` se reinicia o solo sube entre combates. Un id repetido es condición necesaria de H1, no suficiente: comprueba también si la IA antigua sigue viva y conectada, y contra qué actor se valida su petición.
- Distingue identidad de actor, de paso de turno y de combate; no des por hecho que el contador de paso sirve para las tres.
- Sigue cada continuación obsoleta hasta su final (despertar, decisión, petición, recepción en `GameLoop`, validación en `CombatSystem`, ejecución, cierre) y di en qué paso se para y si llega a causar costes, efectos o cambios de índice. Una señal o una petición no demuestran una ejecución.
- En C-05 distingue las tres formas de cierre duplicado (misma llamada dos veces, dos rutas de señal, señal antigua tras empezar otro turno).
- En el bloque C separa siempre lo **legítimo** de lo obsoleto: que `_movement_step()` devuelva `true` por «no es mi turno» no es un fallo por sí mismo.
- Distingue en cada conclusión «el código lo permite» de «una partida real o el simulador lo produce». Ninguna hipótesis se da por reproducida sin haberla visto.
- En el bloque E, para la corrección 3 de I-2, lista las pruebas que pedirían una acción fuera de turno, con fichero y línea, y clasifícalas (IA fuera de turno deliberada, actores sin ciclo de turnos, llamada directa a `CombatSystem`, señal o callback que no es una continuación real).
- En el bloque F diseña las reproducciones, sin escribirlas ni ejecutarlas, de modo que cada una pueda hacerse **solo con pruebas nuevas** y sin tocar `core/`. Incluye el caso «combate antiguo → combate nuevo con ids repetidos» y la lista de datos que cada reproducción debe registrar (combate, actor, paso, llamadas a `execute_combat_action`, acciones completadas, costes, índice antes y después).
- No recomiendes una opción del bloque G: descríbelas con su coste.
- No mezcles D-03 ni el planificador. Si encuentras otro defecto, anótalo en una lista aparte al final, sin investigarlo.
- Si una prueba existente contradice lo que lees, para e infórmalo.

## Qué entregar

El informe `docs/integridad_i3_fase0_informe.md` y un resumen de cinco líneas en la respuesta, con la conclusión general, el veredicto de H1–H5 y si hay una vía de producción. **Para aquí.**

# Spike 27d — Detalle completo, Entrenar y cierre de la ventana de habilidades

Eres el asistente de Fernando en Athelia (Godot 4.7.2, GDScript). Este chat implementa la **fase 27d**, la última del Spike 27 (ventana de habilidades). Responde en español y sigue las instrucciones del proyecto.

## Lectura previa (por este orden)
1. `00_indice.md`, `athelia_ui_architecture.md`, `README.md`.
2. `docs/habilidades_ventana_spec.md` (spec vigente; manda sobre otros documentos).
3. `docs/habilidades_27c_informe.md`: §4 (API y contratos de la rejilla) y §7 (pendientes).
4. `docs/habilidades_27b2_informe.md` (guardado de compañeros) y `docs/habilidades_27b_informe.md` (materialización y receta de extensibilidad).
5. `habilidades_27a_informe.md` §6 y §7 (progresión, Entrenar, `_is_challenge_valid`).

Si falta algún fichero del proyecto, dilo y pídeselo a Fernando.

## Estado de partida
- La pantalla es **solo rejilla** (layout C: 3×2 áreas generales, columna «Armas y magia» con «Otras habilidades» debajo, barra inferior de detalle mínimo). El conmutador y la vista Lista se retiraron en la 27c.
- **Consecuencia actual:** no hay botón Entrenar ni Comparar en la pantalla. El modo `LIST` del `SkillTreeViewModel` sigue en el código, latente y cubierto por test.
- Contratos externos que no deben cambiar: `open(entity_id)`, señal `closed`, Esc (los usan `SceneOrchestrator.open_skill_tree` y `PlayerMenuScreen`).
- Valor mostrado = `Characters.get_skill_value()`. No se recalcula.

## Flujo
Fase 0 → maqueta del detalle (esperar elección de Fernando) → plan (esperar OK) → implementar → validar → informe `docs/habilidades_27d_informe.md` → documentación de cierre del spike.

## Fase 0 (solo lectura, con búsquedas en el código real)
1. **Entrenar hoy:** dónde vive (ViewModel, servicio), qué tirada hace, a qué entidad se aplica con el selector de personaje. Confirmar con el código el fallo de `_is_challenge_valid` (compara siempre con el valor del jugador, también al entrenar a Mira). Comprobar si, tras retirar el conmutador, existe algún otro camino para entrenar desde el juego.
2. **Qué del modo LIST sirve y qué sobra:** lo reutilizable para el detalle (probabilidades, pesos de atributos, motivos de «no entrenable») frente a lo que se borra (Comparar, filtros, barras de progreso, claves `SKILL_TREE_VIEW_*` y las exclusivas de la lista). Listar ficheros, funciones y claves con su uso real.
3. **Datos del detalle:** `get_grade_probabilities()`, acceso a `attribute_weights` y claves de nombres de atributos (reutilizar las de la creación de personaje si existen), motivos por los que una habilidad no es entrenable.
4. **`skill_improved(entity, skill, old, new)`:** firma, quién lo emite, si cubre compañeros, y cómo lo engancha ya el ViewModel (`grid_values`, `grid_changed_ids`).
5. **Técnicas y bloqueadas:** qué debe mostrar el detalle de una técnica de combate (sin progresión) y de una habilidad bloqueada.
6. **Tokens de animación** disponibles en `UITokens` para el destello (duraciones, colores).
7. **Receta de extensibilidad** de la 27b: cómo ejecutarla en vivo sin dejar rastro en el repo.

Avisa de inmediato si algo de la documentación no coincide con el código.

## Maqueta del detalle (2-3 variantes)
Parte del layout C de la 27c. El detalle completo (icono, nombre, %, descripción, Éxito/Especial/Crítico, «acelera la mejora de», motivo si no es entrenable, botón Entrenar) necesita más sitio que la barra actual. Propón, por ejemplo: A) barra inferior ampliada, B) panel lateral fijo, C) libre. Datos simulados: descripción larga, tres pesos de atributo, técnica, bloqueada, no entrenable con motivo, 0 %, 100 %, nombres largos en inglés, Mira seleccionada. Muéstralo a 1152×648 y 1680×1050. La rejilla de las seis áreas debe seguir sin scroll al mínimo. Incluye en la maqueta la altura del bloque «Armas y magia» cuando «Otras habilidades» está vacío (pendiente de la 27c).

## Alcance
1. **Detalle completo** según la maqueta elegida. Probabilidades de `get_grade_probabilities()`; sin recalcular. Texto «Acelera la mejora de» como en la creación de personaje. Técnicas: etiqueta y descripción, sin Entrenar.
2. **Entrenar:** vuelve con las reglas actuales (gratuito e ilimitado). Corregir `_is_challenge_valid` para que compare con el valor de la entidad seleccionada. Funciona con 0 % sin errores. Tras entrenar, la rejilla y el detalle se refrescan por `skill_improved`.
3. **Destello breve** en la celda cuando sube una habilidad de la entidad mostrada, escuchando `EventBus.skill_improved`. No parpadea al abrir ni al cambiar de idioma. Limpia el tween si la celda se libera.
4. **Retirar la lista antigua:** modo `LIST`, Comparar, filtros, barras de progreso y claves sin uso (`SKILL_TREE_VIEW_*` y las exclusivas de la lista). Comparar y filtros quedan aplazados según la spec: confírmalo con Fernando en el plan antes de borrar.
5. **Tests:** ampliar `test_skill_grid_viewmodel` (datos del detalle, entrenar a un compañero, ids con cambio) y mantener `test_skill_catalog_integrity`.
6. **Prueba de extensibilidad en vivo:** una habilidad general de prueba con su `.tres`, sus claves y su línea en el JSON aparece en el área; otra sin área aparece en «Otras habilidades». Devuelve el repo a su estado anterior y di qué ficheros tocaste.
7. **Documentación de cierre del spike** (ver más abajo).

## Fuera de alcance
Coste o límite de entrenamiento; Comparar y filtros (se retiran); reglas de progresión o de creación; progresión narrativa; arte final de iconos (el campo `icon` del JSON ya existe); siglas repetidas; subcategoría de las 4 generales reutilizadas; `chest_01` sin salida; `Buscar −85`; reserva de compañeros que salen del grupo y estado de compañero sin guardar; spike de profesiones; subir `SAVE_VERSION`. Si algo de esto resulta necesario, avisa antes de implementar.

## Reglas
- MVVM: la View no toca sistemas core; razón nueva de `changed` implica su caso en la View en el mismo cambio.
- Sin `Color(...)` ni tamaños sueltos; tokens de `UITokens`. Todo texto con `tr()` y clave en `skill_tree.csv`. Cambio de idioma en caliente.
- Si hay que tocar core, avisa antes y mantén el cambio mínimo. Si lo tocas, pasa el banco de combate (`--scenario=all --n=50 --seed-base=1000`) y compáralo con el de la 27b-2.
- Parches «buscar → sustituir» con ancla única; ficheros nuevos antes que los parches que los usan. Fernando trabaja en Windows/PowerShell.

## Validación (indicar prueba manual y qué debe verse en Output y en Depurador → Errores)
- Abrir desde el menú del jugador y desde `SceneOrchestrator`; cerrar con Esc y con el botón.
- Seleccionar con ratón y teclado; el detalle coincide con la celda.
- Entrenar al jugador y a Mira: el umbral usa el valor de la entidad entrenada; destello; % actualizado en rejilla y detalle.
- Entrenar una habilidad a 0 %.
- Guardar, cargar y volver a abrir: los valores coinciden (idempotente).
- 1152×648 y 1680×1050; cambio de idioma en caliente.
- Tests: todos en verde. Sin avisos nuevos.
- Criterios de aceptación de la spec §9, uno por uno, con el resultado de cada uno.

## Informe de cierre `docs/habilidades_27d_informe.md`
Mismo formato que el de la 27c: resultado, Fase 0, ficheros, API y contratos, validación (con la tabla de criterios §9), decisiones de Fernando, pendientes.

## Documentación de cierre del Spike 27
Entrega parches «buscar → sustituir» sin hacer crecer los documentos:
- `athelia_historial_spikes.md`: un párrafo para el Spike 27 con enlace a los informes.
- `athelia_ui_architecture.md`: editar en su sitio la fila de SkillTree con la API final (partir de 27c §4); sin apilar «Última actualización anterior».
- `athelia_referencia_sistemas.md`: estado actual de materialización, guardado de compañeros y receta de extensibilidad, editado en su sitio.
- `athelia_lecciones_tecnicas.md`: solo lecciones nuevas, por ejemplo que una clave opcional en el guardado no exige subir `SAVE_VERSION` y que su restauración debe fusionar y filtrar ids fuera del catálogo.
- `estado_actual.md`: tabla y pendientes (los de «Fuera de alcance» que sigan abiertos, más el spike de profesiones).
- Recordar a Fernando copiar a `docs/` del repo la spec y los prompts, que hasta ahora solo viven en el proyecto.

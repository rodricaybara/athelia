# Prompt para el agente — I-2, Fase 0

Trabajas en Athelia (Godot 4.8, GDScript). Lee primero `docs/integridad_i2_spec.md` (versión 2) y, como contexto, `docs/integridad_i1_informe.md`, `docs/integridad_i1_fase0_informe.md` y `docs/estado_actual.md`.

## Qué autoriza este prompt

**Solo la Fase 0 de la spec (§3): una auditoría de lectura.** Autorizada por Fernando y ChatGPT (2026-12-29). Puedes leer y buscar en el código, los datos y las pruebas, y ejecutar comandos de **solo lectura** (`git status`, `git log`, `grep`, listados).

**No está autorizado:** modificar o crear ficheros (código, datos, pruebas o documentación); crear commits o hacer `push`; ejecutar Godot, la batería de pruebas o series de combates; escribir la prueba de reproducción (solo se diseña); reproducir condiciones de temporización.

## Qué hacer

Comprueba el código real: ni la spec ni la auditoría de Codex son fuente de verdad (esta última es una lectura estática y las referencias de línea pueden haber cambiado). Contesta los **nueve puntos de §3** en ese orden. Presta especial atención a:

- **Tres bloques de condiciones del actor, sin confundirlos:** estado (existe, registrado, PV, caído o incapacitado, huido), pertenencia al combate (`participants`, grupo) y autorización para actuar (fase y turno). Qué comprueba cada punto de entrada de cada bloque, en qué capa (`GameLoop` o `CombatSystem`) y en qué orden.
- **Recorridos independientes:** petición de acción, petición de movimiento (no se presupone que pase por `CombatSystem`) y uso de objetos (categoría propia). Para cada uno, dónde se comprueba la identidad del actor y dónde su estado.
- **Identidad frente a pertenencia:** distingue el rechazo de un identificador vacío o no registrado del de un actor registrado pero fuera del combate; no son el mismo problema.
- **Cuando una petición se rechaza:** indica si se emite un evento de fallo (cuál y con qué motivo), si se consume el turno y si hay efectos laterales. No basta con decir «no se ejecuta».
- **Estados de vida:** distingue PV a cero, PV negativos (si existen), caído o incapacitado y huido; descubre cómo los representa el código.
- **Qué ocurre con un actor no apto**, caso por caso, y distinguiendo **ataques**, **acciones `SELF`**, **movimiento** y **objetos**: recursos cobrados, eventos, efectos laterales.
- **Vías reales**: efectos que puedan matar al actor al empezar su turno, huida a mitad de turno, interfaz, IA, simulador, órdenes. Solo lectura de código.
- **Excepciones legítimas**: acciones que un actor sin vida o huido deba poder ejecutar por diseño (p. ej. recuperación de caídos de M-2R).
- **Delimitación con C-04 y C-05**: averigua si existe una comprobación **síncrona** de turno y si es general o depende del tipo de acción (también para acciones `SELF`); no analices ni reproduzcas continuaciones asíncronas ni el índice de turno.

## Qué entregar

Un resumen por punto en tu respuesta (**sin escribir ficheros**), con:
- lo que **no coincide** con la spec, con la auditoría de Codex o con los informes de I-1;
- qué es **observado en el código** y qué es **deducido**;
- una **conclusión clara**: (a) defecto alcanzable desde el juego o la simulación, (b) validación incompleta pero inalcanzable, o (c) comportamiento intencionado; con la corrección mínima que propondrías, **sin implementarla**, y si tocaría `core/`;
- lo que queda pendiente de comprobar en Windows o en partida y, si procede, una petición expresa a Fernando.

**Para aquí.** No empieces ninguna corrección.

## Reglas

- Distingue «comprobado por lectura» de «pendiente de ejecutar».
- No presentes como observación directa lo deducido.
- No amplíes la fase a otros hallazgos de la auditoría (C-01 a C-05, D-01 a D-03).

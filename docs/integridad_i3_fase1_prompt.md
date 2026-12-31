# Prompt — I-3, Fase 1: reproducciones de continuaciones y cierres de turno

Trabajas en Athelia (Godot 4.8, GDScript). Esta fase **solo crea pruebas**: no modifiques `core/`, `ui/`, `data/` ni `scenes/`, no corrijas nada aunque una reproducción muestre un defecto, no ejecutes series de combates y no hagas `push`.

## Qué hacer

1. Lee `docs/integridad_i3_fase1_spec.md` completa y, para el contexto, `docs/integridad_i3_fase0_informe.md` (§2 B–D, §6 F y G).
2. Haz las **comprobaciones previas** del §6 de la spec: estado inicial real (no basta con leer `.git`; si no puedes obtener `git status`, declara la limitación y no empieces sin certeza suficiente) y relectura de los puntos citados. **Si algo no coincide con el informe de la Fase 0, para e informa antes de escribir.**
3. Crea `test/ia_i3_test.gd` y `ia_i3_test.tscn` con los casos del §5 de la spec. Sigue la técnica de `iam2r_continuations_test`: esperas reales, orden forzado por la prueba y no por el reloj, y una comprobación de validez (V) por caso.
4. Ejecuta la prueba en Linux: una vez, con retardos aleatorios 20 veces y con `--fixed-fps 500` 3 veces, repitiendo la escena completa y registrando V y O por separado en cada ejecución. Después la batería de 45 escenas `ia*` (con la nueva, 46), las tres de integridad y los spikes 28 y 29.
5. Escribe `docs/integridad_i3_fase1_informe.md` con la estructura del §9 de la spec.
6. Un solo commit con los ficheros de `test/` y `docs/`, **sin `push`**. En el informe, el inventario completo (rastreados, nuevos sin seguimiento y cero fuera de `test/` y `docs/`); `git diff --stat` por sí solo no cubre los ficheros nuevos.

## Precisiones

- **Quedan fuera F-H3b y F-H3c** (la ruta directa `companion_action_completed`, sin emisor en el juego). No las escribas. Anótalas en el informe como no reproducidas, con el motivo.
- Los casos con resultado esperado **leído** afirman ese resultado en O, con el comentario «CARACTERIZACIÓN». **Si lo observado lo contradice, para**: no reescribas la expectativa para que pase; deja el caso sin esa afirmación, informa de lo observado y sigue con los demás.
- **F-H1b, caso 2:** el resultado esperado es deducido. No afirmes nada en O: solo registra y di en el informe qué se observó.
- **F-H4:** V debe demostrar que E2 muere después del cierre de E1 y antes de que E2 reciba turno (spec §5.1), también en la variante con compañeros.
- **F-H3a:** el segundo cierre debe llegar con E1 aún como `_current_acting_entity` y antes de que E2 se active; si no, falla V (spec §5.4).
- **F-H1b (2):** V debe demostrar que `queue_free()` está solicitado, el nodo aún no liberado y la continuación ya reanudada; si Godot no permite fijar ese orden de forma determinista, documenta la limitación y no lo presentes como reproducción válida (spec §5.5).
- **F-H2:** sin movimiento para E1 y registra el camino de decisión ejercitado (spec §5.2).
- **F-H1a, variante conectada:** distingue las tres continuaciones fijando el retardo antes de crear cada espera; si no puedes atribuir de forma fiable sin tocar producción, registra la limitación (spec §5.3).
- Una comprobación V que falla significa que la reproducción no era válida: arréglala en la prueba, no relajes la comprobación.
- En las pruebas puedes leer miembros privados con `get()` (índices, contadores). No accedas a ellos desde `core/`, ni los modifiques.
- Registra en cada caso lo fijado en el §3 de la spec, incluida la **secuencia real de actores** y si el actor que pide coincide con `_current_acting_entity`.
- No declares `class_name` salvo que sea imprescindible; si lo haces, dilo para abrir el editor una vez.
- Si una prueba existente contradice lo que lees, o una reproducción te lleva a pensar que hay que tocar `core/`, para e infórmalo.
- Otros defectos que veas, en una lista aparte, sin investigarlos.

## Qué entregar

El informe `docs/integridad_i3_fase1_informe.md` y un resumen de cinco líneas en la respuesta, con el veredicto de H1–H5 **observado**, qué dijo F-H1b (2), si algún esperado fue contradicho y los resultados de Linux. **Para aquí.**

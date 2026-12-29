# Athelia — I-2: validación del actor en la ejecución de acciones (especificación)

Fecha: 2026-12-29. Estado: **versión 2, con los cinco ajustes de la revisión de ChatGPT (tres bloques de condiciones del actor, estados de vida, dos recorridos separados, objetos, turno síncrono frente a asíncrono). Pendiente de revisión final y de autorización; tras la aprobación solo se autoriza la Fase 0 (§3), de solo lectura.** Origen: pendiente registrado al cerrar I-1 («el núcleo no comprueba la vida ni la huida del actor al ejecutar») y recomendación de ChatGPT de auditarlo aparte, sin mezclarlo con el planificador. Parte de `docs/integridad_i1_informe.md` y `docs/integridad_i1_fase0_informe.md`.

## 1. Qué es y qué no es

**Hipótesis a comprobar:** al ejecutar una acción de combate, `CombatSystem` no comprueba que **el actor** esté en condiciones de actuar: que tenga vida, no haya huido, siga en el combate y sea quien tiene el turno. I-1 cerró la validación del **objetivo** (bando); esta fase mira la del **actor**.

**Tres bloques de condiciones, que no se confunden:** (1) **estado del actor**: existe, está registrado, tiene PV, está caído o incapacitado, ha huido; (2) **pertenencia al combate**: está en `participants`, es miembro del grupo, sigue siendo una entidad activa; (3) **autorización para actuar**: fase correcta y le corresponde actuar ahora. Un actor puede estar vivo y en el combate sin tener el turno, o pertenecer al grupo sin estar entre los participantes actuales. El objetivo de la fase no es que el núcleo rechace a cualquier actor que parezca inactivo, sino averiguar **qué significa «actor autorizado para actuar» en Athelia** y si ese contrato está protegido en todas las vías.

Se distinguen, sin asumir ninguno: (a) defecto alcanzable desde el juego o la simulación; (b) validación incompleta pero inalcanzable porque todas las vías ya filtran al actor; (c) comportamiento intencionado que la auditoría no tuvo en cuenta (por ejemplo, acciones que un actor caído sí puede ejecutar por diseño).

**Fuera de esta fase (condición estricta):**
- cualquier corrección o cambio de código, datos o pruebas;
- el planificador, la IA, el movimiento, el equilibrio y los demás hallazgos de la auditoría de Codex (C-01, C-02, C-03, D-01 a D-03);
- **C-04 y C-05** (continuaciones asíncronas con otro combate y corrección del índice de turno): se tratan en su propia fase con reproducción temporal controlada. Aquí solo se **inventaría** qué comprobaciones de actor y de turno existen; no se reproducen condiciones de temporización.

## 2. Contexto ya conocido

- `GameLoop._on_combat_action_requested` (≈ línea 877) valida la fase, no que el actor sea el del turno (según Codex y la Fase 0 de I-1; a verificar).
- En `CombatSystem._on_execute_combat_action` el orden hoy es: aturdimiento, desarme, objetivo y bando (I-1), arma, alcance, `Skills.request_use`. Ninguno mira la vida ni la huida del actor.
- La Fase 0 de I-1 notó que un actor aturdido o desarmado puede perder el turno antes de validar el objetivo.
- Referencias a verificar, no a dar por ciertas: `core/combat/combat_system.gd` (≈ 266 en adelante), `core/game_loop_system.gd` (≈ 877, 968, 1060).

## 3. Fase 0 (solo lectura; parada y revisión)

Comprobar el código real, no esta spec ni el informe de Codex. Resultado en la respuesta, sin escribir ficheros ni ejecutar pruebas o series:

1. Commit de partida, árbol limpio, historial local igual a `origin`.
2. **Inventario de puntos de entrada**, en **recorridos independientes** (no se presupone que el movimiento pase por `CombatSystem`): (i) petición de acción → `GameLoop` → `CombatSystem` (ataques y acciones `SELF`: huir, defender, etc.); (ii) petición de movimiento → su controlador → validación y aplicación; (iii) **uso de objetos en combate**, como categoría propia (no se presupone que comparta recorrido, validación o consumo con una habilidad). Para cada uno: qué comprueba sobre el actor, agrupado en los tres bloques de §1 (estado, pertenencia, autorización), `request_id` y orden, y **dónde** se comprueba la identidad y **dónde** el estado.
3. **Qué ocurre hoy con un actor no apto**, caso por caso y por separado: PV exactamente a cero, PV negativos (si el sistema los permite), caído o incapacitado, huido, fuera de `participants`, miembro del grupo fuera de `participants`, que no es el del turno, identificador vacío o no registrado. **No se asume que sean equivalentes:** la auditoría descubre cómo representa el código «caído», «incapacitado» y «huido», y si el actor y el objetivo reciben el mismo trato. Para cada uno: si la acción se ejecuta, qué recursos se cobran (estamina, foco, cooldown, buffs), qué eventos se emiten y si hay efectos laterales (progresión de habilidad, moral, registro en el log, cooldown de la IA). Distingue **ataques**, **acciones `SELF`**, **movimiento** y **objetos**. **Turno:** averigua si existe una comprobación **síncrona** de turno y dónde se aplica, y si es general o depende del tipo de acción; **no** analices qué ocurre cuando el turno cambia durante una espera asíncrona (eso es C-04/C-05).
4. **Vías reales de llegada:** qué puede producir una petición de un actor no apto: botones y atajos de la interfaz (¿se desactivan?), la IA y los compañeros, el simulador, efectos que pueden matar al actor al empezar su turno (por ejemplo sangrado o daño por estado) antes de que decida, daño reflejado o respuestas, huida a mitad de turno y órdenes. Para cada una: si el actor ya está filtrado antes de llegar al núcleo. Solo lectura de código; **no se reproducen condiciones de temporización** (eso es C-04/C-05).
5. **Responsabilidad de cada capa:** qué comprueba `GameLoop` sobre el actor y qué se delega en `CombatSystem`; si hay duplicación o hueco entre ambas, y si algún comentario o documento describe la responsabilidad de forma distinta al código.
6. **Excepciones legítimas:** si alguna acción debe poder ejecutarla un actor sin vida o huido por diseño (reacciones, efectos al morir, recuperación de caídos de M-2R), y qué rompería endurecer la comprobación. Qué se entiende en el código por «caído», «incapacitado» y «huido» y si esos estados se tratan igual para el actor que para el objetivo.
7. **Cobertura actual:** qué pruebas comprueban rechazo por actor no apto (por ejemplo `iam2r_fall`, `ia4*`, `iam2b_combat`, `ia_i1`) y cuáles asumen lo contrario (por ejemplo que un actor sin vida pueda ejecutar).
8. **Plan de prueba de reproducción, sin escribirlo ni ejecutarlo:** casos con su resultado esperado según lo que el código declara hoy, con condiciones aisladas (objetivo legal y a tiro, para que ningún rechazo se deba a otra causa).
9. **Conclusión clara:** (a), (b) o (c) de §1, con lo observado y lo deducido separados; qué corrección mínima y en qué ficheros se propondría, **sin implementarla**; si tocaría `core/` (cualquier corrección sería otra fase con su spec); y qué parte queda para C-04/C-05.

**Entrega:** resumen por punto, qué no coincide con esta spec, con la auditoría de Codex o con los informes de I-1, y si hay motivo para no seguir. **Parada.**

## 4. Casos para la prueba de reproducción (diseño, sin ejecutar)

La tabla describe **qué hay que investigar**; **no fija como contrato** que todos los casos deban rechazarse. La Fase 0 documenta primero el comportamiento actual y las excepciones legítimas.

| Caso | Qué queremos averiguar |
|---|---|
| Actor vivo, en turno, contra un adversario legal | Control positivo: se ejecuta |
| Actor con 0 PV intenta atacar | Si se rechaza y antes o después de consumir recursos |
| Actor huido intenta atacar | Igual |
| Actor que no es el del turno intenta atacar (llamada directa y controlada) | Si hay comprobación síncrona de turno |
| Actor vivo que no tiene el turno solicita una acción `SELF` | Si el control de turno es general o depende del tipo de acción |
| Actor registrado, vivo y fuera de `participants` | Si el núcleo lo admite |
| Actor miembro del grupo pero fuera de `participants` | Si se trata distinto |
| Actor sin vida intenta defender, huir u otra acción `SELF` | Si hay validación del actor en acciones `SELF` |
| Actor sin vida intenta mover | Si el movimiento comprueba la vida |
| Actor huido intenta mover | Si el movimiento comprueba la huida |
| Actor con 0 PV intenta usar un objeto | Si la vía de objetos tiene validación propia |

**Fuera de I-2:** un actor que deja de ser el del turno durante una continuación asíncrona (C-04/C-05). La Fase 0 ajusta esta tabla a lo que encuentre. **No se implementa en esta fase.**

## 5. Criterios para decidir después

- Si es (a): fase de corrección con spec propia, pruebas primero (en rojo antes del cambio) y comprobación de identidad de las series, como en I-1.
- Si es (b): se registra como endurecimiento de bajo riesgo y se decide su prioridad.
- Si es (c): se documenta el contrato y se añade la prueba que lo protege.
- La parte temporal se deriva a la fase de C-04/C-05.

## 6. Riesgos

| # | Riesgo | Mitigación |
|---|---|---|
| R1 | Endurecer la comprobación del actor rompe una acción legítima (recuperación de caídos, reacciones) | Fase 0 punto 6; no se corrige sin contrato claro |
| R2 | Se da por real un defecto solo visto por lectura | La conclusión distingue (a), (b) y (c); se exige la traza desde las vías reales |
| R3 | La fase se llena con hallazgos temporales | Fuera de alcance (§1): C-04 y C-05 aparte |
| R4 | Se toca `core/` sin spec | Prohibido: la corrección es una fase aparte |
| R5 | Una comprobación del actor cambia el orden con aturdimiento o desarme | La Fase 0 documenta el orden actual; cualquier cambio se decide en la spec de corrección |

## 7. Decisiones propuestas (Fernando puede vetarlas)

| # | Decisión |
|---|---|
| D1 | La fase se llama **I-2** (integridad del actor), a continuación de I-1 |
| D2 | La Fase 0 es de solo lectura: no se ejecuta ninguna prueba ni serie |
| D3 | La corrección, si procede, es una fase aparte con su propia spec |
| D4 | C-04 y C-05 quedan para una fase posterior propia, con reproducción temporal controlada |
| D5 | El `push` lo hace Fernando |
| D6 | Tras la Fase 0 el agente **para** |

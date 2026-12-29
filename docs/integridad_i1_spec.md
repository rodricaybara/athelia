# Athelia — I-1: validación de objetivos y bando en la ejecución de acciones (especificación)

Fecha: 2026-12-29. Estado: **versión 2, aprobada por ChatGPT (con dos precisiones, ya incorporadas: §3.3 y §3.6) y pendiente del visto bueno de Fernando. Autorizada exclusivamente la Fase 0 (§3), de solo lectura; pruebas, cambios de código y correcciones no están autorizados.** Origen: hallazgo B-01 de la auditoría estática de Codex (`bcf77e9`, 2026-12-29) y su revisión por ChatGPT. Esa auditoría es previa a la validación en partida de arco, Huir y Lanzar piedra de M-2D.4; no los contempla.

## 1. Qué es y qué no es

**La hipótesis a comprobar (B-01):** la última barrera de ejecución de una acción dirigida (`_is_valid_target()` y la resolución de `SINGLE_ENEMY`) comprobaría que el objetivo existe, está vivo, no ha huido y pertenece al combate, pero **no que sea adversario del actor**. La IA no lo sufre porque sus candidatas salen de `_get_opponents()`. La pregunta es si una **petición directa** contra un aliado o contra uno mismo se ejecutaría, y si hay una vía normal desde el juego para llegar ahí.

Se distingue explícitamente: (a) defecto de ejecución alcanzable desde el juego; (b) validación incompleta pero inalcanzable desde la interfaz y la IA; (c) excepción de diseño que la auditoría no tuvo en cuenta (habilidades ofensivas que admitan aliados, daño propio intencionado, etc.). **No se asume ninguno.**

**Fuera de esta fase (condición estricta):**
- cualquier corrección o cambio de código, datos o pruebas;
- los demás hallazgos de la auditoría (C-01 a C-05, D-01 a D-03), que se tratan en fases propias; en particular la identidad de actor y turno en las continuaciones (C-04, C-05);
- IA, planificador, equilibrio, movimiento, `enforced_for`.

## 2. Contexto ya conocido

- La selección de candidatas de la IA usa `_get_opponents()`.
- Pendiente de M-2D: `no_targets` ambiguo y el Barrido (`max_targets: 2`, sin comprobación de adyacencia): ambos tocan la resolución de objetivos y se mencionan solo si la Fase 0 los encuentra relacionados.
- Referencias de Codex (a verificar, no a dar por ciertas): `core/combat/combat_system.gd` (≈ 321, 839, 1147, 1958) y `core/game_loop_system.gd` (≈ 877).

## 3. Fase 0 (solo lectura; parada y revisión)

Comprobar el código real, no esta spec ni el informe de Codex. Resultado en la respuesta, sin escribir ficheros ni ejecutar series:

1. Commit de partida, árbol limpio, historial local igual a `origin`.
2. **Inventario de tipos de objetivo** (`SINGLE_ENEMY`, `AREA`, los aliados, el propio actor, etc.): qué significa cada uno, qué habilidades y acciones de combate los usan (ofensivas, de apoyo, de recuperación, defensivas, objetos), y qué reglas de bando aplica cada uno hoy.
3. **Traza completa de una acción `SINGLE_ENEMY`** desde que se pide (interfaz, IA, simulador, órdenes) hasta que se aplica el daño: qué función valida qué, en qué orden y qué ocurre si el objetivo es un aliado o el propio actor. **Recursos por separado:** para estamina, foco, consumibles y cooldowns, en qué punto se consume o se activa cada uno y qué pasa con cada uno si el objetivo se rechaza (no basta con decir «antes» o «después»). Indica si es posible llegar a aplicar daño a un aliado o a uno mismo con las comprobaciones actuales.
4. **Excepciones legítimas:** si hay acciones ofensivas que admitan aliados u objetivo propio por diseño, o que dependan de un flag o de un tipo de objetivo distinto; si el contrato de `_is_valid_target()` se usa también para objetivos de apoyo, y qué rompería endurecerlo.
5. **Vías de entrada reales:** qué puede llevar a esa petición en el juego real: selección de objetivo de la interfaz del combate (¿puede el jugador marcar a un aliado con una acción ofensiva?), `Combat.request_*` públicas, la IA, el simulador, órdenes y atajos de depuración (F3). Para cada una: si filtra ya el bando antes de llegar al núcleo.
6. **Resolución de área y objetivos secundarios** (Barrido, Lanzar piedra y demás acciones de área): distingue si la acción (a) **valida el objetivo seleccionado**, (b) **construye después una lista independiente de objetivos afectados** y (c) **vuelve a comprobar el bando de cada impacto** antes de aplicar el efecto. Puede haber una validación correcta en `SINGLE_ENEMY` y otra distinta en los impactos secundarios; indica si alguno puede incluir aliados o al propio actor.
7. **Cobertura actual:** qué pruebas existentes comprueban rechazo por bando o por objetivo propio (por ejemplo `iam1c`, `iam2c_a2`, `iam2d3`, `iam2d4`) y cuáles asumen lo contrario.
8. **Plan de prueba de reproducción, sin ejecutarlo ni escribirlo:** casos de §4 con su resultado esperado según lo que el código declara hoy.
9. **Conclusión clara:** (a), (b) o (c) de §1, con lo observado y lo deducido separados; qué corrección mínima y en qué ficheros se propondría, **sin implementarla**; y si tocaría `core/` (se espera que sí, por lo que cualquier corrección sería una fase aparte con su propia spec).

**Entrega:** resumen por punto, qué no coincide con la auditoría de Codex o con esta spec, y si hay motivo para no seguir. **Parada.**

## 4. Casos para la prueba de reproducción (diseño, sin ejecutar)

| Caso | Resultado esperado salvo excepción expresa |
|---|---|
| Protagonista contra un enemigo | permitido |
| Protagonista contra Mira | rechazado antes de consumir recursos |
| Protagonista contra sí mismo | rechazado |
| Mira contra el protagonista | rechazado |
| Enemigo contra otro enemigo | rechazado |
| Acción de apoyo o recuperación sobre un aliado o sobre sí | permitida si su definición lo admite |

La Fase 0 ajusta esta tabla a las excepciones que encuentre. **No se implementa en esta fase.**

## 5. Criterios para decidir después

- Si el hallazgo es (a): fase de corrección con spec propia, pruebas primero, y una comprobación de que ninguna serie cambia (los combates normales no deberían tocar el nuevo rechazo; se confirma con identidad en `runs.jsonl`).
- Si es (b): se registra como endurecimiento de bajo riesgo y se decide su prioridad.
- Si es (c): se documenta el contrato y se añade la prueba que lo protege.

## 6. Riesgos

| # | Riesgo | Mitigación |
|---|---|---|
| R1 | Endurecer la validación rompe acciones legítimas sobre aliados | Fase 0 puntos 2 y 4; no se corrige sin contrato claro |
| R2 | Se da por real un defecto solo visto por lectura | La conclusión distingue (a), (b) y (c); se exige la traza desde las vías reales |
| R3 | La fase se llena con otros hallazgos | Fuera de alcance (§1) |
| R4 | Se toca `core/` sin spec | Prohibido: la corrección es una fase aparte |

## 7. Decisiones propuestas (Fernando puede vetarlas)

| # | Decisión |
|---|---|
| D1 | La fase se llama **I-1** (integridad de ejecución); un spike nuevo, fuera de la serie de movimiento |
| D2 | La Fase 0 es de solo lectura: no se ejecuta ninguna prueba ni serie |
| D3 | La corrección, si procede, es una fase aparte con su propia spec |
| D4 | Los hallazgos C-04 y C-05 (identidad de combate y turno, índice de turno) pasan a una fase posterior propia, con reproducción temporal controlada |
| D5 | El `push` lo hace Fernando |
| D6 | Tras la Fase 0 el agente **para** |

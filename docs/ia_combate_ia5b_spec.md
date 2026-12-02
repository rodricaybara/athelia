# Athelia — IA-5b: equilibrio del escenario (especificación)

**Fecha:** 2026-12-02 · **Base:** `docs/ia_combate_ia5_spec.md`, `docs/ia_combate_ia5a_informe.md` (línea base y absurdos) y `docs/ia_combate_spec_v1_7_1.md` (§11, §12.1, §15)
**Estado:** borrador. Fase 0 pendiente; 8 decisiones por cerrar (sección 3). `AI_VERSION` 0.5.1.

## 1. Objetivo

5a midió que con el equipo actual los enemigos **no amenazan**: armadura 12, 100 % de victorias, 83–87 % de PV finales y 94–99 % de los impactos enemigos en el mínimo de 1. La dificultad real está entre armadura 0 y 3 (bosque: 31,7 % → 96,3 % de victorias). 5b deja un escenario donde los enemigos importan, con rangos objetivo acordados, para que 5c pueda juzgar los pesos de la IA. **No ajusta pesos, perfiles, órdenes, moral ni `coward`** (5c).

Se hace en **dos pasos con medición entre ambos** (una variable por serie):
- **5b-1 — Armadura y daño enemigo** (lo que más pesa): equipo de inicio, valores de los objetos y, solo si hace falta, el suelo del daño.
- **5b-2 — Ritmo del combate:** `combat_regen_per_round`, conversión de cooldown (`int()`), umbral de huida del jugador (`20 + 10 × enemigos`), `threat_thresholds` y fracción de `costly`. Solo con lo que 5b-1 deje en evidencia.

## 2. Punto de partida (verificado en 5a; el resto, hipótesis para la Fase 0)

| Tema | Dato |
|---|---|
| Armadura | `armor_rating` base 0 (`derived_attributes.json`); suma de modificadores `attribute.armor_rating` de los objetos equipados: casco 3, armadura de cuero 5, escudo de madera 4; las botas de cuero dan `attribute.dexterity` +2 (no armadura). Fórmula: `max(1, daño − armadura)` y después los modificadores de estado (`_mitigate_damage`). |
| Equipo de inicio | `data/adventures/telmori.json`: el protagonista **y Mira** empiezan con casco, cuero, botas, escudo y espada ⇒ armadura 12 desde el primer combate. |
| Curva (bosque / guarida alertada / sigilo) | armadura 0: 32 / 31 / 63 % · 1: 51 / 55 / 81 % · 2: 78 / 78 / 95 % · 3: 96 / 96 / 99 % · 4 en adelante ≈ 100 %. PV finales con armadura 2: 21–36 %. |
| Daño enemigo | Bruto medio de un golpe 6,4–7,9; fallan el 44–56 % de sus ataques. Con armadura ≥ 6 casi todo cae al mínimo de 1. |
| Duración | 11–13 rondas con cualquier armadura: la fija la potencia ofensiva del grupo y los PV de los enemigos, no la armadura. |
| Grupo | Mira pega más fuerte que el protagonista (bruto 28 frente a 23). Si el protagonista cae, el grupo pierde siempre. |
| Reductores de daño de los enemigos | Fernando: se añadieron hace mucho para que el jugador sobreviviera. **Sin localizar aún** (hipótesis: buffs `damage_reduction` de `enemy.defend` y datos de los `.tres` de enemigos). |
| Banco | Variantes `armor_0/1/2/3/4/6/12` sustituyen `armor_rating`; sin `--variant` se usa el equipo real. Para recalibrar objetos hay que poder comparar **sin** sustituir la armadura. |

## 3. Decisiones (a cerrar tras la Fase 0; recomendación en la última columna)

| # | Pregunta | Opciones | Recomendación |
|---|---|---|---|
| 1 | Rangos objetivo (decisión 8 de la spec de IA-5) | Propuesta del informe de 5a (§5): victorias 75–95 % con el equipo de inicio y ≥ 99 % con el avanzado; PV finales 20–40 % y 60–75 %; rondas 8–14; derrota > 0 % en la guarida; huidas enemigas 10–40 % | Fernando decide mirando la tabla; es la meta de 5b |
| 2 | Palanca principal (decisión 9) | **A)** Datos: equipo de inicio y valores de armadura de los objetos. **B)** Subir el daño base de los enemigos. **C)** Cambiar el suelo de 1 por un porcentaje (motor) | **A** primero: no toca motor ni contenido de enemigos y se mide con las variantes ya hechas. **C** solo si los pasos enteros resultan demasiado bastos (cada punto vale 18–27 puntos de victorias) |
| 3 | Equipo de inicio | Qué piezas lleva cada uno al empezar (hoy todas) y cuáles se consiguen después (tienda del herrero, botín, recompensas) | Decisión de diseño de Fernando; con armadura 2–3 de inicio el combate queda en el rango propuesto |
| 4 | Valores de los objetos | Casco 3, cuero 5, escudo 4 hoy. Reducirlos o repartir por tramos para que el equipo final no pase de ~6 | Escala 1-2-2 u otra; se simula cada candidata antes de decidir |
| 5 | Reductores de daño enemigos | Localizarlos en la Fase 0 y decidir si se retiran, se dejan o se reducen una vez recalibrada la armadura | Retirar solo lo que ya no haga falta y medirlo en serie propia |
| 6 | Mira y el protagonista | ¿Mira debe tener el mismo equipo que el protagonista y pegar más fuerte? | Medir primero con su equipo; cambiarlo solo si salen absurdos |
| 7 | Alcance de 5b-2 | Hacerlo si tras 5b-1 los rangos de rondas, huida o ritmo no se cumplen | Decidir con los números de 5b-1 |
| 8 | Tamaño de serie y almacenamiento | N = 300 por escenario y configuración (≈ 18 min, ≈ 400 MB); borrar series descartadas | Mantener; limpiar `logs\combat_sim\` entre rondas |

## 4. Diseño

- **Banco:** nuevo argumento o variante «sin sustitución» documentada (el equipo real), para comparar configuraciones de datos de objetos; el resto del banco no cambia. Quitar el acoplamiento del runner con un método privado de `SceneOrchestrator` (proponer un método público que desactive los manejadores de combate) si la Fase 0 lo permite sin riesgo.
- **Datos:** los cambios de armadura se hacen en los `.tres` de objetos y en `telmori.json`; ninguna lógica nueva. Cada candidata se simula con su `run_label` y se compara con la línea base (mismas semillas).
- **Si se elige C:** `_mitigate_damage` pasa a un modelo con mínimo proporcional; se versiona y se avisa del cambio de contrato (`ia0c_test` y `ia2a_test` usan la fórmula).
- **`AI_VERSION`:** 0.6.0 al cerrar 5b si cambian datos que ve la IA (`threat`, `expected_damage`); si solo cambian objetos, se decide con el `config_hash`.
- **Informe:** `docs/ia_combate_ia5b_informe.md` con antes y después y los rangos cumplidos.

## 5. Tareas (orden)

1. Fase 0 (sección 8): localizar reductores de daño, fórmula, fuentes de armadura de Mira y enemigos, y regeneración, huida y amenaza.
2. Maqueta de 2-3 candidatas de equipamiento (números y simulación con el banco).
3. Cerrar decisiones 1-4 con Fernando.
4. Implementar el equilibrio (datos; parches con ancla de una sola línea).
5. Serie de humo (10 combates) y series de 300 por escenario; comparación con la línea base.
6. Informe, docs, `estado_actual.md` y spec de 5c.

## 6. Validación

- Rangos de la decisión 1 cumplidos en las series de 300 de los escenarios reales; sin cuelgues ni errores; `ia5a_test` y el resto de pruebas de IA en verde; si cambia la fórmula, `ia0c_test` e `ia2a_test` actualizados y justificados.
- Un combate real de guarida y uno de emboscada con el juego normal: se leen con el equipo nuevo; Output y Depurador → Errores sin avisos nuevos.
- Partida desde el inicio: el protagonista y Mira empiezan con el equipo decidido.

## 7. Cambios de comportamiento a avisar
Los combates serán más peligrosos (el objetivo de 5b): el protagonista puede caer y los PV finales bajan. Si el equipo de inicio cambia, las partidas guardadas conservan su equipo; el cambio afecta a las nuevas.

## 8. Fuera de alcance
Pesos, escalas de IA, flexibilidad, órdenes, moral, `coward`, diferenciación de perfiles (5c); rediseño de la pantalla de combate; evasión de companions; magia; IA del protagonista en producción; contenido nuevo de enemigos.

## 9. Ficheros y búsquedas para la Fase 0
`data/adventures/telmori.json`, los `.tres` de objetos de `data/items/weapons/`, `data/formulas/derived_attributes.json`, `data/characters/**/*.tres` (enemigos, Mira, jugador), `data/skills/enemy/*.tres`, `core/combat/combat_system.gd` (`_mitigate_damage`, `_get_hit_targets`), `core/ai/ai_scales.gd` y `data/ai/ai_scales.json`, `core/session/adventure_starter.gd`, `test/tools/combat_sim_runner.gd` y `combat_scenarios.json`, `docs/ia_combate_ia5a_informe.md`.

```powershell
Get-ChildItem -Recurse -Filter *.gd | Select-String -CaseSensitive -Pattern 'damage_reduction|_mitigate_damage|armor_rating|MIN_DAMAGE'
Get-ChildItem -Recurse -Filter *.tres | Select-String -CaseSensitive -Pattern 'damage_reduction|armor_rating'
Get-ChildItem -Recurse -Filter *.gd | Select-String -CaseSensitive -Pattern 'combat_regen_per_round|escape_threshold|20 \+ 10|threat_thresholds'
Get-ChildItem -Recurse -Filter *.gd | Select-String -CaseSensitive -Pattern 'disconnect\(|_on_combat_started|_on_combat_ended' -Path core\scenes\*.gd
Get-ChildItem -Recurse data\items -Filter *.tres | Select-String -CaseSensitive -Pattern 'target = "attribute\.'
```

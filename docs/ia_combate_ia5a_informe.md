# Athelia — IA-5a: informe de cierre

**Fecha:** 2026-12-02 · **Estado:** cerrada y validada · **`AI_VERSION`:** 0.5.1 · **Spec:** `docs/ia_combate_ia5_spec.md` · **Contrato:** `docs/ia_combate_spec_v1_7_1.md` §6 (D1) y §12.1

## 1. Qué se hizo

1. **`kill_possible` con información observable** (`CombatSystem._get_apparent_hp_ceiling()`): es verdadero si el mejor golpe posible alcanza el **tope superior del tramo aparente** del objetivo (`badly_hurt` 0,3, `hurt` 0,7, `healthy` 1,0, de `ai_scales.json`) × `health_max`. Los PV máximos se consideran observables; los PV reales ya no se usan para decidir (la resolución del daño sí). Entrada 0.5.1 en `docs/ai_changelog.md`.
2. **Banco de pruebas** (todo en `test/`, nada de producción lo referencia):
   - `SimPlayer` (`test/tools/sim_player.gd`): protagonista automático que pide acciones por `combat_action_requested`, con política en datos (`sim_player_policy.json`: pesado, ligero, fallback `skill.combat.defend`, nunca huye).
   - `CombatSimRunner` (`test/tools/combat_sim_runner.gd/.tscn`): ejecuta N combates con el motor real y `presentation_time_scale = 0`, semillas `1000..1000+N-1` por combate (así las variantes se comparan combate a combate), un `.jsonl` por combate, `runs.jsonl`, `summary.json` y el informe automático.
   - `CombatReport` (`test/tools/combat_report.gd`, `combat_report_cli.gd`): métricas de §12.1 más daño bruto y **aplicado** por perfil (el `damage` del log es la tirada antes de armadura; el aplicado sale de `before.target_health − after.target_health`), tramos, golpes al mínimo, integridad (`event_seq`, `decision_seq`, `error`). Excluye `git_dirty` por defecto y no mezcla `scenario_hash` distintos.
   - Escenarios y variantes en `test/tools/data/combat_scenarios.json`: `wolves_3` y `weak_warriors_3` (sintéticos, control), `forest_ambush`, `lair_alerted`, `lair_stealth` (reales, leen la escena narrativa sin copias); variantes `armor_0`, `1`, `2`, `3`, `4`, `6`, `12` (sustituyen `armor_rating` del protagonista y de Mira).
   - `CombatRunOverrides` (`core/ai/`): único punto de inyección de semillas y etiqueta; por defecto no cambia nada.
3. **Cabecera de telemetría:** `scenario_hash` incluye ahora `profile_id`, encuentro, `mira_order` y `armor_rating`; los estados traen `health`/`health_max`. **Los logs anteriores a 0.5.1 y los nuevos no son comparables por hash.**
4. **`ia5a_test`:** 61 OK · 0 FALLOS; las 14 pruebas de IA en verde.

## 2. Cómo se usa

```powershell
$godot = "<ruta a Godot>"
& $godot --headless --path (Get-Location) res://test/tools/combat_sim_runner.tscn -- --scenario=all --n=300 --label=base_armor_3 --variant=armor_3
# otros argumentos: --scenario=<id> --order=<orden de Mira> --seed-base=1000 --no-report
& $godot --headless --path (Get-Location) --script res://test/tools/combat_report_cli.gd -- --dir="$env:APPDATA\Godot\app_userdata\Athelia_Desa\logs\combat_sim\base_armor_3" --include-dirty
.\test\run_ia_tests.ps1 -Solo ia5a
```

Coste medido: 330 ms por combate sintético y 0,9–1,0 s por combate real; 1.500 combates (5 escenarios × 300) ≈ 18 min y ≈ 400 MB de logs (90–410 KB por combate). Las siete series de la línea base ocupan ≈ 2,8 GB en `logs\combat_sim\`.

## 3. Línea base (orden `attack_weakest`, N = 300 por escenario, mismas semillas)

Victorias · PV finales medios del protagonista. Derrota = protagonista incapacitado; cuando cae, el grupo siempre pierde («cae y el grupo gana» = 0 % en todas las series).

| Armadura | `forest_ambush` | `lair_alerted` | `lair_stealth` |
|---|---|---|---|
| 0 | 31,7 % · 6 % | 30,7 % · 6 % | 62,7 % · 17 % |
| 1 | 51,3 % · 12 % | 54,7 % · 11 % | 81,0 % · 27 % |
| 2 | 78,3 % · 23 % | 78,0 % · 21 % | 94,7 % · 36 % |
| 3 | 96,3 % · 35 % | 96,0 % · 34 % | 99,0 % · 49 % |
| 4 | 100 % · 48 % | 99,7 % · 48 % | 100 % · 61 % |
| 6 | 100 % · 64 % | 100 % · 64 % | 100 % · 73 % |
| 12 (equipo actual) | 100 % · 84 % | 100 % · 83 % | 100 % · 87 % |

`wolves_3` y `weak_warriors_3`: 100 % de victorias con cualquier armadura (PV finales 82–97 %; bajan a 82–88 % con armadura ≤ 2).

Daño aplicado medio de un golpe enemigo (soldado / bestia, bosque): armadura 1: 6,3 / 5,7 · 2: 5,5 / 4,8 · 4: 3,6 / 3,1 · 6: 2,4 / 2,2 · 12: 1,1 / 1,1. Impactos enemigos que se quedan en el mínimo de 1: 0,7 % con armadura 1, 51–55 % con 4, 62–69 % con 6, 94–99 % con 12. Daño bruto medio de un golpe enemigo: 6,4–7,9.

Integridad de las 7 series (10.500 combates): sin huecos de `event_seq` ni `decision_seq`, sin eventos `error`, sin combates cortados.

## 4. Absurdos detectados

1. **Con el equipo actual (armadura 12) los enemigos no amenazan:** 100 % de victorias y 83–87 % de PV finales; el 94–99 % de sus impactos hacen 1. Casco 3 + armadura de cuero 5 + escudo de madera 4 = 12.
2. **La dificultad se decide en el tramo 0–3 de armadura** y cada punto pesa 18–27 puntos de victorias; con valores enteros no hay ajuste fino. A partir de 4 solo cambia la comodidad; la armadura por encima de ~6 casi no aporta.
3. **La duración no depende de la armadura:** 11–13 rondas en los escenarios reales (5–6 en los sintéticos). Depende de la potencia ofensiva del grupo y de los PV de los enemigos.
4. **El golpe pesado del protagonista sale exactamente 2 veces por combate en la guarida y 3 en el bosque** (600 y 900 usos en 300 combates): es el límite de estamina. Igual el de Mira.
5. **Mira defiende y se recupera casi nunca** con armadura ≥ 4 (0–3 usos en 300 combates); solo aparecen con armadura ≤ 2. Confirma el pendiente de IA-3a (estancada en estamina, `defend`/`recover` sin competir).
6. **Mira pega más fuerte que el protagonista** (bruto medio 28 frente a 23; fallos 27 % frente a 24 %).
7. **Los enemigos fallan el 44–56 % de sus ataques** (soldados 44–46 %, bestias ≈ 50 %, bandidos ≈ 55 %), frente al 24–30 % del grupo.
8. **Huida enemiga muy desigual:** `lair_stealth` 73 % de los enemigos huyen, `lair_alerted` 27 %, bosque 4 %, con cualquier armadura ≥ 4. Casi todos son bandidos; los soldados casi no huyen.
9. El cambio de objetivo ronda el 48–56 % entre acciones consecutivas.

## 5. Rangos objetivo propuestos (decisión 8, a cerrar por Fernando)

La propuesta de la spec («victoria 70–90 %», «rondas 6–12») se contrasta con los datos:

| Métrica (escenarios reales) | Propuesta | Por qué |
|---|---|---|
| Victorias con el equipo de inicio | 75–95 % (bosque y guarida alertada en la parte baja; sigilo más alta) | Armadura 2 da 78 / 78 / 95 % |
| PV finales medios con el equipo de inicio | 20–40 % | Armadura 2 da 21–36 % |
| Victorias con equipo avanzado | ≥ 99 % con PV finales 60–75 % | Armadura 6 |
| Rondas | 8–14 | 6–12 no se alcanza con ninguna armadura (11–13); exigiría tocar daño o PV |
| Derrota > 0 % en guarida | sí con equipo de inicio | Se cumple con armadura ≤ 3 |
| Huidas enemigas | 10–40 % de los enemigos del escenario | `lair_stealth` (73 %) sale fuera |
| Acciones | ninguna candidata con 0 % de uso fuera de su perfil | `defend`/`recover` de Mira incumplen hoy |

## 6. Estado de las decisiones

- **8 (rangos):** propuesta en §5, pendiente de Fernando.
- **9 (palanca de equilibrio):** con los datos, A (bajar la armadura de los objetos, solo datos) es el primer paso; C (el suelo de 1 pasa a porcentaje) da ajuste fino y es motor. Fernando prevé recalibrar los objetos de armadura; el equipo de inicio rondaría 2–3 y el final no tiene por qué llegar a 12. Se decide en 5b.
- **11 (orden de ajuste):** sin cambios: escenario antes que IA. Las series con otras órdenes de Mira en `lair_alerted` (decisión 6) **no se han hecho**: pasan a 5c.
- 1–7, 10 y 12: cerradas como recomendó la spec (A).

## 7. Validación

- `ia5a_test` 61 OK · 0 FALLOS; `ia0c`, `ia0d`, `ia1a`, `ia1b`, `ia1c`, `ia2a`, `ia2b`, `ia3a/b/c`, `ia4a/b/c` en verde.
- Dos combates reales con el juego normal (emboscada, 13 rondas; guarida con dos cambios de orden de Mira, 17 rondas): sin huecos de `event_seq` ni `decision_seq`, `combat_end` en la última línea, sin `error`, `health`/`health_max` presentes, `combat_rng_seed` null; Depurador sin errores nuevos de combate.
- Determinismo: la misma semilla da las mismas rondas en dos ejecuciones (humo de 10 y series de 300).
- Sin marcas `TEMPORAL IA-5` en el código.

## 8. Para 5b

- Recalibrar armadura de los objetos o el suelo del daño (decisión 9), sobre las variantes ya medidas.
- Medir antes/después con las mismas semillas: la línea base queda arriba.
- El runner desconecta los manejadores de `SceneOrchestrator` con un `Callable` por nombre de método privado: proponer un método público (p. ej. desactivar los manejadores de combate) para quitar ese acoplamiento.
- Regenerar los informes de armadura 0 y 3 con el informe corregido si se quieren las columnas de daño aplicado.

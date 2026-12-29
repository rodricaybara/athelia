# Athelia — I-1: el núcleo exige que el objetivo sea un adversario (informe de cierre)

Fecha: 2026-12-29. Estado: **cerrada**. Spec: `docs/integridad_i1_fase1_spec.md` (v3). Fase 0: `docs/integridad_i1_fase0_informe.md`.

## 1. Qué cambió

El hallazgo B-01 era una validación incompleta, sin vía normal que la alcanzara: la ejecución no comprobaba el bando del objetivo seleccionado. Ahora, salvo en `SELF`, `CombatSystem` rechaza con `INVALID_TARGET` una petición contra uno mismo o contra el propio bando, antes de cobrar ningún coste propio de la acción. Cambio solo en `core/combat/combat_system.gd` (helpers `_has_side` y `_is_adversary`). Aturdimiento y desarme se siguen evaluando antes.

| Commit | Contenido |
|---|---|
| `4283295` (1a) | Solo pruebas: `ia_i1_test` nueva e `ia0c_test` reconstruido (68 comprobaciones) |
| `d09a263` (1b) | La regla en `core/` |

## 2. Pruebas

| Comprobación | Dónde | Resultado |
|---|---|---|
| Base antes de tocar nada | Linux | 43 escenas, 0 fallos |
| Tras 1a, sin el cambio | Linux y Windows | `ia0c` 68/0; `ia_i1` 36 OK y 52 fallos (casos 2-9 y 12a-12d, los esperados) |
| Tras 1b | Linux y Windows | 44 escenas, 0 fallos, 0 errores de script; `ia_i1` 90/0 |

`ia_i1` suma 88 comprobaciones sin el cambio y 90 con él: sin `_is_adversary`, el caso 12 registra un fallo por cada apartado (4) y sale; con él hace 6, porque añade las dos de preparación («E1 participante» y «E3 fuera de `participants`»).

## 3. Identidad

`4283295` frente a `d09a263`, árboles limpios, mismo Godot 4.8 (Linux), `advance`, semilla 1000, N = 300, muestreo y traza.

| Grupo | Victorias (antes y después) | Combates | Eventos | Diferencias |
|---|---|---|---|---|
| `all` | 1454/1500 | 1500 | 213599 | 0 |
| `chain` | 159/300 | 595 | 112170 | 0 |
| `nopot` | 40/300 | 595 | 93984 | 0 |

- Se comparan `runs.jsonl` y los `combat_*.jsonl` evento a evento, excluyendo `combat_id`, `elapsed_ms`, `log_files`, `git_commit` y `git_ai_path_commit`. `turns.jsonl` y `sampling.jsonl` también salen sin diferencias.
- Control: alterar un campo de `runs.jsonl` da 1 registro distinto; alterar un evento `move` de un `combat_*.jsonl` da 1 evento distinto.
- La base coincide en victorias y rondas medias con `m2d4_prod_advance_*`, que sigue siendo la referencia vigente.
- Ningún log de serie tiene errores de script ni líneas «objetivo no adversario».
- Incidencia: la primera tanda «después» de `all` no arrancó porque el `.gd.uid` de `ia_i1_test` había quedado sin comprometer en esa copia. Se corrigió la copia y se repitió.
- El script de comparación fue temporal y no está en el repo.

## 4. Partida real (Fernando, Windows)

Dos combates con Mira: ataques ligero y pesado, golpe de poder, Barrido y Defender (victoria); disparo rápido, ataque con arco y Lanzar piedra tres veces (derrota por daño enemigo). Sin rechazos ni «objetivo no adversario». Depurador → Errores sin novedades. Clic sobre Mira con un ataque: no la selecciona.

Las tres piedras fallaron la tirada: el daño en área **no se ha visto en partida con la regla nueva**; lo cubre el caso 10 de `ia_i1`.

## 5. Pendiente

- El núcleo no comprueba la vida ni la huida del **actor** al ejecutar (fuera de I-1).
- Una habilidad futura de apoyo a aliados necesitará un `target_type` propio con su contrato.
- Los hallazgos C-01 a C-05 y D-01 a D-03 de la auditoría no se han tratado.

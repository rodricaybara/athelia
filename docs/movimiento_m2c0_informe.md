# M-2C.0 — Informe de auditoría de entorno y árbol final

Fase de solo lectura, previa a M-2C.1a. Spec de referencia: `docs/movimiento_m2c_spec.md` (v3).
Nota: este informe se reconstruyó después de la auditoría a partir de sus cifras y conclusiones; no se escribió en el repositorio durante la fase (la fase no permitía commits).

## 1. Árbol y entorno

- Repositorio `rodricaybara/athelia`, rama `main`, HEAD en la auditoría = `b4e49d8` (M-2R continuaciones). Cadena previa: `9cdd551` (M-2B) → `e50f58a` → `b4e49d8`.
- M-2R presente: `iam2r_stagger`, `iam2r_fall`, `iam2r_arena`, `iam2r_continuations`; `_turn_step_id` en `core/game_loop_system.gd:111`.
- `git status` limpio. No existe `Claude outputs/` (retirada en `e50f58a`).
- Godot 4.8.stable.official.6b1d9928d: importación en 13 s, 0 SCRIPT ERROR.
- Interruptores en datos: `enforced_for: []` y `ai_movement_for: []` (`data/combat/`).

## 2. Pruebas

34 escenas de IA (`ia*_test.tscn`) + 3 de integridad = 37/37 en verde.

| Escena de integridad | Resultado |
|---|---|
| `test_range_integrity` | 10 OK |
| `test_skill_catalog_integrity` | 22 OK + 17 informativas |
| `test_movement_rules` | 5 OK |

Avisos esperados «retenciones de presentación sin soltar»: 2 en `iam2a`, 1 en `iam2a_arena`, 0 en `iam2r_continuations`. `iam2a_arena` pasó 6/6.

## 3. Referencia E0 (policy `none`, sin interruptores)

- `--scenario=all --n=50`: 250 combates, 28.397 eventos (sin `combat_start`), 0 cortes.

| Escenario | Victorias / derrotas (de 50) |
|---|---|
| forest_ambush | 47 / 3 |
| lair_alerted | 46 / 4 |
| lair_stealth | 47 / 3 |
| weak_warriors_3 | 50 / 0 |
| wolves_3 | 50 / 0 |

- `chain_forest_lair --n=60`: 60 cadenas = 117 combates, 17.374 eventos, 25 V / 35 D.
- Comparado con un worktree de `9cdd551` (ignorando `elapsed_ms`, `combat_id`, `version`): 0 diferencias de resultado y 0 combates con eventos distintos.
- Cadena N=300: 131 V = 43,7 % (ES 2,9), 583 combates, 0 cortes.
- El 79 % histórico no se reproduce. En `1d3654b` (IA-5c) n=60 dio 50/60 = 83,3 %, pero con `git_dirty=true`, solo indicativo. Decisión Q8: adoptar 43,7 % como E0 provisional y abandonar el criterio 79 % / 75–90 %.
- Aviso: `git_dirty` solo vigila `core/ai`, `core/combat`, `data/ai`, `data/characters`, `data/skills`. No ve `data/combat`, `data/items`, `test/tools` ni `core/game_loop_system.gd`.

## 4. Semántica de las políticas del simulador

- `none`: ciego al tablero. No es equivalente a `hold`.
- `advance`: se acerca hasta tener objetivo a alcance.
- `hold`: espera deliberadamente (no mueve).
- Serie n=4 × 5 escenarios con `--enforce-range=player --ai-movement=enemy,companion`:
  - `advance`: 18 V / 2 D, 40 movimientos, 20 esperas, 0 rechazos.
  - `hold`: 11 V / 9 D, 0 movimientos, 264 esperas.
  - `none`: **bucle infinito** (170.704 rechazos en 30 s; 720.059 en 2,5 min y 308 MB).
  - Control `none` con enforcement solo a enemy,companion: 19 V / 1 D.
- Causa del bucle (preexistente desde `9cdd551`): `sim_player.gd:105-106` ponía `_attempts = 0` en `PLAYER_ACTION_RESOLVE`; un rechazo vuelve RESOLVE → SELECT (`game_loop_system.gd` ~l.920), así que el contador nunca llegaba a `max_retries`. Corregido en M-2C.1a.

## 5. Héroes y armas (`creation_bank.json`, 10 en la auditoría)

- Alcance 1: warrior, warrior_2h, noble, farmer, fisher (arpón), artist, maker, artist_weak.
- Alcance 8: hunter (arco corto).
- Mixto: herder (light 1, throw_rock 3).
- Alcance 2: ninguno de base; warrior con `enchanted_spear` da 2 (verificado con sonda).
- Alcance 4: herder con `choices.ranged=throw` equipa la jabalina (verificado con sonda).

## 6. Métricas del §5.4

- Viables con eventos actuales: resultados, rondas, primer ataque y quién, `move`, daño por ronda, `reserve`, `SKIPPED`.
- No viables sin muestreo del simulador: turnos sin objetivo alcanzable con su motivo, reserva por distancia frente a «sin acción ofensiva utilizable», invariantes del tablero (los eventos no llevan posiciones).

## 7. Pruebas que fallarían con los interruptores encendidos (por lectura de código)

- Seguras: `iam2a_combat_test` (l.124-125 exige `ai_movement_for` vacío), `iam2b_combat_test` (l.62-63).
- Probables: `iam1c_arena_test` (`_test_g_not_enforced`, l.137), `iam1b_arena_test` (sección F).
- A verificar: `iam1a_combat`, `iam1b_combat`, `ia0c`, `ia3c`, `ia4c`.

## 8. Hallazgos laterales

- `narrative_scenes.csv` solo tiene la cabecera: error `narrative_scenes.*.translation` en cada arranque. Tenía 6 líneas en `0eb430e` y se vació en `a807bee`. Inofensivo, fuera de M-2C.
- `skill.attack.light` no tiene `weapon_skill_id` y acepta cualquier arma.

## 9. Decisiones tomadas tras la auditoría (Q8–Q11 y 5 ajustes)

Confirmadas por Fernando. Adoptar el 43,7 % como E0 provisional; `kite` como política solo de pruebas; M-2C.1a limitado a herramientas; serie de armas con `hold/advance/kite`; combate real y huida sin errores en el depurador confirmados antes de M-2C.1a.

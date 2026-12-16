# Athelia — M-1C: alcance de armas y habilidades (especificación)

Fecha: 2026-12-16. Parte de `docs/movimiento_m1c_fase0.md` (hallazgos A1-D4) y de la decisión **opción C**: M-1C construye, prueba y muestra el alcance, **pero no lo exige en el juego real**. La exigencia se activará en M-2, cuando enemigos y compañeros puedan moverse. Esta especificación no implementa nada.

## 1. Alcance

- **Dentro:** datos de alcance en armas y habilidades; cálculo en el núcleo; validación y filtrado completos pero **desactivados por datos**; interfaz que muestra el alcance como referencia; pruebas; documentación.
- **Fuera:** movimiento de Mira, Piku y enemigos (M-2); línea de visión y cobertura; cualquier cambio de reglas o de resultados; `SimPlayer` (no se toca); `CombatSnapshot`, IA y `scenario_hash`.
- **Criterio central:** con los datos de producción, **el juego se comporta exactamente igual que tras M-1B**. Ninguna acción se rechaza por alcance y el banco sale idéntico.

## 2. Decisiones cerradas

1. Opción C: el alcance se calcula y se muestra, pero no se exige en producción.
2. El alcance mecánico es un **número entero de casillas** (distancia de Chebyshev; diagonal = 1).
3. Ataques con arma heredan el alcance del arma equipada; una habilidad puede declarar el suyo; una habilidad sin arma debe declararlo.
4. Se distingue «sin declarar» (hereda) de un valor explícito.
5. Una habilidad solo afecta a los objetivos dentro de su alcance (cuando se exija).
6. Sin línea de visión: las fichas intermedias no bloquean.
7. Tab recorre todos los enemigos; los de fuera de alcance se muestran diferenciados, nunca se ocultan.
8. Protagonista sin casilla (cuando se exija): `NO_ATTACKER_CELL`.
9. La interfaz indica que el alcance es informativo mientras no se exija.
10. `SimPlayer` no se modifica; el banco debe salir idéntico.

### Decisiones mías que Fernando puede vetar
- **Valores iniciales** (casillas): una mano 1, dos manos 1, lanza 2, arco corto 8, jabalina 4, piedra 3, bola de fuego 6 (provisional: no es asignable y la magia no está diseñada), puño 1. Todos viven en datos y se ajustan sin tocar código.
- **`sweep` con el objetivo elegido fuera de alcance:** se rechaza con `OUT_OF_RANGE`, como una habilidad de un solo objetivo; los objetivos adicionales salen del pool filtrado.
- **Retirada de `range_type`:** nadie lo lee (A1). Se sustituye por `range_cells` en las habilidades que lo declaran y se elimina el campo.
- **Objetivo sin casilla:** no está a alcance.
- **Habilidades de enemigo** (`enemy_basic_attack`, `enemy_heavy_attack`) declaran `range_cells = 1` explícito (los enemigos no empuñan armas).

## 3. Datos

### 3.1 `ItemDefinition.weapon_range: int`
Alcance en casillas de un arma (0 = no declarado). Todo ítem con `weapon_skill_id` no vacío debe tener `weapon_range ≥ 1` (lo comprueba la prueba de integridad). Valores iniciales: `iron_sword`, `steel_sword`, `harpoon`, `hammer`, `hand_axe`, `hatchet`, `knife`, `quarterstaff`, `great_axe` = 1; `enchanted_spear` = 2; `javelin` = 4; `shortbow` = 8.

### 3.2 `SkillDefinition.range_cells: int`
Alcance propio en casillas (0 = sin declarar, hereda del arma). Se copia en `duplicate`, se vuelca en el diccionario de `skill_system.gd` (en lugar de `range_type`) y en cualquier otro punto que copie campos de la definición (buscarlos antes de implementar). Valores iniciales: `throw_rock` = 3, `fireball` = 6, `enemy_basic_attack` y `enemy_heavy_attack` = 1. `attack_aimed_shot`, `attack_rapid_shot`, `attack_crippling_shot` y `attack_precise_thrust` dejan de declarar `range_type` y heredan del arma. Se retira `range_type` del script y de los seis `.tres`.

### 3.3 `data/combat/range_rules.json` (nuevo)
```json
{ "schema_version": 1, "enforced_for": [], "unarmed_range": 1 }
```
- `enforced_for`: roles a los que se exige el alcance (`"player"`, `"companion"`, `"enemy"`). **Vacío en producción.** M-2 lo ampliará.
- `unarmed_range`: alcance de un ataque con `unarmed_weapon_skill_id` sin arma equipada.

### 3.4 Prueba de integridad
Una prueba de datos comprueba: todo arma con `weapon_skill_id` tiene `weapon_range ≥ 1`; toda habilidad COMBAT no `SELF` tiene `range_cells ≥ 1` o usa arma (`weapon_skill_id` o `unarmed_weapon_skill_id`); `range_rules.json` existe y es válido; ningún `.tres` conserva `range_type`.

## 4. B1 — Núcleo

### 4.1 API de `Combat`
- `get_attack_range(actor_id, skill_id) -> int`: 1) `range_cells` de la habilidad si > 0; 2) si usa arma y el actor puede empuñarla: `weapon_range` del arma equipada, o `unarmed_range` si no hay arma y la habilidad declara `unarmed_weapon_skill_id`; 3) en otro caso, `push_error` y 0.
- `is_in_range(actor_id, skill_id, target_id) -> bool`: **solo geometría**, sin mirar si se exige. Falso si falta alguna casilla.
- `get_targets_in_range(actor_id, skill_id) -> Array[String]`: oponentes legales (`_get_opponents`) a alcance.
- `is_range_enforced(actor_id) -> bool`: el rol del actor (`player`, `companion` si `_is_ally`, `enemy`) está en `enforced_for`. Las pruebas pueden fijar la lista asignando la variable pública `range_enforced_roles`.

### 4.2 Puntos de aplicación (todos protegidos por `is_range_enforced`)
- **`_on_execute_combat_action`**, tras `WRONG_WEAPON` y antes de cobrar coste: si el actor está sometido, hay combate de `GameLoop` y existe el tablero: sin casilla del actor → `NO_ATTACKER_CELL`; objetivo fuera de alcance → `OUT_OF_RANGE` (también en `MULTI_ENEMY`/`AREA`; para `SELF` no aplica). Fuera de combate, el comportamiento no cambia.
- **`_get_hit_pool(attacker)`**: devuelve el pool filtrado por alcance. Lo usan el camino real y las estimaciones (B3 de la Fase 0), así que no hay segunda lógica.
- **`get_candidates`**: filtra por alcance para actores sometidos.
- Con `enforced_for` vacío, **ninguno de estos puntos consulta el tablero**: el camino es el actual.

### 4.3 Fallos
`NO_ATTACKER_CELL` y `OUT_OF_RANGE` se emiten con `combat_action_failed` (el jugador vuelve a `PLAYER_ACTION_SELECT`). La telemetría los registra como `STALE`. No se tocan `STALE_REASONS` ni `ERROR_REASONS` (eso es de M-2).

### 4.4 Pruebas B1
`iam1c_test` (datos y lógica pura) e `iam1c_combat_test` (con `Combat` real y `range_enforced_roles` fijado por la prueba). Ver sección 7.

## 5. B2 — Arena

- **Fase 0 de B2 (antes de escribir):** comprobar qué eventos de hover o foco emiten los botones de acción (`combat_action_button`, `combat_action_bar`) y qué ofrece `CombatArenaViewModel`.
- **ViewModel:** expone la habilidad de referencia (la del botón con ratón encima o foco; si no hay ninguna, la del primer slot de ataque), su alcance (`Combat.get_attack_range`), las casillas de ese alcance desde la casilla del protagonista y qué enemigos están a alcance (`Combat.is_in_range`). Todo solo lectura.
- **Vista:** capa de casillas de alcance (nuevos tokens `COLOR_RANGE_AREA` y `COLOR_RANGE_AREA_EDGE` en `UITokens`, distintos de los de movimiento) y marca en las fichas enemigas fuera de alcance. Se muestra al pasar por un botón de ataque y con una acción de teclado `combat_show_range` (tecla propuesta R; comprobar que no choca con ninguna acción existente, como se hizo en M-1B). El ratón y el teclado son equivalentes.
- **Texto localizado** (clave en el CSV de la pantalla): «Alcance de referencia: n casillas» y un aviso de que no se aplica todavía. Debe leerse como informativo, nunca como «imposible».
- Tab sigue recorriendo todos los enemigos (no se toca el controlador); la selección no cambia.
- Con `enforced_for` vacío no hay botón apagado por alcance ni `COMBAT_REASON_RANGE` (eso llega con la activación, M-2).

## 6. B3 — Cierre

- Banco idéntico antes y después: cinco escenarios (`--scenario=all --n=50`, semilla 1000) y `chain_forest_lair` N = 60, con el procedimiento de M-1A y M-1B.
- Pruebas: las 21 actuales en verde más las nuevas.
- Informe `docs/movimiento_m1c_informe.md` y documentación según las reglas del proyecto (historial, referencia de sistemas, arquitectura de UI, lecciones, `estado_actual.md`, estructura de carpetas).
- Anotar en `estado_actual.md` el **interruptor de M-2**: `enforced_for` en `range_rules.json`, la entrada de `OUT_OF_RANGE`/`NO_ATTACKER_CELL` en `STALE_REASONS` de la IA y el aviso de interfaz.

## 7. Criterios de aceptación

**B1**
- Integridad de datos (3.4) en verde.
- `get_attack_range`: espada 1; lanza 2; arco 8; jabalina 4; `throw_rock` 3; `attack_light` sin arma = `unarmed_range`; una técnica hereda del arma; una habilidad de enemigo = su `range_cells`; falla visible si no hay ninguna fuente.
- `is_in_range`: a la distancia exacta y una menos, verdadero; una más, falso; la diagonal cuenta 1; sin casilla del atacante o del objetivo, falso.
- `get_targets_in_range` coincide con `is_in_range` sobre `_get_opponents`.
- Con `range_enforced_roles = ["player"]`: ataque fuera de alcance → `OUT_OF_RANGE` sin cobrar coste ni cooldown; en alcance se ejecuta; sin casilla → `NO_ATTACKER_CELL`; `sweep` con objetivo elegido fuera de alcance → `OUT_OF_RANGE`, con él dentro golpea solo a los de alcance y respeta `max_targets`; `get_candidates` del jugador solo ofrece objetivos a alcance; compañeros y enemigos siguen igual.
- Con `range_enforced_roles = []` (producción): ninguna acción, candidata ni pool cambia; los dos códigos nuevos no aparecen; el tablero no se consulta.
- Fuera de combate o sin tablero: sin cambios aunque el rol esté activado.

**B2 (partida real, 1152×648 y pantalla completa)**
- Al pasar el ratón por un botón de ataque se resalta su alcance y se marcan los enemigos fuera de alcance; con teclado, lo mismo con `combat_show_range`.
- Desaparece al quitar el ratón o al mover/atacar; no altera la selección ni Tab.
- El texto indica que es referencia. Un ataque a un enemigo marcado fuera de alcance **se ejecuta** igual que hoy.
- Output y Depurador → Errores sin avisos nuevos.

**B3**
- Banco idéntico, 21 pruebas + nuevas en verde, documentación al día.

## 8. Riesgos

| # | Riesgo | Mitigación |
|---|---|---|
| R1 | Un camino que consulte el alcance aunque `enforced_for` esté vacío | Prueba con la lista vacía que comprueba candidatas, pool y acciones idénticos |
| R2 | Retirar `range_type` rompe algún `.tres` o copia de campos | Prueba de integridad; buscar todos los puntos que copian campos de `SkillDefinition` (incluido el materializador) antes de implementar |
| R3 | Pruebas existentes que comprueban el contenido de ficheros o claves (como las de `iam1a_combat_test` que chocaron en M-1B) | Ejecutar las 21 pruebas tras cada cambio |
| R4 | `ItemDefinition` nueva propiedad sin lectura en el registro (regla del proyecto) | Comprobar si hay `from_dict` o registro de ítems y cubrirlo |
| R5 | Una tecla nueva choca con otra acción | Comprobarlo en la primera tarea de B2 |
| R6 | La interfaz parece prometer una regla que no se aplica | Texto y marcas claramente informativos; criterio de aceptación explícito |
| R7 | `range_type` retirado y alguna documentación lo cita | Actualizar `referencia_skill_definition.md` y la referencia de sistemas |
| R8 | Valores de alcance demasiado cortos o largos | Son datos; se revisan al activar el alcance en M-2 con el tablero real |

## 9. Pendiente para M-2 (no se hace ahora)
Activar `enforced_for`, añadir los motivos nuevos a `STALE_REASONS` de la IA, botón apagado con `COMBAT_REASON_RANGE`, aviso al jugador de `OUT_OF_RANGE`, y política de aproximación del simulador con línea base nueva.

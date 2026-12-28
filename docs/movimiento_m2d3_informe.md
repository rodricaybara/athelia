# Athelia — M-2D.3 (A3a): exigir alcance a los enemigos (informe de cierre)

Fecha: 2026-12-28. Spec: `docs/movimiento_m2d3_spec.md`.

## 1. Resultado

- Los enemigos solo atacan a lo que tienen a alcance: `data/combat/range_rules.json` → `enforced_for: ["player","enemy"]`. La compañera sigue sin exigirlo (A3b).
- Criterios técnicos cumplidos: identidad con PE, 0 cortados, 0 errores de script, baterías en verde en Linux y Windows.
- El combate es algo más fácil; en cadena supera el umbral de 7 puntos (+9 `chain`, +14 `nopot`).
- Validado en partida real (tres combates). **La decisión de equilibrio es de Fernando**; no se ha compensado nada.

## 2. Commits (sin `push`)

| Commit | Contenido |
|---|---|
| `efb35c9` | spec y prompt |
| `9d810fd` (A) | solo `test/`: cuatro pruebas adaptadas, `iam2d3_test` (22) y la extracción lee los roles exigidos de la cabecera (`CACHE_VERSION` 5) |
| `f9f9e1b` (B) | solo `data/combat/range_rules.json` |

Sin cambios en `core/`, `ui/`, IA, planificador, estadísticas ni habilidades. Revertir B restaura la configuración anterior.

La extracción marcaba `sin_exigencia` el alcance de los enemigos cuando la configuración venía de `data/` y no de argumentos. Comprobado antes y después con logs de Linux.

## 3. Comprobaciones

| Comprobación | Dónde | Resultado |
|---|---|---|
| Batería (IA e integridad), base, A y B | Linux | 0 fallos |
| Batería con A y con B | Windows | en verde |
| `m2d3_prod_advance_{all,chain,nopot}` frente a `m2d0_player_enemy_*` | Windows | `runs.jsonl` idénticos (0 distintos de 1500/300/300) |
| Cortados, violaciones de muestreo, `player_stuck`, rechazos, reintentos | Windows | 0 |
| Invariantes de la traza y turnos sin asignar | Windows | 0 |
| `config_hash` | Windows | `b64b0ae65f50…`, el de PE |
| Robustez `hold` y `none` (`all` 500, `chain` 100, `nopot` 100) | Windows | código 0, 0 cortados, 0 invariantes, 0 errores |

Las victorias de `hold` y `none` no se interpretan.

## 4. Resultados frente a E2

E2 = producción anterior (M-2C.4); PE = configuración actual. Semilla base 1000, N = 300, `advance`.
La comparación E2/PE se hace sobre los **registros de eventos de una repetición en Linux** (E2 con `--enforce-range=player`, idéntico a M-2C.4; PE idéntico a la referencia). Entre paréntesis, el error estándar de la diferencia emparejada.

### 4.1 Victorias, rondas y Mira

| Grupo / escenario | Victorias E2 → PE (puntos) | Rondas E2 → PE | Mira cae E2 → PE |
|---|---|---|---|
| `all` | 95,3 → 97,7 % (+2,4 ± 0,6) | 11,7 → 11,9 | 7,2 → 8,0 % |
| · `forest_ambush` | 93,7 → 99,7 (+6,0 ± 1,5) | 13,3 → 13,4 | 8,0 → 1,7 % |
| · `lair_alerted` | 87,3 → 91,3 (+4,0 ± 2,4) | 14,4 → 15,7 | **19,3 → 31,0 % (+11,7 ± 3,3)** |
| · `lair_stealth` | 95,3 → 97,3 (+2,0 ± 1,2) | 16,5 → 16,3 | 8,7 → 7,3 % |
| · `weak_warriors_3` y `wolves_3` | 100 → 100 | sin cambio | 0 → 0 |
| `chain` | 47,0 → 56,0 % (+9,0 ± 4,2) | 26,6 → 29,6 | 68,0 → 73,7 % |
| `nopot` | 4,0 → 18,0 % (+14,0 ± 2,6) | 19,1 → 23,4 | 96,3 → 89,0 % |

### 4.2 Vida quitada por los enemigos (por combate o cadena)

Calculada como `before.target_health − after.target_health` de cada ataque enemigo (vida realmente perdida, ya con armadura y reducciones). El campo `damage` del registro es el daño **antes** de armadura y no se usa.

| Grupo / escenario | Protagonista E2 → PE | Mira E2 → PE |
|---|---|---|
| `all` | 31,5 → 23,1 (−8,5 ± 0,5) | 33,7 → 35,2 (+1,4 ± 0,5) |
| · `forest_ambush` | 47,9 → 39,2 | 48,1 → 40,1 |
| · `lair_alerted` | 49,8 → 31,6 (−18,2 ± 1,5) | 54,5 → 61,2 (+6,7 ± 1,1) |
| · `lair_stealth` | 45,0 → 38,2 | 45,6 → 47,0 |
| · `weak_warriors_3` | 7,1 → 2,7 | 9,6 → 12,6 |
| · `wolves_3` | 8,0 → 3,8 | 10,8 → 14,8 |
| `chain` | 106,8 → 95,9 (−10,9 ± 2,3) | 88,9 → 84,0 (−4,8 ± 1,7) |
| `nopot` | 74,7 → 72,0 (−2,7 ± 0,5) | 74,6 → 73,3 (−1,3 ± 0,4) |

### 4.3 Ataques enemigos por turno y por perfil (grupo `all`)

Global: 0,854 → 0,729. El 0,854 no es objetivo: se obtenía atacando a cualquier distancia.

| Escenario | Enemigos (perfil) | Ataques por turno E2 → PE | Ataques por combate E2 → PE |
|---|---|---|---|
| `forest_ambush` | guerreros (soldier) | 0,95 → 0,67 | 23,6 → 17,1 |
| `forest_ambush` | lobos (beast) | 0,95 → 0,90 | 19,7 → 18,7 |
| `lair_alerted` | Telmori (soldier y bandit) | 0,84 → 0,67 | 37,1 → 31,7 |
| `lair_alerted` | lobos (beast) | 0,95 → 0,77 | 22,2 → 18,2 |
| `lair_stealth` | Telmori (soldier; refuerzos bandit) | 0,77 → 0,71 | 41,3 → 38,1 |
| `lair_stealth` | lobos (beast) | 0,74 → 0,73 | 6,8 → 6,4 |
| `weak_warriors_3` | bandit | 0,75 → 0,68 | 10,7 → 9,6 |
| `wolves_3` | beast | 0,94 → 0,86 | 10,8 → 9,7 |

## 5. Por qué no atacan (solo PE, traza de Windows)

A atacó · B aturdido o huyendo · L sin casilla de ataque alcanzable · P la había y el planificador no le llevó · D podía y eligió defender o recuperar. No hay reparto de E2.

| Serie | Turnos | A | B | L | P | D | L sin moverse (`no_path`) |
|---|---|---|---|---|---|---|---|
| `all` | 61526 | 72,9 % | 4,3 % | 9,0 % | 4,2 % | 9,6 % | 1861 de 5533 |
| `chain` | 36643 | 74,5 % | 1,4 % | 13,2 % | 4,8 % | 6,1 % | 2020 de 4855 |
| `nopot` | 30173 | 72,3 % | 0,9 % | 16,7 % | 4,9 % | 5,2 % | 2152 de 5026 |

Por escenario y enemigo (`all`):

| Escenario | Enemigo | A | B | L | P | D |
|---|---|---|---|---|---|---|
| `forest_ambush` | guerreros (soldier) | 66,5 | 1,7 | **28,5** | 0,7 | 2,5 |
| `forest_ambush` | lobos | 90,0 | 0,0 | 4,8 | 0,0 | 5,2 |
| `lair_alerted` | `telmori_1-2` (soldier) | 79,3 | 3,0 | 4,8 | 10,3 | 2,6 |
| `lair_alerted` | `telmori_3-4` (bandit) | **58,1** | 5,3 | 11,1 | 11,7 | 13,8 |
| `lair_alerted` | lobos | 76,7 | 0,0 | 13,8 | 4,9 | 4,7 |
| `lair_stealth` | `telmori_1-2` (soldier) | 78,7 | 16,5 | 0,0 | 0,0 | 4,7 |
| `lair_stealth` | `telmori_5-8`, refuerzos (bandit) | 68,7 | 4,6 | 2,2 | 4,9 | 19,6 |
| `lair_stealth` | lobos | 73,1 | 22,9 | 0,0 | 0,0 | 4,0 |
| `weak_warriors_3` | bandit | 67,9 | 1,9 | 7,1 | 0,0 | 23,2 |
| `wolves_3` | beast | 86,1 | 0,0 | 8,9 | 0,0 | 5,1 |

**Ningún perfil pierde casi todas sus oportunidades.** Donde más se pierde:

- **Guerreros de `forest_ambush`:** no tienen casilla de ataque alcanzable (L). En 1302 de 2202 turnos ni siquiera se acercan (`no_path`).
- **Bandidos de `lair_alerted`** (52,6 % de A en `nopot`): suma de defender o recuperar pudiendo atacar (D), empates del planificador (P) y falta de alcance (L).
- **Alcance de sus acciones:** todos los ataques enemigos tienen alcance 1.

No se resuelve en esta fase.

## 6. Partida real (Fernando, Windows, `f9f9e1b`)

| Combate | Desenlace | Observado |
|---|---|---|
| `forest_ambush` | victoria, ronda 14 | se acercan y atacan al llegar; casi todos los ataques sobre Mira, que acabó con 1,8/75 |
| `lair_alerted` | victoria (la termina Mira) | hasta caer el protagonista, 26 ataques sobre él y 8 sobre Mira; dos bandidos huyen |
| `forest_ambush` | huida, ronda 20 | Defender absorbe daño; Huir funciona; orden `defensive` de Mira funciona |

Lanzar piedra (con área), Defender, Huir, órdenes y Mira funcionan. Depurador → Errores limpio (comunicado por Fernando). Un Defender pulsado estando aturdido se pierde, como marcan las reglas.

**Pendiente en juego:** compañera con arma a distancia (desde M-2C).

## 7. Efectos a tener presentes

- **Quien está en primera línea se lleva casi todo**, sea Mira o el protagonista.
- **`lair_alerted` hace caer más a Mira** (19 → 31 %). Referencia para A3b y para las órdenes de Mira.
- Los enemigos adyacentes a un objetivo no se mueven (regla del planificador), aunque haya otro rival.

## 8. Registrado sin arreglar

- Comentario desfasado en `combat_system.gd` (≈ líneas 105-106).
- El turno de un enemigo que no llega no muestra ningún mensaje.
- Lobos que usan `recover` con la estamina llena (sin efecto).
- El registro de armadura con reducción de daño repite la cifra previa a ambas (`5.7 → 1.3` en las dos líneas).
- `combat_extract_tables.gd` atado a las etiquetas `m2c1b_*`; los scripts de agregación de M-2D.1 no están en el repo.
- Protagonista aturdido puede moverse (M-2D.0).
- Spec §3.7 cita M-2D.0 §4; el inventario de alcances está en §7.
- Hay 42 escenas de IA (la documentación decía 39).

## 9. Líneas base nuevas

Producción, commit `f9f9e1b`, `advance`, semilla 1000, N = 300, Windows: `m2d3_prod_advance_{all,chain,nopot}`.

| Grupo | Victorias | Rondas |
|---|---|---|
| `all` | 1465/1500 | 11,92 |
| `chain` | 168/300 | 29,61 |
| `nopot` | 54/300 | 23,37 |

`all` por escenario (de 300): `forest_ambush` 299 · `lair_alerted` 274 · `lair_stealth` 292 · `weak_warriors_3` 300 · `wolves_3` 300.

Sustituyen a las de M-2C.4 como referencia de regresión. Una sola semilla base.

# P-1 — Fase 0: origen del 10 % de acierto de Mira con el arco

**Fecha:** 2026-12-30 · **Spec:** `docs/proyectil_p1_spec.md` (v2) · **Método:** solo lectura de código, datos y pruebas. No se ha ejecutado Godot, ni pruebas, ni series. Lo no comprobado leyendo va marcado como **deducido**.

## 1. Commit auditado y estado del árbol

- `HEAD` = `refs/heads/main` = `refs/remotes/origin/main` = `5ff1d24806e68d5c8091769dbe6ac17aab9d0349` («I-2: un actor no apto no ejecuta acciones de combate»). Es la referencia local de `origin/main`; no se ha hecho `fetch`.
- **No se ha podido ejecutar `git status`** (no hay consola en el equipo). Sustituto:
  - El árbol raíz del índice (`a20bca2c…`) es el del commit `HEAD`: **no hay nada en *stage***. 1543 entradas, 0 conflictos.
  - 646 ficheros versionados coinciden en tamaño y fecha con el índice; los ficheros leídos para este informe coinciden además en hash.
  - Los otros 897 (`data`, `ui`, `assets`, `core`, `scenes`, `test`, `debug`) no se han comparado de forma global: no puedo afirmar que el árbol esté limpio al completo.
  - Sin versionar (vistos): `docs/proyectil_p1_spec.md`, `docs/proyectil_p1_prompt.md`, `Claude outputs/`. Los `localization/*.translation` están ignorados por `.gitignore`.
- El único fichero que añade esta fase es este informe.

## 2. Respuestas

### A. Qué tira Mira cuando dispara

**Habilidad y arma**

- Mira solo tiene un ataque en su kit: `skill.attack.light` (`data/characters/companions/companion_mira.tres:24`), que declara `unarmed_weapon_skill_id = "skill.weapon.one_handed"` (`data/skills/combat/melee/attack_light.tres:12`).
- El arco corto declara `weapon_skill_id = "skill.weapon.projectile"`, alcance 8, a dos manos (`data/items/weapons/weapon/shortbow.tres:9-13`).
- **La aventura no le da arco.** Le equipa `iron_sword` y el resto del equipo (`data/adventures/telmori.json`, `starting_gear.companion_mira`). En partida, el arco le llega porque se le pasa desde la pantalla de grupo (`ui/party/party_viewmodel.gd:286`, `request_equip_drop`) — **deducido**: el informe de M-2D.4 no dice cómo lo consiguió.

**Recorrido de la probabilidad**

| Paso | Fichero y línea | Mira con arco |
|---|---|---|
| Habilidad que se tira | `core/combat/combat_system.gd:930-942` (`get_roll_skill_id`): la del arma equipada; solo recurre a la propia si la **clave** no está en `skill_values` | `skill.weapon.projectile` |
| Valor base | `combat_system.gd:949` → `core/characters/character_state.gd:198-199` (`get(skill_id, 0)`; sin bono de atributo ni mínimo) | **10** |
| Modificador de la habilidad usada | `combat_system.gd:951-953` → `core/skills/skill_definition.gd:169-170` (`roundi(valor × roll_value_modifier)`); se toma de `attack.light`, 1.0 por defecto (`:44`) | 10 |
| `precision_up` | `combat_system.gd:955-957` | no forma parte del cálculo base |
| Bono de crítico | `combat_system.gd:960-962`: no toca el porcentaje | — |
| Tirada | `combat_system.gd:649` → `core/combat/skill_roller.gd:91,106` (recorte a 0..100, **sin suelo**) | 10 |
| Acierto | `skill_roller.gd:193` (pifia con ≥ 98) y `:209` (éxito si tirada ≤ valor) | **10 % exacto** |

No hay mínimo ni valor por defecto que produzca un 10 % en el cálculo: el único 10 es el valor guardado en `skill.weapon.projectile`.

En Output esto se ve como `skill.attack.light (skill.weapon.projectile) rolled N vs 10%` (`combat_system.gd:593-595` y `656`) — **deducido** del formato; no tengo el log de aquel combate.

### B. Qué valores tiene Mira

**Definición** (`companion_mira.tres:24-33`): kit `attack.light`, `combat.dodge`, `exploration.perception/track/search/stealth`, `companion.defend`, `companion.recover`. `starting_skill_values`: `attack.light` 75, `combat.dodge` 35, `perception` 60, `search` 75, `stealth` 50, `track` 60, `weapon.one_handed` 75. **No incluye `projectile` ni `two_handed`.**

**De dónde sale el 10.** `SkillMaterializer.materialize()` (`core/skills/skill_materializer.gd:98-124`) recorre las habilidades generales; si falta el valor pone `base_success_rate` (`:113-114`) y si falta la instancia la crea (`:118-119`). Las tres de arma entran porque su área lleva `materialize: true` (`data/ui/skill_areas.json`) y las tres tienen `base_success_rate = 10` (`data/skills/weapons/*.tres:11`).

**Valores por camino de alta**

| Camino | `one_handed` | `projectile` | `two_handed` |
|---|---|---|---|
| Partida nueva (aventura → grupo) | 75 | 10 | 10 |
| Unión por evento narrativo o F3 (Piku) | 75 | 10 | 10 |
| Carga con `skill_values` guardados | el guardado | el guardado | el guardado |
| Carga de partida sin `skill_values` | 75 | 10 | 10 |

El valor puede subir después por progresión: se notifica la habilidad tirada (`combat_system.gd:619-623`) y solo un éxito la marca para mejorar.

**Orden real en partida nueva**

1. `ui/character_creation/character_creation_viewmodel.gd:457` crea al jugador y `:461` llama a `AdventureStarter.apply`.
2. `core/adventures/adventure_starter.gd:42-44`: `Party.join_party("companion_mira")`, **antes** de dar y equipar el equipo (`:54-58`). El orden no afecta: la materialización no mira el arma.
3. `core/companions/party_manager.gd` `_register_in_systems` (`:197`): registra en `Characters` (copia `starting_skill_values`, `character_state.gd:97-100`), `register_kit` (`:220`, que materializa dentro, `skill_materializer.gd:166`) y `materialize` otra vez (`:231`, sin cambios).

Otros caminos: el evento `EVT_COMPANION_MIRA_JOINS` (`data/narrative/narrative_events.json:157`) acaba en `join_party` y, si ya está en el grupo, no hace nada (`party_manager.gd:39-41`). La escena antigua `exploration_telmori_village.gd:43` ya no es la de exploración (`core/scene_orchestrator.gd:31-32`).

**Carga** (`party_manager.gd:284-330`): desregistra, vuelve a registrar desde la definición (materializa: 10), restaura los guardados, que **ganan** (`:326` → `character_system.gd:376` y siguientes), y materializa lo que falte (`:329`).

**Qué hace cada alta si la habilidad ya existe**

| Llamada | Comportamiento |
|---|---|
| `Party.join_party` | Si ya está en el grupo, sale sin tocar nada. |
| `SkillMaterializer.materialize` | Conserva el valor y la instancia; solo crea lo que falte. |
| `SkillSystem.ensure_skill_instance` | Crea la instancia si falta; no toca valores. |
| `restore_skill_values` | **Sobrescribe** con lo guardado; conserva lo que no venga. |

**Los cuatro estados**

| Estado | Efecto en la tirada con arco | ¿Es el de Mira? |
|---|---|---|
| (1) Sin instancia | La tirada no mira la instancia, solo la clave del valor | No |
| (2) Sin valor propio (sin clave) | Recurre a `attack.light` (Mira tiraría al 75) | No |
| (3) Valor 0 (clave presente) | Tira `projectile` con 0 | No |
| (4) Valor bajo | Tira `projectile` con 10 | **Sí** |

**¿«Todos los aliados las tienen»?** **Cierto**, también para Mira, en los caminos de unión y carga. **«Mira no tiene `skill.weapon.projectile`» es falso en ejecución**: solo es cierto de su definición `.tres`.

### C. Origen exacto del 10 %

`data/skills/weapons/projectile.tres:11` (`base_success_rate = 10`) → `materialize()` lo copia como valor de Mira → `get_roll_skill_id` elige `projectile` por llevar arco → 10 × 1.0 = 10 → `SkillRoller` acierta con 1..10. Se reproduce por lectura, sin necesidad de ejecutar. Es coherente con el 1 de 10 observado.

### D. Alcance

| Combatiente | Con qué tira un arma de proyectil |
|---|---|
| Mira | habilidad del arma: 10 |
| Piku (`companion_piku.tres`, solo F3) | habilidad del arma: 10 (misma definición) |
| Protagonista creado | habilidad del arma, con el valor del cálculo de creación (`core/characters/character_builder.gd:68-77`; `creation_calculator.gd:33-65`; suelo 30 si es su arma de iniciación). No es un 10 fijo |
| Protagonista de referencia del banco | 80 (`test/tools/data/combat_scenarios.json`) |
| Enemigos Telmori y `enemy_base` | sin huecos de equipo ni armas de proyectil; sus ataques `skill.enemy.*` tiran su valor propio. No se materializan |

**Simulador frente a partida**

| | `combat_sim_runner` | Partida de M-2D.4, combate 2 |
|---|---|---|
| Arma de Mira | `iron_sword` (de la aventura) | arco corto |
| Habilidad tirada | `weapon.one_handed` | `weapon.projectile` |
| Probabilidad base | 75 | 10 |
| Alcance | 1 | 8 |
| Orden | `attack_weakest` (`combat_scenarios.json:6`) | la elegida en partida |

El runner crea al protagonista con `ReferenceHero` o `BankHero` (`combat_sim_runner.gd:623-630`), que aplican la aventura (`reference_hero.gd:49`, `bank_hero.gd:57`). `_equip_weapon` y `--weapon` solo equipan al protagonista (`:761-794`), y el `items: ["shortbow"]` del escenario va a su mochila. Sobre Mira solo se fija la orden (`:364-365`).

**Las series de M-2D.4 no representan a Mira con arco.** Representan a la Mira que entrega la aventura, con espada.

**IA:** usa la misma fuente que la tirada. `get_grade_probabilities` (`combat_system.gd:977-987`) llama a `_get_roll_params`; de ahí salen `get_success_chance` (`:991`), `estimate_damage` (`:1219`) y el `success_chance` de las candidatas (`:2355`) que puntúa `core/ai/combat_ai.gd:494`.

### E. Pruebas existentes (leídas, no ejecutadas)

| Prueba | Qué cubre | Qué no cubre |
|---|---|---|
| `test_spike28_armas.gd:169` | Mira: 1 mano igual a su Ataque ligero | su valor de proyectil |
| `test_spike28_armas.gd` (28b) | la tirada sigue al arma, con valores puestos en el jugador; `:207` y siguientes, recurso al valor propio en un enemigo | compañeros |
| `test_spike29_tecnicas.gd:253` | Mira conserva su equipo de aventura | proyectil de compañeros |
| `test_skill_grid_viewmodel.gd:261` | Mira muestra las tres armas y Esquiva; valores iguales a `Characters` | una cifra concreta |
| `iam2d4_test.gd:217` y siguientes | equipa el arco a un aliado con la definición de Mira: alcance 8 y que el ataque se ejecuta | la probabilidad y el acierto |

No he encontrado ninguna prueba que fije el valor de Mira con arco, ni ninguna que contradiga lo leído.

## 3. Conclusión

**(a) Dato ausente en la definición de Mira.** `companion_mira.tres` no da valor a `skill.weapon.projectile`, así que la materialización le pone el valor base de la habilidad (10), y ese es el que se tira con arco.

No es un fallo del alta (b): hace lo que está documentado (valor inicial de materialización = `base_success_rate`). No es el recurso al valor propio (c): ese daría 75.

## 4. Hipótesis

| Hipótesis | Veredicto | Motivo |
|---|---|---|
| H1: sin valor, recurre a la técnica, que sería 10 | **Descartada** | Hay valor; y el valor propio de `attack.light` en Mira es 75, no 10 |
| H2: la tiene con un valor bajo | **Confirmada** | 10, por materialización |
| H3: la materialización no le llega | **Descartada** | Llega en unión y en carga |
| H4: la tirada usa otra habilidad | **Descartada** | Tira `skill.weapon.projectile`, la esperada |

## 5. Diferencias con los documentos

- `docs/estado_actual.md:292`: «Mira no tiene `skill.weapon.projectile`… (origen sin investigar)». La tiene, con 10; el origen es la materialización.
- `docs/movimiento_m2d4_informe.md:81`: la misma explicación («no tiene»). La cifra observada es correcta.
- `athelia_referencia_sistemas.md` («todos los aliados las tienen»; «valor inicial de materialización»): coincide con el código.

## 6. Consecuencias para las series de M-2D.4

Siguen siendo válidas para lo que simulan. No permiten concluir nada sobre una Mira con arco en partida: ni su daño, ni su posicionamiento a alcance 8, ni cuánto cae.

## 7. Opciones (sin recomendación)

| Opción | Qué toca | Coste y efectos (**deducidos**) | Qué mediría la validación |
|---|---|---|---|
| Dar valor a Mira en proyectil | datos: `companion_mira.tres` (y `companion_piku.tres` si debe seguir igual) | Cambio de una línea. Las partidas ya guardadas conservan su 10, porque lo guardado gana; cambiarlas requeriría tocar `core/`. No debería mover las series, que usan espada | Output con `vs N%` en partida nueva; qué pasa al cargar una partida anterior |
| Cambiar el arma que lleva | datos: `telmori.json` | Con los datos actuales ya sale con espada: solo cambia algo si se quiere que la aventura le dé arco (haría falta además revisar su valor). Eso cambiaría las series y obligaría a repetir líneas base | Arma y habilidad tirada en partida; series nuevas si cambia la aventura |
| Impedir que use arco | `core/` y probablemente datos (restricción de equipo por personaje) | No he visto ninguna restricción así; habría que diseñarla y probarla | Que la pantalla de grupo rechace el arco sin perder el objeto |
| Cambiar la materialización (no hay defecto que corregir; sería otro comportamiento) | `core/skills/skill_materializer.gd` | Afecta a todos los aliados. Sin clave, Mira tiraría con arco al 75 de `attack.light`. `test_skill_grid_viewmodel.gd:261` espera las tres armas en Mira | Valores de arma de cada aliado y pantalla de habilidades |
| Dejarlo como está | nada (como mucho, corregir los documentos de §5) | Mira con arco acierta el 10 % hasta que mejore por uso | Nada nuevo |

## Otros defectos vistos (sin investigar)

- `core/companions/party_manager.gd:221` lee `skills_node._entity_skills`, un miembro privado de otro sistema (contra la regla de no acoplar).

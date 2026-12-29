# Athelia — I-1, Fase 0: informe de auditoría (solo lectura)

Fecha: 2026-12-29. Spec: `docs/integridad_i1_spec.md` (versión 2).

**Conclusión: (b), validación incompleta pero inalcanzable desde la interfaz y la IA.** Una petición directa contra un aliado o contra uno mismo pasaría las comprobaciones, pero no se ha encontrado ninguna vía normal del juego que la genere.

Todo sale de la lectura del código. No se ejecutó Godot, ni pruebas, ni series. El informe de Codex no estaba en la carpeta ni en el proyecto: B-01 solo se conoce por la spec §1.

## 1. Commit de partida

- Rama `main` en `71c08d9`, igual que `origin/main`. La revisión de Codex (`bcf77e9`) es su padre.
- Comprobado por Fernando en Windows (`git fetch`, `git status`, `git log`): al día con `origin/main`, sin cambios en ficheros versionados.
- Sin versionar durante la auditoría: `docs/integridad_i1_spec.md` e `integridad_i1_prompt.md`. Commiteados después en `233bcba` (solo esos dos ficheros).
- Los 111 ficheros copiados para la lectura coincidían con el índice de git.

## 2. Tipos de objetivo

| Tipo | Acciones | Regla de bando hoy |
|---|---|---|
| `SINGLE_ENEMY` | Ataques del jugador y compañeros, `fireball`, ataques enemigos | Ninguna al ejecutar |
| `MULTI_ENEMY` | Barrido (`max_targets: 2`) | Solo en la lista de impactos |
| `AREA` | Lanzar piedra | Solo en la lista de impactos |
| `SELF` | Defender, huir, esquivar, recuperar | Siempre se aplica al actor; se ignora el objetivo recibido |

No hay ninguna habilidad de apoyo dirigida a aliados. Los consumibles van por otra vía y siempre sobre el propio jugador.

## 3. Traza de `SINGLE_ENEMY`

`EventBus.combat_action_requested` → `GameLoop._on_combat_action_requested` (línea 877, solo valida la fase) → `CombatSystem._on_execute_combat_action` (línea 266):

1. Aturdimiento (`_check_stagger`): puede gastar el turno y el estado.
2. Desarme (`_blocked_by_disarm`).
3. Que haya objetivo (línea 321).
4. `_is_valid_target` (línea 332): existe, tiene vida, no ha huido y está en el combate. **No mira el bando ni el actor.**
5. Arma adecuada.
6. Alcance: uno mismo está a distancia 0, así que siempre pasa; un aliado pasa si está a tiro.
7. `Skills.request_use` (línea 365).

Si el objetivo se rechaza en los pasos 3 a 6:

| Recurso | Cuándo se consume | Si se rechaza |
|---|---|---|
| Estamina | En `request_use`, antes de resolver | No se cobra |
| Foco | Iría en el mismo paquete de costes; ninguna habilidad de combate lo usa hoy | No se cobra |
| Cooldown | Justo después del coste | No se activa |
| `precision_up`, `guaranteed_hit` | Al resolver | No se consumen |
| Consumibles | No pasan por esta traza | No aplica |

Los pasos 1 y 2 van antes de validar el objetivo: un actor aturdido o desarmado puede perder el turno sin que el objetivo llegue a mirarse.

**Con un aliado a tiro o uno mismo (deducido):** se cobra coste y cooldown, se aplica el daño y los efectos sobre `target` (sangrado, aturdimiento, debilitado, vulnerable). Si el actor es aliado, además se notificaría la progresión de la habilidad.

## 4. Excepciones legítimas

- No hay daño propio ni fuego amigo intencionado en los datos revisados. `reckless_strike` tiene un efecto sobre el propio actor, pero no necesita que sea el objetivo.
- `_is_valid_target()` no se usa para apoyo. Lo usan `get_offensive_ranges` (línea 1870, sobre el propio actor) y `_get_opponents`.
- Por tanto, no conviene meter el bando dentro de `_is_valid_target()`.

## 5. Vías de entrada

| Vía | ¿Filtra el bando antes del núcleo? |
|---|---|
| Clic, Tab y barra de acciones | Sí: solo `get_active_enemies()` |
| IA y compañeros | Sí: las candidatas salen de `_get_opponents` |
| Simulador (`SimPlayer`) | Sí: usa la API del controlador |
| Órdenes | Solo puntúan candidatas, no añaden objetivos |
| F3 | Solo une a Piku al grupo, no pide acciones |
| `combat_hud.gd` antiguo | No envía objetivo; no se ha visto que se instancie |
| Señales del `EventBus` emitidas a mano | No; en producción solo lo hacen las vías anteriores |

No existe ninguna `Combat.request_*` pública para atacar.

## 6. Área, Barrido y Lanzar piedra

| | Barrido | Lanzar piedra |
|---|---|---|
| (a) Valida el seleccionado | Sin bando | Sin bando |
| (b) Lista propia de afectados | Sí, de adversarios | Sí, de adversarios |
| (c) Revisa el bando por impacto | No | No |

Ningún impacto puede incluir aliados ni al propio actor, porque la lista se construye solo con el bando contrario. Con un aliado como objetivo seleccionado (solo por petición directa) se cobraría el coste y el golpe iría a los enemigos a tiro, o a nadie.

## 7. Cobertura actual

- No se ha encontrado ninguna prueba de rechazo por bando o por objetivo propio. `iam1c`, `iam2c_a2`, `iam2d3` e `iam2d4` cubren alcance, no bando.
- `ia0d` (bloque F) comprueba que el Barrido solo alcanza al bando contrario.
- `ia0c` cubre `INVALID_TARGET`, pero por objetivo huido o caído.
- **`ia0c` asume lo contrario:** `ia0c_attacker`, que no es aliado, ataca a `ia0c_t1…t3`, que tampoco lo son (enemigo contra enemigo).

## 8. Plan de reproducción (diseño, sin escribir ni ejecutar)

Con las casillas adyacentes; si no, saldría `OUT_OF_RANGE` y parecería protegido sin estarlo.

| Caso | Esperado por la spec | Según el código hoy |
|---|---|---|
| Protagonista → enemigo | Permitido | Permitido |
| Protagonista → Mira | Rechazado sin consumir | **Se ejecuta** |
| Protagonista → sí mismo | Rechazado | **Se ejecuta** |
| Mira → protagonista | Rechazado | **Se ejecuta** |
| Enemigo → otro enemigo | Rechazado | **Se ejecuta** |
| Habilidad `SELF` con un aliado como objetivo | Según definición | Se aplica al actor |

Casos añadidos: Barrido y Lanzar piedra con Mira seleccionada. En cada caso medir vida, estamina, cooldown, estados y motivo de fallo.

## 9. Corrección mínima propuesta (sin implementar)

- **Dónde:** `core/combat/combat_system.gd`, junto a la línea 332. Toca `core/`: fase aparte con su spec.
- **Qué:** si la habilidad no es `SELF` y `_is_ally(target) == _is_ally(actor)`, rechazar con `INVALID_TARGET`. Cubre también uno mismo, va antes de cobrar y reutiliza un motivo que `GameLoop` y la IA ya gestionan.
- **Adaptar `ia0c`:** fallarían sus comparaciones de daño, y su comprobación de Defender pasaría con daño 0 sin probar nada.
- **Decisión para la spec:** aplicar la regla al objetivo seleccionado también en `MULTI_ENEMY` y `AREA` (recomendado, por coherencia).
- **Prioridad (spec §5):** endurecimiento de bajo riesgo.

## Diferencias con la spec y con Codex

- §2 dice que el Barrido no comprueba adyacencia: desfasado, hoy solo golpea a quien está al alcance del arma.
- §4 prevé apoyo sobre aliados, pero no existe ninguna habilidad así.
- §3.3 y §3.5 mencionan foco y `Combat.request_*` para acciones: hoy no aplican.
- Las referencias de línea de Codex siguen siendo válidas.

No hay motivo para no seguir. Fase 0 cerrada; ninguna corrección iniciada.

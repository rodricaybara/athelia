# Spike 25 (numeración por confirmar) — Rediseño de la ventana de combate · Fase 0

**Fecha:** 2026-12-03 · **Modo:** solo lectura. No se ha tocado el proyecto ni se ha ejecutado el juego: todo sale de leer el código de `C:\Users\familia\Documents\athelia`. Lo marcado **«por comprobar»** es una deducción que conviene confirmar en partida.

**Revisión:** incorpora `docs/ia_combate_legado_para_rediseno.md` (§8) y corrige un error mío sobre `request_cycle_target()`.

**Falta:** la captura a 1152×648 con 8 enemigos no ha llegado (tampoco los adjuntos; los ficheros los he leído de la carpeta).

## 0. Lo más importante

1. **Las teclas y los botones no hacen lo mismo.** `PlayerCombatController.skill_hotkeys` asocia cada tecla a un id fijo y no mira el loadout. Los botones sí lo miran.
2. **Defender y Huir solo existen por teclado (E y R).** Sus slots salen vacíos, pero las teclas funcionan.
3. **Las pociones se saltan el sistema de turnos.** El botón llama a `Inventory.request_use_item()` sin mirar la fase, sin límite y también con el protagonista caído.
4. **El registro anuncia un daño que no es el aplicado:** da el daño antes de armadura, defensa y evasión.
5. **No encuentro nada que rellene el loadout en una partida nueva** (por comprobar).
6. **Las fichas cortadas tienen la causa que sospechabas**, y corregir solo la medida no basta.

## 1. Cómo está construida la ventana

### 1.1 Montaje

`SceneOrchestrator._handle_combat()` instancia dos cosas, y la exploración sigue viva debajo:

- `combat_production_scene.tscn`, sin UI: `PlayerCombatController`, un `EnemyAI`/`CompanionAI` por combatiente, contexto de IA, moral, telemetría y validación de órdenes.
- `combat_arena_panel.tscn` (`OVERLAY_COMBAT_HUD`), un `CanvasLayer` en la capa 1.

Al acabar, `SceneOrchestrator._on_combat_ended()` libera ambas dentro de la propia emisión de `combat_ended`.

### 1.2 Árbol de nodos

```
CombatArenaPanel (CanvasLayer)
├─ ViewModel (CombatArenaViewModel)
│  ├─ ActionMenu (CombatHudViewModel)
│  └─ Order (CombatOrderViewModel)
└─ Root (Control)
   ├─ BackgroundImage (TextureRect)
   ├─ Background (ColorRect: sólido o velo)
   ├─ MainVBox
   │  ├─ ArenaSection (Control, ratio 3)
   │  │  ├─ PartyColumn (VBox, anclas 0–0,45): fichas + OrderSelector (por código)
   │  │  ├─ DividerLine (0,48–0,52)
   │  │  └─ EnemyColumn (Grid de 2 columnas, 0,55–1): envoltorio → UICombatToken
   │  ├─ LogScroll → LogList (mínimo 120 px)
   │  └─ ActionGrid (HBox, 90 px): 8 UIButton fijos
   └─ DamageNumbers (Control)
```

`UICombatToken` (96×144, offsets fijos): dos `UIRadialGauge` (PV y estamina), círculo central con iniciales o icono, triángulo de turno, retícula de objetivo y dos etiquetas numéricas. **No muestra nombre ni estados, y no responde al clic.**

### 1.3 De dónde sale cada dato

| Dato | Origen |
|---|---|
| Lista de fichas | `player` + `Party.get_party_members()` + `GameLoop.get_active_enemies()` |
| PV / estamina | `Resources.get_resource_state()` y `resource_changed` |
| Máximos | `AttributeResolver`, una sola vez al crear la ficha |
| Nombre, iniciales, color, icono | `CharacterState` / `CharacterDefinition` |
| Objetivo | `PlayerCombatController.get_current_target()` + `target_changed` |
| Fondo | `GameLoop.get_current_encounter().background_path` |
| Acciones | `CharacterState.loadout`, `Skills` (definición, cooldown, `can_use`), `Items`, `Inventory` |
| Orden de Mira | API de la escena (grupo `CombatOrders.HOST_GROUP`) y `ai_decision_made` |
| Números flotantes | **Los crea `Combat`**, no la UI (ver §4) |

### 1.4 Señales que escucha cada pieza

| Pieza | `EventBus` | Otras |
|---|---|---|
| `CombatArenaViewModel` | `combat_started`, `combat_ended`, `character_died`, `player_turn_started`, `enemy_turn_started`, `companion_turn_started`, `target_changed`, `companion_joined`, `reinforcement_spawned`, `combat_action_executed`, `combat_action_completed`, `defense_activated`, `defense_expired`, `escape_attempted`, `escape_succeeded`, `escape_failed`, `enemy_fled`, `enemy_morale_changed` | `Resources.resource_changed` |
| `CombatHudViewModel` | `combat_started`, `resource_changed` | `Skills.cooldown_started`, `Skills.combat_cooldowns_ticked` |
| `CombatOrderViewModel` | `combat_started`, `combat_ended`, `turn_phase_changed`, `player_incapacitated`, `companion_incapacitated`, `companion_revived`, `mira_order_changed`, `ai_decision_made` (emite `mira_order_requested`) | — |
| `PlayerCombatController` | `turn_phase_changed`, `combat_started`, `combat_ended`, `character_died`, `enemy_fled` (emite `target_changed`, `combat_action_requested`, `defend_requested`, `flee_requested`) | `_unhandled_input` |
| `CombatArenaPanel` / `CombatOrderSelector` | ninguna | `changed` de los tres ViewModels; el selector, tecla T |

La View ignora la razón `"resources"` de `action_menu`.

## 2. Problemas verificados

### 2.1 Fichas fuera de pantalla con 8 enemigos

**Causa (leída en `_rescale_enemy_tokens()`; cifras calculadas, no medidas):**

- A 648 de alto, `ArenaSection` mide unos 412 px.
- Las 8 fichas entran con mínimo 96×144. Cuatro filas son 588 px, y un `GridContainer` no encoge por debajo de su mínimo.
- La función mide `enemy_column.size.y`, que ya vale 588: 588/4 = 147, escala 1,0. No encoge nada.
- `grow_vertical = BOTH` reparte el exceso: **88 px por arriba y 88 px sobre el registro**.
- Además no resta la separación entre filas (con la medida buena sobrarían unos 12 px) y no recalcula al redimensionar.

**Predicciones para confirmar:** con 6 enemigos de inicio (emboscada del bosque) se cortan unos 14 px arriba. Con 4 + 4 refuerzos sí encoge (≈0,72), porque mide antes de que la rejilla crezca.

**Aliados:** nunca se escalan. Jugador + Mira + selector son unos 345 px. Con 3 aliados serían unos 493 px y con 4, unos 641: **no caben en 412**.

A 1680×1050 la arena mide unos 714 px y las 8 fichas caben.

### 2.2 Acciones del jugador

| # | Problema | Detalle |
|---|---|---|
| A1 | Teclas fijas | 1 → `attack.light`, 2 → `attack.heavy`, 3 → `stunning_blow` (no registrada), aunque en el loadout haya otra cosa. Q siempre esquiva |
| A2 | Defender y Huir invisibles | No hay `.tres` ni forma de asignarlos (`escape` es slot fijo). E y R los lanzan sin pasar por `Skills` |
| A3 | Pociones sin control de turno | Se pueden beber en turno enemigo, varias seguidas o caído. Por código, una poción a 0 PV sube los PV y deshace de hecho el *last stand* (por comprobar) |
| A4 | Botón de poción desactualizado | Los slots solo se refrescan por estamina o cooldown: al gastar la última poción de vida sigue activo. No se ve la cantidad y no hay línea en el registro |
| A5 | Botones sin turno | Se ven activos en turno enemigo; el clic en una skill se descarta en silencio |
| A6 | Sin teclas ni coste | La arena solo pinta nombre y cooldown. F y G no existen en el InputMap |
| A7 | Loadout vacío al empezar | `assign_skill` solo lo llama `LoadoutViewModel`, y la carga de partida restaura. Personaje nuevo = `LoadoutState` vacío (por comprobar) |

El jugador automático bebe «en turno, como acción gratuita» llamando él mismo a `Inventory.request_use_item()`; el juego no impone el «en turno».

### 2.3 Foco, Tab y ratón

- `UIButton` pone `FOCUS_ALL`. Tras un clic, Tab navega por la interfaz en vez de cambiar de objetivo. Confirmado en código.
- Por lo mismo, Espacio o Intro vuelven a pulsar el botón enfocado (por comprobar).
- **No se puede elegir objetivo con el ratón.** El controlador no tiene `request_target(id)`; solo `request_cycle_target()`, que usa el jugador automático (`sim_player.gd`) para apuntar a base de ciclar.

### 2.4 Legibilidad e información

- **Texto desactivado:** `#4A4640` sobre `#544023`, contraste ≈1,05:1. Invisible. Los 8 botones son `PRIMARY`.
- **Slots vacíos:** rectángulos sin texto.
- **Enemigos homónimos:** no se distinguen en el registro, y las fichas no tienen nombre. Las variantes débiles se llaman igual que las normales.
- **Daño del registro (nuevo):** `result["damage"]` es el daño previo a la mitigación y nunca se actualiza. El número flotante sí muestra el aplicado. Con evasión, el registro dice que el golpe entra. En ataques múltiples solo nombra al objetivo principal.
- **Fin de combate:** la ventana se destruye al instante; el golpe letal y la última huida no se ven.
- **HUD de exploración encima (nuevo, por comprobar con la captura):** `ExplorationHUD` está en la capa 5 y no se oculta en combate; «HP / ST / G» debería verse arriba a la izquierda.
- **Animaciones muertas:** `Combat` busca un hijo `AnimationController` en la ficha y no existe. No hay reacción al golpe, esquiva ni guardia; solo el gris al morir.
- **Números flotantes:** `MISS` sin `tr()`, tamaños y colores sueltos; en fichas escaladas salen desplazados.
- **RNG desde la UI (nuevo):** `damage_number.gd` usa `randf_range()` global. Ya hoy incumple la regla de no consumirlo; en el banco no se nota porque sin arena no se crean números.
- **Otros literales:** línea divisoria, pista del anillo y fondo del `.tscn`.

### 2.5 Accesos directos y contrato MVVM

| Sitio | Acceso |
|---|---|
| `combat_arena_panel.gd` | `Combat.damage_numbers_parent` (la View **escribe** en core), `Characters` (×2), `Inventory.request_use_item`, controlador por grupo |
| `combat_arena_panel.gd` y `EventBus` | **No accede.** La documentación dice que sí |
| `combat_hud.gd` | `Characters`, `Inventory`, `EventBus`, **pero es código muerto**: `combat_hud.tscn` no tiene el script asignado y no he visto referencias en los ficheros revisados |
| `CombatArenaViewModel` | Conecta a `Resources` directo; el comentario que lo justifica está obsoleto (`ResourceSystem` ya reenvía a `EventBus`) |

**`SLOT_KEYBIND_LABEL`** vive en `CombatHudViewModel` y lo usa el Loadout. La relación tecla↔slot está en tres sitios: esa constante, `skill_hotkeys` del controlador y `SLOT_INPUT_ACTION` del HUD muerto.

## 3. Qué información llega a la UI

| Información | ¿Llega? | Cómo / qué falta |
|---|---|---|
| Moral | Parcial | Solo líneas de registro al cambiar de estado; nada en la ficha |
| Huida enemiga | Sí | Ficha oculta con hueco, registro y cambio de objetivo |
| Huida del jugador | Parcial | Intento y fallo en el registro; no se ve que está pendiente; el éxito no da tiempo a leerse |
| Condiciones (aturdido, desarmado, sangrado, evasión, buffs) | Casi no | La VM no escucha `buff_applied`/`buff_expired`; solo hay línea cuando se pierde el turno |
| Guardia del jugador | Sí | Sube y baja en el registro |
| Guardia de IA | Parcial | Se anuncia al subir; **al perderla no** |
| Daño absorbido / evasión | No | Sin oyente de `damage_absorbed` ni `evasion_triggered` |
| Muerte | No en el registro | Ficha a 0 y gris |
| Protagonista caído / rescate | Casi no | Solo el texto del selector de orden |
| Compañero incapacitado | Casi no | Gris y texto del selector |
| Sorpresa, refuerzos, número de ronda, orden de turnos | No | Los refuerzos solo aparecen como fichas |
| Fallo de una acción del jugador | No | Vuelve a la selección sin aviso |
| Resultado del combate | No | `combat_result_ready` solo lo usa la telemetría |
| Órdenes de Mira | Sí | Selector, bloqueo con motivo y «sin efecto» (poco legible) |

## 4. Qué separar para el tablero

Hoy la posición de una ficha es su orden como hijo de un contenedor, y hay lógica core que depende del nodo visual.

| Acoplamiento actual | Separación necesaria |
|---|---|
| `Combat` crea números flotantes en un nodo que le pasa la View | `Combat` emite el hecho (atacante, objetivos, daño aplicado, grado, evadido, absorbido) y la UI lo dibuja. Arregla de paso el daño del registro |
| `Combat` localiza fichas por grupo = `entity_id` y lee su rectángulo, `modulate` y animaciones | La vista de arena resuelve `id → punto de anclaje` |
| `is_party` decide el contenedor | El ViewModel entrega combatientes (id, bando, estado) sin disposición |
| La View crea, coloca, escala y oculta fichas | Un componente «vista de arena» con contrato propio: `sync(combatientes)`, `anchor_for(id)`, `show_event(…)`, señal `combatant_clicked(id)` |
| El selector de orden se recoloca según el índice de la ficha | Sacarlo de la columna de fichas o anclarlo con `anchor_for(id)` |
| El objetivo solo se cicla con Tab | `request_target(id)` en el controlador; el tablero lo reutiliza |

La vista actual (dos columnas) sería la primera implementación; el tablero, la segunda, con su propio proveedor de posiciones. Registro, acciones y órdenes quedan fuera de ella.

**Pruebas afectadas:** `ia4b_test` (bloque F) lee `_tokens` y `_enemy_slots`, privados del panel. `ia3b_test` usa `CombatOrderSelector`. `combat_sim_runner` desconecta `SceneOrchestrator._on_combat_ended` por nombre: importa si cambia el cierre.

## 5. Decisiones antes de maquetar

| # | Decisión | Recomendación |
|---|---|---|
| D1 | **Alcance:** ¿solo ventana o también acciones del jugador? | **Incluir el modelo de acciones, en una subfase previa (25a):** teclas según loadout, un único punto de entrada en el controlador (`request_skill()`, que el jugador automático ya usa, más uno para pociones), `defend`/`flee` como `.tres` y loadout inicial desde datos. En los `.tres`, solo la declaración (nombre, tags), **sin coste ni cooldown**; `DefenseModule` y `EscapeModule` siguen igual. Sin esto se maqueta sobre botones que no dicen la verdad |
| D2 | **Poción** | Acción gratuita, solo en tu fase de selección, nunca caído, **una por turno**. El límite va en el punto de entrada, y `sim_player.gd` debe pasar por él en el mismo parche (hoy se lo saltaría) |
| D3 | **Vista intercambiable** | Sí, ya en este spike, incluido sacar de `Combat` los números y la búsqueda de fichas. No diseñar nada de casillas ni distancias todavía. La API que lee la IA no cambia, y los números dejan de usar el RNG global |
| D4 | **Resoluciones y topes** | 1152×648 mínimo, 1680×1050 referencia, 8 enemigos. **Dime qué significa «3 aliados»:** jugador + 2 (mi recomendación) o jugador + 3, que es lo que permite `MAX_PARTY_SIZE = 3`. Con 8 enemigos, repartir en más columnas antes que encoger (en Spike 8 elegiste encoger frente a scroll). Selector de orden **repetible por compañero** |
| D5 | **Información enemiga** | Estado aparente (sano / herido / malherido) en vez de PV exactos, condiciones visibles, moral y nombre numerado. La moral solo donde el perfil la tenga (bandidos y soldados; lobos, Mira y jugador no). Es lo mismo que «ve» la IA y `Combat` ya lo ofrece (`get_hp_state`, `get_visible_conditions`). La alternativa es conservar los números |
| D6 | **Fin de combate** | Resumen dentro de la ventana con «Continuar», a partir de `combat_result_ready`, también antes de Game Over. Hay que aplazar el cambio de escena: el estado ya es `VICTORY`/`DEFEAT` en ese momento y otros oyentes actúan en la misma emisión, así que el resumen debe trabajar sobre una copia. No mover el orden `combat_result_ready` → `combat_ended`, sin `await` posterior; sin arena o a escala de presentación 0 no espera clic. Dar un método público en `SceneOrchestrator`. Decidir ahí si el golpe letal cuenta para progresión |
| D7 | **Ratón y foco** | Clic en la ficha para elegir objetivo, Tab se mantiene, botones con `FOCUS_NONE` |
| D8 | **Limpieza** | Borrar `combat_hud.gd`/`.tscn` tras buscar referencias en todo el proyecto |

Orden propuesto: **25a** acciones → **25b** separación de la vista y eventos de combate → **25c** maquetas y rediseño → **25d** fin de combate.

## 6. Comprobaciones en partida

1. Loadout: asigna Golpe de poder al ataque 3 y pulsa 3. Esperado hoy: no lo lanza; en Output, «no está disponible».
2. Pulsa E con el slot de Defensa vacío. Esperado: el jugador defiende.
3. Con vida baja, pulsa la poción dos veces durante el turno enemigo. Esperado: se consumen las dos.
4. Compara la línea del registro con el número flotante contra un enemigo o aliado con armadura.
5. Partida nueva → primer combate sin abrir Loadout. Esperado: 8 botones vacíos.
6. Captura a 1152×648 con 8 enemigos (guarida alertada) y otra con 6 (bosque). Mira también la esquina superior izquierda.

## 7. Documentación que no coincide con el código

- `combat_hud.gd` figura como vivo en `estado_actual.md` y `athelia_referencia_sistemas.md`.
- «El panel accede a `EventBus`»: no lo hace.
- «Las teclas F y G muestran etiqueta»: en la arena no se muestra ninguna tecla.
- Documento de legado, §2.5: el jugador automático no emite `combat_action_requested`; llama a `request_skill()` y `request_cycle_target()` del controlador, que es quien la emite.
- Documento de legado, §3: en `test/` veo **14** pruebas `ia*_test.tscn`, no 15.
- Documento de legado, §7: los dos parches de `estado_actual.md` ya están aplicados.

## 8. Lo que impone o aporta el legado de la IA

### 8.1 Reglas para todo el spike

| Regla | Comprobación en código |
|---|---|
| La UI no consume el RNG global ni el de IA | **Hoy se incumple** en `damage_number.gd` |
| Las esperas respetan `GameLoop.presentation_time_scale` | El ejecutor lo pone a 0 desde sus datos |
| El combate funciona sin arena | **Confirmado:** el ejecutor solo instancia `SCENE_COMBAT` |
| No cambiar firma ni contenido de la API pública de `Combat` que lee la IA | Si cambia, sube `AI_VERSION` y se repite la línea base |
| Orden `combat_result_ready` → `combat_ended` | Afecta a D6 |

La IA no anuncia intenciones: decide y actúa en el mismo momento, así que la maqueta no puede prometer un aviso de «va a atacar». El selector de orden no debe prometer que `protect` protege.

### 8.2 `defend` y el jugador automático

- El bot **ya usa** `skill.combat.defend` como reserva: está en `SPECIAL_ACTIONS` y se da por disponible sin mirar `Skills`.
- Si el 25a le pone coste o cooldown, o lo saca de `SPECIAL_ACTIONS`, cambia la conducta de la reserva. Con coste 0 y sin cooldown debería quedar igual (por comprobar).
- Huir: la política tiene `flee: false`.

### 8.3 Criterio de aceptación por subfase

- Pasar `.\test\run_ia_tests.ps1` completo al cerrar cada subfase.
- Tras 25a, repetir `c5_chain` (cadena, N = 300, semillas 1000..1299, `attack_weakest`; referencia 79,0 % y 12,2 rondas). Si las reglas quedan equivalentes para el bot, espero el mismo resultado; una desviación hay que explicarla antes de seguir.
- `config_hash` puede cambiar al añadir los `.tres`; entonces se comparan desenlaces y se anota.
- En 25b y 25c (solo UI) no debe moverse ni un número.
- Reescribir el bloque F de `ia4b_test` contra el contrato nuevo de la vista y adaptar `ia3b_test` si el selector pasa a ser por compañero.
- IA-6 sigue pospuesta: este spike no afina nada de la IA.

# Spike 25 — Rediseño de la ventana de combate: informe de cierre

**Fecha de cierre:** 2026-12-08. Plan y detalle por subfase: `docs/spike_25_plan.md`.

## Resultado

La ventana de combate pasa a un tablero 18×10 a pantalla completa con paneles flotantes, sobre un contrato de vista propio, y el combate termina en un resumen con «Continuar» que incluye el botín. Las reglas de combate no cambian: la serie `c5_chain_25c` es idéntica a la de 25a/25b (238/300).

| Subfase | Qué entrega |
|---|---|
| 25a | Teclas según el loadout, entrada única en el controlador, `defend` y `flee` como `.tres` sin coste |
| 25b | `Combat` emite hechos (`combat_feedback`); contrato de la vista de arena; `request_target(id)` |
| 25c | Ventana nueva (maqueta A): tablero, fichas, estados, botones con icono y tecla, registro plegable |
| 25d | Resumen de fin de combate con «Continuar» (victoria, huida y derrota), método público `SceneOrchestrator.continue_after_combat()` y bloqueo de entrada con el resumen abierto |
| 25e | Botín como datos en el resumen: tirada en core, «Recoger» y «Recoger todo», sin bolsas de mundo |

## Decisiones de Fernando

D1 acciones primero; D2 pociones solo en el turno del jugador, una por turno; D6 resumen con «Continuar»; botín: tirada al terminar la victoria, lo no recogido se pierde, sin límite de mochila por ahora, oro como línea más; grupo de protagonista y 2 compañeros; término **«estamina»** en toda la interfaz.

## Validación

- 15 pruebas en `.\test\run_ia_tests.ps1`, todas con 0 fallos y 0 errores de script (`ia25e` 27 OK; el resto, con los recuentos de IA-0c a IA-5a).
- Partidas: victoria con escena narrativa (continúa tras «Continuar»), huida (vuelta al pueblo; teclas de exploración y F9 bloqueadas con el resumen abierto), derrota (resumen y Game Over), compañero caído («se levanta con 1 de vida»), mejora de habilidad en el resumen, ventana de 1152×648, y botín con «Recoger todo», «Recoger» por línea y «Continuar».

## Lecciones

- `set_anchors_preset` conserva el tamaño actual del control: si aún no tiene tamaño (recién creado) queda en 0 y cuelga en su esquina. Para llenar el padre, `set_anchors_and_offsets_preset`.
- Los `class_name` y CSV nuevos no existen para Godot hasta abrir el editor una vez; sin ello las pruebas que usan esas clases fallan con errores que parecen del código.
- Quitar una espera de presentación (resumen) del flujo del orquestador exige consumir de forma síncrona lo que `GameLoop` vacía justo después de emitir (la escena de victoria pendiente).
- Un recurso cargado del registro se comparte: escribir en él (la tabla de botín en `loot_bag_01`) afecta a todos sus usuarios. Resolver como datos evita el problema.
- La tirada de azar de una recompensa vive en core, nunca en la vista: la vista solo lee el resultado.

## Pendientes

Los de `docs/spike_25_plan.md`: golpe letal sin marca de progresión, lista de objetivos ante refuerzos, `damage_number.tscn` sin uso, pociones que muestran «Usada», sección de mejoras sin línea «Ninguna», y límites del botín (sin tope de mochila, una sola tabla, refuerzos sin botín, sin botín sin arena). Sin registrar en partida: el caso de 8 enemigos a 1152×648.

## Documentación de cierre

Actualizada el 2026-12-08: `athelia_historial_spikes.md`, `athelia_referencia_sistemas.md`, `athelia_ui_architecture.md`, `athelia_lecciones_tecnicas.md` y `estado_actual.md`.

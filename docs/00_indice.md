# Athelia — Índice y reglas de oro

RPG narrativo 2D (Godot 4.8, Forward Plus, GDScript) con motor de escenas
narrativas/interactivas y reglas inspiradas en RuneQuest. Aventura piloto:
«Los Telmori». Este fichero es lo primero que se lee en cada chat.

## Qué fichero consultar según la tarea

| Tarea | Fichero |
|---|---|
| Qué hay hoy y qué toca hacer (spike en curso, pendientes) | `estado_actual.md` |
| Autoloads, GameLoop, combate, narrativa, guardado | `athelia_referencia_sistemas.md` |
| Crear o tocar una pantalla (MVVM, antipatrones, DS) | `athelia_ui_architecture.md` |
| Componentes del Design System (cómo se montan) | `README.md` |
| Dónde vive cada fichero | `athelia_estructura_carpetas.md` |
| Un bug raro de GDScript/Godot/datos | `athelia_lecciones_tecnicas.md` |
| Por qué se decidió algo / qué pasó en un spike | `athelia_historial_spikes.md` e informes `docs/spike_N.md` (bajo demanda) |
| Pantalla de creación de personaje (Spike 26, cerrado) | `docs/creacion_personaje_spec.md` (spec vigente, puesta al día con el código; §15 resume los cambios) e informes `docs/creacion_personaje_26a/26b/26c_informe.md` y `docs/creacion_personaje_informe.md` (cierre) |
| Creación por profesiones, armas y técnicas (Spikes 28-30, cerrados) | `docs/creacion_personaje_diseno_barbaro.md` (diseño vigente), `docs/profesiones_multiplicadores.md`, `docs/profesiones_tablas_armas.md` e informes `docs/spike_28.md`, `spike_29.md` y `spike_30.md` (este último con el banco por profesión y las propuestas de equilibrio) |
| Rediseño de la ventana de combate (Spike 25) | `docs/spike_25_fase0.md` (hallazgos) |
| IA de combate: contrato y diseño | `ia_combate_spec_v1_7_1.md` (spec vigente) y `ai_changelog.md` (versiones de `AI_VERSION`) |
| IA de combate: banco de pruebas y ajustes de IA-5 | `docs/ia_combate_ia5a_informe.md`; como el resto de specs e informes de IA-0 a IA-5, solo está en el repo (resumen en el historial) |

Si la tarea necesita un fichero que no está en el proyecto, pídemelo y lo adjunto.

**Ficheros citados que no existen** (ni en el repo ni en local, 2026-12-30; no pedirlos): `ia_combate_ia5c_informe.md`, `ia_combate_legado_para_rediseno.md`, `movimiento_m1b_spec.md`, `habilidades_27c_informe.md` y `spike_25e_fase0.md`. Si otro documento los cita, usar su resumen o comprobar el código.

## Estructura del proyecto

`core/` (sistemas sin UI) · `ui/` (pantallas MVVM y `design_system/`) ·
`scenes/` · `data/` (`.tres` y JSON, por aventura) · `localization/` (CSV) ·
`docs/` · `test/`. Main Scene: `res://ui/main_menu/main_menu_screen.tscn`.

## Reglas de oro

1. **Data-driven:** la lógica de contenido vive en datos (JSON/`.tres`), no en código.
2. **MVVM en UI:** la View no toca sistemas core; el ViewModel es hijo de la View y habla por `changed(reason)`. Una razón nueva de `changed` lleva su caso en la View en el mismo cambio.
3. **Comunicación por `EventBus`** o API pública; nunca acceso a privados de otro sistema.
4. **Pantallas anidables** exponen `closed`; quien las instancia hace `queue_free()`.
5. **Nodos por nombre único (`%`)**; nada depende del nombre del nodo raíz.
6. **Tokens:** sin `Color(...)` ni tamaños de fuente sueltos (`UITokens`). Superficies/bordes/texto → `BG_*`/`BORDER_*`/`TEXT_*`; marca/recursos/slots → `COLOR_*`.
7. **Texto:** todo con `tr()` y clave `PANTALLA_ELEMENTO`. Un `.csv` nuevo necesita alta manual en Project Settings → Localization; campos con comas entrecomillados; columnas `id,en,es` (excepto `menus.csv`: `id,es,en`).
8. **Layout:** anclas y fracciones; mínimo 1152×648, referencia de diseño 1680×1050; sin estiramiento.
9. **GDScript:** `new()` a secas dentro de un `class_name` (nunca autorreferencia); enum de estados nunca `SceneState`; tipado explícito con `.get()`; campo nuevo en data class = declaración + `from_dict()` + registry que lo lea, en el mismo cambio.
10. **Transiciones de `GameState`** nuevas: comprobar `VALID_STATE_TRANSITIONS`.

## Flujo de trabajo por spike

Fase 0 (comprobar el código real con búsquedas, no fiarse de la spec) →
maqueta de 2-3 layouts → implementación → validación en partida real →
informe de cierre en `docs/`. Parches: bloques buscar → sustituir, el ancla
debe aparecer una sola vez.

## Al cerrar un spike (para que la documentación no crezca)

- `athelia_historial_spikes.md`: un párrafo por spike + enlace al informe. Sin changelog final.
- `athelia_referencia_sistemas.md` y `athelia_ui_architecture.md`: se edita el estado actual en su sitio; nunca se apilan «Última actualización anterior».
- `athelia_lecciones_tecnicas.md`: solo lecciones nuevas, con su spike de origen.
- `estado_actual.md`: se actualiza la tabla y los pendientes.

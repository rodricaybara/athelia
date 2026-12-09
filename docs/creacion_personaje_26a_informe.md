# Athelia — Character Creation, fase 26a: informe

*2026-12-09. Core mínimo y ViewModel, sin UI. Spec: `docs/creacion_personaje_spec.md` §3-§6.*

## Cambios y ficheros

| Fichero | Cambio |
|---|---|
| `core/characters/attribute_resolver.gd` | Ayudante `_evaluate_linear_combination(formula, attributes: Dictionary)`; `_resolve_linear_combination()` lo usa (lee del estado solo los atributos de la fórmula). Nuevas estáticas públicas: `resolve_from_attributes()`, `list_derived_ids()`, `get_formula_attributes()`. `resolve()` y fórmulas intactos. |
| `core/adventures/adventure_starter.gd` | `read_adventure(id) -> Dictionary` (`{}` + `push_error` si falla); `apply()` la reutiliza. |
| `ui/character_creation/character_creation_viewmodel.gd` | `roll_number`, `can_reroll()`, `get_derived_preview()`, `get_attribute_info()`, `get_summary_data()`, `request_back_to_assigning()` (razón `"assigning"`). Lee `data/ui/character_creation.json` (`ui_config_path` inyectable en pruebas). |
| `data/ui/character_creation.json` | Nuevo: `derived_order` y `hidden_derived` (§6). |
| `test/test_character_creation_viewmodel.gd` | Reescrito (formato del runner) + `test/ia26a_test.tscn` (escena nueva que lo ejecuta). |
| `docs/athelia_referencia_sistemas.md` | API nueva documentada (resolver, starter, Character Creation). |

## Pruebas

**Ejecutadas por Fernando (2026-12-09):** `ia26a` = 108 OK, 0 fallos, errores de script 0; el runner completo está en verde (16 pruebas, 0 fallos).
Cubren: estado inicial (open() no tira), `roll_number`/`can_reroll`, `request_back_to_assigning`, `resolve_from_attributes` vs `resolve()` (6 atributos fijos, todos los derivados), consultas del resolver, `read_adventure`, `get_derived_preview` (pendiente/valor/missing/liberar), orden y ocultos por configuración, `get_attribute_info` (incluye INT con skills y CAR sin efecto), `get_summary_data` (copias, 8 skills, 5 piezas, 50 de oro) y confirmación (kit de 8 skills por `Skills.has_skill`, equipo, limpieza).
Provoca a propósito 5 advertencias y 1 error (ver cabecera de la prueba); el resto de avisos del Depurador (`skill_roller`, `save_system`, `modifier_applicator`) son anteriores a esta fase.

## Desviaciones de la spec

1. **INT no es «sin efecto»**: tiene 3 skills del kit (percepción, rastrear, buscar). Solo CAR queda vacío. Afecta al criterio de validación de §11 (26b), no al contrato.
2. **Prueba en el runner**: el runner solo ve `ia*_test.tscn`; se añadió `ia26a_test.tscn` apuntando al `.gd` actualizado. Se conserva `test_character_creation_viewmodel.tscn` (F6).
3. `apply()` devuelve `false` también con un JSON de aventura `{}` (antes seguía adelante); caso irreal.
4. Si `character_creation.json` falla, el ViewModel da `push_error` y muestra todos los derivados con fórmula (incluidos los de armadura) en el orden del resolver.

## Pendientes

- 26b: caso `"assigning"` en la View; claves CSV de `CC_DERIVED_<ID>`; la View hace la tirada automática tras `open()`.
- Subir `docs/athelia_referencia_sistemas.md` actualizado al proyecto de Claude.

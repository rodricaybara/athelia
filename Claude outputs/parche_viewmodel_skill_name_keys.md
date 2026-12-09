# Parche — `ui/character_creation/character_creation_viewmodel.gd`

Cambio aditivo en `get_attribute_info()`: añade `skill_name_keys` (`{skill_id: SkillDefinition.name_key}`); `derived_ids` y `skill_ids` no cambian.
Cada ancla aparece una sola vez en el fichero.

## 1. Comentario

BUSCAR:
```
## Qué depende de un atributo: { derived_ids, skill_ids }.
##   derived_ids → derivados visibles cuya fórmula contiene el atributo.
##   skill_ids   → skills del kit de player_new cuyos attribute_weights lo contienen (peso > 0).
```
SUSTITUIR:
```
## Qué depende de un atributo: { derived_ids, skill_ids, skill_name_keys }.
##   derived_ids     → derivados visibles cuya fórmula contiene el atributo.
##   skill_ids       → skills del kit de player_new cuyos attribute_weights lo contienen (peso > 0).
##   skill_name_keys → { skill_id: SkillDefinition.name_key } de esas skills (la View hace tr()).
```

## 2. Inicio de la función

BUSCAR:
```
	var skill_ids: Array[String] = []
	if not attr_id in ALL_ATTRIBUTES:
		push_warning("[CharacterCreationViewModel] get_attribute_info(): atributo desconocido: %s" % attr_id)
		return {"derived_ids": derived_ids, "skill_ids": skill_ids}
```
SUSTITUIR:
```
	var skill_ids: Array[String] = []
	var skill_name_keys: Dictionary = {}
	if not attr_id in ALL_ATTRIBUTES:
		push_warning("[CharacterCreationViewModel] get_attribute_info(): atributo desconocido: %s" % attr_id)
		return {"derived_ids": derived_ids, "skill_ids": skill_ids, "skill_name_keys": skill_name_keys}
```

## 3. Final de la función

BUSCAR:
```
			skill_ids.append(skill_id)
	return {"derived_ids": derived_ids, "skill_ids": skill_ids}
```
SUSTITUIR:
```
			skill_ids.append(skill_id)
			skill_name_keys[skill_id] = skill_def.name_key
	return {"derived_ids": derived_ids, "skill_ids": skill_ids, "skill_name_keys": skill_name_keys}
```

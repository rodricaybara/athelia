extends RefCounted

## CreationDriver — Spike 30c. Completa las elecciones de CharacterCreationViewModel con sus
## propias intenciones públicas, para las pruebas que solo necesitan un personaje completo.
## Sin class_name (se usa con preload).

const CHOOSING: int = CharacterCreationViewModel.CreationState.CHOOSING


## Del paso en curso hasta el resumen. `profession_id` vacío = la primera profesión.
## `picks`: {step_id: option_id} para forzar una opción en un paso concreto.
static func complete(vm: CharacterCreationViewModel, profession_id: String = "", picks: Dictionary = {}) -> void:
	var guard: int = 0
	while vm.state == CHOOSING and guard < 30:
		guard += 1
		var view: Dictionary = vm.get_choice_view()
		var step_id: String = view["step_id"]
		match step_id:
			CharacterCreationViewModel.STEP_ORIGIN:
				vm.request_select_origin(_pick(view, step_id, picks))
			CharacterCreationViewModel.STEP_PROFESSION:
				var wanted: String = profession_id if profession_id != "" else _pick(view, step_id, picks)
				vm.request_select_profession(wanted)
				for choice: Dictionary in vm.get_choice_view()["weapon_choices"]:
					var chosen_id: String = str(picks.get(choice["id"], choice["options"][0]["id"]))
					vm.request_select_weapon_choice(choice["id"], chosen_id)
			CharacterCreationViewModel.STEP_TECHNIQUES:
				var technique_view: Dictionary = view["techniques"]
				for option: Dictionary in technique_view["options"]:
					if vm.get_choice_view()["techniques"]["chosen"] >= technique_view["count"]:
						break
					if not option["selected"]:
						vm.request_toggle_technique(option["id"])
			_:
				vm.request_select_experience(step_id, _pick(view, step_id, picks))
		vm.request_next_step()


static func _pick(view: Dictionary, step_id: String, picks: Dictionary) -> String:
	if picks.has(step_id):
		return str(picks[step_id])
	return str((view["options"] as Array)[0]["id"])

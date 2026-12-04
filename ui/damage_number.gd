extends Label
class_name DamageNumber

## DamageNumber - Label flotante que muestra daño
## Se auto-destruye después de la animación
##
## Uso:
##   var dmg_num = DamageNumber.instantiate()
##   dmg_num.setup(damage, position, is_critical)
##   add_child(dmg_num)

# ============================================
# CONFIGURACIÓN
# ============================================

## Duración de la animación (segundos)
const ANIMATION_DURATION: float = 0.8

## Altura que sube el número
const FLOAT_HEIGHT: float = 60.0

## Spike 25b — desvío lateral cíclico: la interfaz no consume ningún RNG.
const SIDE_OFFSETS: Array[float] = [-16.0, 8.0, -8.0, 16.0, 0.0]

static var _offset_index: int = 0


# ============================================
# SETUP
# ============================================

## Configura el damage number antes de mostrarlo
func setup(damage: float, spawn_pos: Vector2, is_critical: bool = false, is_heal: bool = false, is_miss: bool = false, miss_key: String = "COMBAT_FEEDBACK_MISS") -> void:
	# Posición inicial
	global_position = spawn_pos
	
	# Configurar texto
	if is_miss:
		text = tr(miss_key)
		modulate = UITokens.COLOR_DAMAGE_MISS
		add_theme_font_size_override("font_size", UITokens.FONT_SIZE_DAMAGE_MISS)
	elif is_heal:
		text = "+%.0f" % damage
		modulate = UITokens.COLOR_DAMAGE_HEAL
		add_theme_font_size_override("font_size", UITokens.FONT_SIZE_DAMAGE)
	elif is_critical:
		text = "%.0f!" % damage
		modulate = UITokens.COLOR_DAMAGE_CRITICAL
		add_theme_font_size_override("font_size", UITokens.FONT_SIZE_DAMAGE_CRITICAL)
	else:
		text = "%.0f" % damage
		modulate = UITokens.COLOR_DAMAGE_NORMAL
		add_theme_font_size_override("font_size", UITokens.FONT_SIZE_DAMAGE)
	
	# Centrar el texto
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	
	# Outline para mejor visibilidad
	add_theme_color_override("font_outline_color", UITokens.COLOR_TEXT_OUTLINE)
	add_theme_constant_override("outline_size", UITokens.TEXT_OUTLINE_SIZE)
	
	# Iniciar animación
	_animate()


## Animación de float + fade
func _animate() -> void:
	var tween = create_tween()
	tween.set_parallel(true)  # Ejecutar tweens en paralelo
	
	# Movimiento hacia arriba
	tween.tween_property(
		self,
		"position:y",
		position.y - FLOAT_HEIGHT,
		ANIMATION_DURATION
	).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	
	# Fade out (empezar a 0.5s para que dure más visible)
	tween.tween_property(
		self,
		"modulate:a",
		0.0,
		ANIMATION_DURATION * 0.6
	).set_ease(Tween.EASE_IN).set_delay(ANIMATION_DURATION * 0.4)
	
	# Pequeño movimiento lateral para que no se solapen
	var side_offset: float = SIDE_OFFSETS[_offset_index]
	_offset_index = (_offset_index + 1) % SIDE_OFFSETS.size()
	tween.tween_property(
		self,
		"position:x",
		position.x + side_offset,
		ANIMATION_DURATION
	).set_ease(Tween.EASE_OUT)
	
	# Auto-destruirse al terminar
	tween.tween_callback(_on_animation_finished).set_delay(ANIMATION_DURATION)


## Callback cuando termina la animación
func _on_animation_finished() -> void:
	queue_free()

extends Node
## Filtro de post-proceso CRT a pantalla completa.
##
## Crea un CanvasLayer en la capa 200 (por encima del HUD, capa 10) con un
## ColorRect de pantalla completa que lee SCREEN_TEXTURE y aplica:
## oscurecimiento, viñeteado, líneas de escaneo, aberración cromática,
## ruido de estática y parpadeo del tubo. Todo se construye por código,
## coherente con el resto del proyecto (ver shaders/crt_filter.gdshader).
##
## Se añade como hijo de Main en scripts/main.gd.

const CrtShader = preload("res://shaders/crt_filter.gdshader")

var canvas_layer: CanvasLayer
var rect: ColorRect
var material: ShaderMaterial

## Si el filtro está activo. Se puede cambiar en cualquier momento.
var enabled: bool = true:
	set(value):
		enabled = value
		if material != null:
			material.set_shader_parameter("enabled", float(value))

## Oscurecimiento adicional aplicado sobre la imagen (0.0 = sin cambio, 1.0 = negro).
## A 0.0 para que los focos iluminen de verdad y la oscuridad venga de la falta de luz.
var darken: float = 0.0:
	set(value):
		darken = value
		if material != null:
			material.set_shader_parameter("darken", value)

## Intensidad del viñeteado (esquinas oscuras).
var vignette: float = 0.35:
	set(value):
		vignette = value
		if material != null:
			material.set_shader_parameter("vignette", value)

## Fuerza de las líneas de escaneo.
var scanlines: float = 0.22:
	set(value):
		scanlines = value
		if material != null:
			material.set_shader_parameter("scanlines", value)

## Aberración cromática (separación de canales RGB hacia los bordes).
var chromatic_aberration: float = 0.004:
	set(value):
		chromatic_aberration = value
		if material != null:
			material.set_shader_parameter("chromatic_aberration", value)

## Ruido de estática.
var noise: float = 0.02:
	set(value):
		noise = value
		if material != null:
			material.set_shader_parameter("noise", value)

## Parpadeo del tubo.
var flicker: float = 0.015:
	set(value):
		flicker = value
		if material != null:
			material.set_shader_parameter("flicker", value)


func _ready() -> void:
	# Capa superior: se dibuja después de la escena 3D y del HUD (capa 10),
	# así que SCREEN_TEXTURE ya contiene todo lo anterior.
	canvas_layer = CanvasLayer.new()
	canvas_layer.layer = 200
	canvas_layer.name = "CrtFilter"
	add_child(canvas_layer)

	# ColorRect a pantalla completa (se reajusta solo con los anclajes) que no
	# intercepta el ratón. CanvasItem.material sirve para el shader.
	rect = ColorRect.new()
	rect.name = "CrtRect"
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas_layer.add_child(rect)

	material = ShaderMaterial.new()
	material.shader = CrtShader
	material.set_shader_parameter("enabled", 1.0 if enabled else 0.0)
	material.set_shader_parameter("darken", darken)
	material.set_shader_parameter("vignette", vignette)
	material.set_shader_parameter("scanlines", scanlines)
	material.set_shader_parameter("chromatic_aberration", chromatic_aberration)
	material.set_shader_parameter("noise", noise)
	material.set_shader_parameter("flicker", flicker)
	rect.material = material

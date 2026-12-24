shader_type canvas_item;
render_mode blend_disabled, unshaded;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;

// Filtro de post-proceso CRT a pantalla completa.
// Lee screen_texture (todo lo dibujado debajo: escena 3D + HUD) y aplica
// oscurecimiento, viñeteado, líneas de escaneo, aberración cromática, ruido
// de estática y parpadeo del tubo. Todos los parámetros se ajustan desde
// crt_filter.gd mediante set_shader_parameter.

uniform float enabled : hint_range(0, 1) = 1.0;
uniform float darken : hint_range(0, 1) = 0.0;
uniform float vignette : hint_range(0, 1) = 0.35;
uniform float vignette_roundness : hint_range(0.5, 3.0) = 1.2;
uniform float scanlines : hint_range(0, 1) = 0.22;
uniform float scanline_speed : hint_range(0, 20) = 2.0;
uniform float chromatic_aberration : hint_range(0, 0.05) = 0.004;
uniform float noise : hint_range(0, 0.1) = 0.02;
uniform float flicker : hint_range(0, 0.05) = 0.015;
uniform float flicker_speed : hint_range(0, 20) = 3.0;

// Godot no permite 'return' dentro de fragment(): se resuelve con un if/else.
void fragment() {
	vec3 color;

	if (enabled < 0.5) {
		// Filtro desactivado: se muestra la imagen tal cual.
		color = texture(screen_texture, SCREEN_UV).rgb;
	} else {
		vec2 uv = SCREEN_UV;
		vec2 tam = 1.0 / SCREEN_PIXEL_SIZE;

		// Aberración cromática: separa levemente los canales rojo y azul hacia los bordes.
		float desplaz = chromatic_aberration * (2.0 * distance(uv, vec2(0.5)) - 1.0);
		color.r = texture(screen_texture, uv + vec2(desplaz, 0.0)).r;
		color.g = texture(screen_texture, uv).g;
		color.b = texture(screen_texture, uv - vec2(desplaz, 0.0)).b;

		// Oscurecimiento general del juego.
		color *= 1.0 - darken;

		// Líneas de escaneo horizontales que se desplazan suavemente.
		float scan = sin(uv.y * tam.y * 1.5 + TIME * scanline_speed * 6.0);
		scan = (scan + 1.0) * 0.5;
		color *= 1.0 - scanlines * pow(scan, 4.0);

		// Franjas oscuras periódicas del tubo CRT.
		float fila = mod(uv.y * tam.y * 0.5, 1.0);
		color *= 1.0 - 0.12 * smoothstep(0.88, 1.0, fila);

		// Viñeteado: esquinas más oscuras, centro más brillante.
		vec2 centro = vec2(0.5);
		float dist = distance(uv, centro);
		float vi = 1.0 - clamp(dist * vignette_roundness * 1.5 - 0.2, 0.0, 1.0) * vignette;
		color *= vi;

		// Ruido de estática y parpadeo tenue del tubo.
		vec2 uv_ruido = uv * 3.0 + vec2(TIME * flicker_speed, 0.0);
		float n = fract(sin(dot(uv_ruido, vec2(12.9898, 78.233))) * 43758.5453);
		color += noise * n * (color + 0.05);

		float parp = 1.0 + (fract(TIME * flicker_speed) - 0.5) * flicker;
		color *= parp;
	}

	COLOR = vec4(color, 1.0);
}

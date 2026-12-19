# Operación Sombra Silenciosa

Prototipo original de sigilo en 3D con vista cenital, hecho con **Godot 4.7**.
Infíltrate en el Depósito Kestrel, roba la tarjeta de acceso, abre la puerta de seguridad
y llega a la extracción sin que salte la alarma.

## Ejecutar
1. Instala Godot 4.7 (versión estándar, no .NET).
2. Abre Godot → *Importar* → selecciona `project.godot` → pulsa **F5**.
   O desde terminal: `godot --path .`

Test automático: `godot --headless --path . --fixed-fps 60 -s res://tests/smoke_test.gd`

Galería de modelos (personajes y armas): `godot --path . res://scenes/model_gallery.tscn`
(o abre `scenes/model_gallery.tscn` en el editor y pulsa F6).

## Controles
| Tecla | Acción |
|---|---|
| WASD / flechas | Moverse |
| Shift | Correr (pasos más ruidosos) |
| C / Ctrl | Agacharse (lento y silencioso; las cajas bajas te cubren) |
| Z | Tumbarse / arrastrarse (muy lento, silencioso y casi invisible de lejos) |
| V | Vista en primera persona (mira con ratón o WASD; no te desplazas) |
| Empujar contra un muro | Apoyarse de espaldas: te mueves de lado y la cámara se pone en la esquina |
| Q | Golpear una pared cercana para atraer a un guardia |
| E / Espacio | Neutralizar a un guardia por la espalda |
| Rueda del ratón | Zoom |
| Esc / P | Pausa |
| R | Reiniciar |
| H | Mostrar/ocultar ayuda |

## Consejos
- Los conos del suelo muestran lo que ve cada enemigo: azul = tranquilo,
  amarillo = sospecha, rojo = alerta.
- Las zonas oscuras te hacen mucho más difícil de detectar.
- Tus pasos hacen ruido: de pie, los guardias cercanos los oyen (la onda en el suelo
  muestra hasta dónde llegan). Agachado o tumbado no te oyen.
- Durante la alerta el radar no funciona y no puedes extraerte: escóndete hasta que
  termine la evasión.

Documentación técnica y estado del proyecto: [AGENTS.md](AGENTS.md).

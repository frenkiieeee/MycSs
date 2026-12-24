# 024 Capas de personalización del notch y de la isla

Estado: hecho

## Objetivo
Que cada uno arme su notch por capas y que las pantallas sin notch (la isla) puedan tener las suyas.

## No objetivos
- Editor visual por arrastre.
- Valores propios de la isla para tamaños, widgets, avisos o indicadores.

## Datos
Ajustes en `UserDefaults`. Los de la isla viven con el prefijo `island.`; `SettingsStore` los lee cuando la sección tiene valores propios (`NotchSection`), así que las propiedades de `AppSettings` no cambian. Las vistas usan `NotchGeometry.settings` (`AppSettings.shared` o `.island`) y el entorno `notchSettings`.

## Interfaz
- Notch, Aspecto, «Formato»: se edita el notch o la isla; en la isla, cada sección (aspecto, contenido, movimiento) sigue al notch hasta activar valores propios.
- Aspecto: color de acento propio, color de fondo, degradado, borde, resplandor, textura y sombra.
- Contenido: qué va a cada lado del notch cerrado y tamaño del texto.
- Aperturas nuevas: gota, desplegar y zoom. Solo cambian el tamaño de la forma.
- Estilos nuevos: Neón, Retro y Aurora.

## Permisos y riesgos
Ninguno. En reposo el notch sigue negro y los colores se oscurecen para que el texto se lea. `NotchMotion.settings` es el de la última pantalla dibujada o apuntada: con notch e isla a la vez, una animación iniciada por el modelo puede usar el movimiento del otro.

## Verificación
`./scripts/verify.sh` (herencia de la isla), `--settings-snapshot`, `./scripts/verify.sh --notch` y `--notch-look=neon|retro|aurora`. A ojo en una pantalla sin notch o con `--no-notch`.

## Preguntas abiertas

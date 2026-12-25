# 029 Pantalla completa, apps excluidas y gestos

Estado: hecho

## Objetivo
Que el notch no estorbe cuando una app ocupa toda la pantalla, y que se pueda cambiar de canción y de volumen deslizando dos dedos sobre él.

## No objetivos
Detectar juegos que simulan la pantalla completa con una ventana normal (para eso está la lista de apps). Gestos de tres dedos o con el ratón.

## Datos
- Pantalla completa: `SLSCopyManagedDisplaySpaces` dice qué Space se ve en cada pantalla; el tipo 4 es pantalla completa. Se mira al cambiar de Space o de app (`NSWorkspace`), no con un temporizador.
- App delante: `NSWorkspace.frontmostApplication`, contra la lista `notchExcludedApps`.
- Gestos: los eventos de scroll que recibe `ScrollCatcher`; `SwipeTracker` decide la dirección y cuánto. El volumen va por `SystemAudio`, el brillo por `DisplayBrightness`.

## Interfaz
**Notch, «Sistema»**
- «En pantalla completa»: Visible, Solo al señalar (por defecto) u Oculto. Se aplica solo a la pantalla que tiene la app a pantalla completa.
  - Solo al señalar: en reposo no se ve nada (ni portada, ni isla, ni título); se abre al señalarlo, y los avisos y el volumen siguen saliendo un momento.
  - Oculto: no hay notch en esa pantalla. Si no queda ninguno visible, las teclas de volumen y los avisos vuelven a ser los de macOS.
- «Ocultar con estas apps»: lista con icono. Mientras una está delante, no hay notch en ninguna pantalla.

**Notch, «Música», «Gestos»** (dos dedos sobre la música del notch abierto o sobre el notch cerrado)
- A los lados: cambiar de canción (por defecto), cambiar de reproductor o nada. Un paso por gesto.
- Arriba y abajo: volumen (por defecto), brillo o nada. Sigue a los dedos, con el indicador y un toque del trackpad en cada paso.
- En el calendario, a los lados sigue moviendo los días.

## Permisos y riesgos
Ninguno nuevo. `SLSCopyManagedDisplaySpaces` es privada: si falta, el notch se queda visible como hasta ahora. Cambia un comportamiento por defecto (antes seguía visible en pantalla completa): va en el changelog.

## Verificación
- `--selftest-pure`: qué se ve en cada combinación, lectura de los Spaces con datos de muestra, y `SwipeTracker` (ejes, umbral, un paso por gesto, inercia ignorada).
- `./scripts/verify.sh --notch`: desliza de verdad sobre la portada y sobre el notch cerrado, y simula la pantalla completa.
- A mano: un vídeo a pantalla completa, con una y con dos pantallas.

## Preguntas abiertas

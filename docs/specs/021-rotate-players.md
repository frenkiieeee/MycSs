# 021 Cambiar de reproductor con la portada

Estado: hecho

## Objetivo
Con más de un reproductor con algo (por ejemplo YouTube en el navegador y Spotify), pulsar la portada (disco) pasa el control al siguiente, sin abrir menús.

## No objetivos
- Pausar o reanudar nada: solo cambia a quién mandan los controles y qué se muestra.
- Rotar entre varias pestañas del mismo navegador.

## Datos
`PlayerHub.availableSources` y `cycleSource()` (spec 014), que ya existen. El elegido queda fijado hasta que se quede sin nada o se rote otra vez.

## Interfaz
- La portada entera es el botón, en el notch abierto y en el cerrado, solo si hay más de un reproductor. Con uno solo, un clic en el cerrado abre como siempre.
- Al pulsar, la portada gira una vuelta. En el cerrado el notch se ensancha un momento con el nombre del nuevo reproductor; en el abierto aparece una etiqueta con icono y nombre sobre la portada.
- Puntos bajo la portada: uno por reproductor con algo, encendido el activo.
- Con apertura al pasar el puntero, estar sobre la portada cerrada retrasa la apertura para dar tiempo a pulsarla.

## Permisos y riesgos
Ninguno nuevo.

## Verificación
`./scripts/verify.sh` y `./scripts/verify.sh --notch`, que pulsa la portada con dos reproductores simulados. A mano: Spotify y YouTube sonando a la vez; ninguno se pausa.

## Preguntas abiertas

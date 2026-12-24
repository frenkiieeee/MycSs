# 023 Objetos de la portada y animaciones de música

Estado: hecho

## Objetivo
Que el disco gire fluido sin gastar batería, que la portada pueda ser más cosas y que la música entre con animación.

## No objetivos
- Objetos 3D.
- Animar la portada del overlay de letras.

## Datos
Portada y estado de reproducción de `LyricsViewModel`; los niveles de audio de `AudioReactor` cuando se piden.

## Interfaz
- Portada: cuadrada, disco, vinilo con brazo, CD y casete (la cinta pasa de un carrete a otro según la canción).
- Al empezar la música: crecer, caer y rodar, destello, onda o ninguna.
- Visualizadores nuevos: espejo, onda rellena, latido y partículas.
- Todo en Notch, Ajustes, con tarjetas, y dentro de los estilos.

## Permisos y riesgos
Ninguno. El giro y los visualizadores son animaciones de Core Animation: SwiftUI no se redibuja. Con «Reducir movimiento» no se mueven. Las capturas (`ImageRenderer`) dibujan una versión fija. No se usan modos de fusión sobre los objetos: hacían caer fotogramas al cerrar.

## Verificación
`./scripts/verify.sh --notch` con cada portada (`defaults write MycSs notchCoverShape record|cd|cassette`). `MycSs --demo --notch-cpu`: con música el notch cerrado pasó de un 7,5 % de un núcleo a menos del 1 %.

## Preguntas abiertas

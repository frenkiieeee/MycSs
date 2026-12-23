# 020 Sincronía, Apple Music y elección de la letra

Estado: hecho (falta probar Apple Music con una suscripción)

## Objetivo
La letra va con la voz, Apple Music se detecta también con canciones de streaming, y la letra que sale es la de la canción que suena.

## No objetivos
Cambiar de dónde salen las letras o las portadas. Sincronía por audio.

## Datos
- **Posición** (`Sync/PlaybackAnchor.swift`): la última lectura más el tiempo pasado. Una lectura nueva se compara con lo previsto **para el momento en que se tomó**; hasta 1 s de diferencia el ancla se mueve la mitad, más es un salto. Antes la fecha se reiniciaba sin sumar el tiempo y el retraso quedaba en dos veces el intervalo de lectura (0,4 s con letras, 1 s con solo el notch). Las lecturas se numeran: una que llega tarde, o tras una orden, se descarta.
- **Identidad**: título, reproductor e id (`persistent ID` de Music, `id` de Spotify).
- **Apple Music**: el estado y la posición se piden aparte de `current track`, que desde macOS 26 puede fallar con streaming fuera de la biblioteca. Si falla, el título sale del aviso `com.apple.Music.playerInfo` (`MusicPlayerInfo`) y, si no hay, del Now Playing del sistema (ADR 010). El log dice cuál se usó.
- **Letra** (`Lyrics/LyricsMatch.swift`): una puntuación común para las tres fuentes. Se rechaza sin el artista, con más de 8 s de diferencia (30 en el navegador) o si es otra grabación (en vivo, remix, instrumental). Se muestra la primera que encaja y solo la sustituye una claramente mejor.
- **Pantalla**: una sola lectura del motor por fotograma; la columna empieza a moverse 0,18 s antes de la línea.
- **Ajuste**: `lyricsOffset` (todas) y `lyricsSongOffsets` (por canción), de -2 a +2 s. La barra de progreso sigue la posición real.

## Interfaz
Ajustes de las letras, «Sincronía»: deslizador y olvidar los ajustes por canción. Menú de MycSs, «Ajustar esta letra»: adelantar o atrasar 0,25 s la canción que suena.

## Permisos y riesgos
Ningún permiso nuevo. Si Music tampoco anuncia la canción ni la publica en Now Playing, no se detecta. Exigir artista y duración puede dejar sin letra una canción mal etiquetada.

## Verificación
`./scripts/verify.sh`; `--selftest-pure` (ancla, identidad, respaldo de Music, elección); `--lyrics-bench --hard` (66/67 antes, 64/67 después: una era la letra de otro artista y otra es un dato de duración del banco). A mano: Apple Music con una canción de la biblioteca, una de streaming fuera de ella, reproducción automática y una emisora.

## Preguntas abiertas
- ¿Funciona `player position` cuando `current track` falla? Se sabrá con el log de un usuario afectado (`music: current track failed`).

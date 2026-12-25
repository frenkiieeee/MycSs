# 027 Consumo y estabilidad

Estado: hecho (falta probar a mano el bloqueo real, la batería, la tapa y conectar una pantalla)

## Objetivo
Que MycSs gaste lo mínimo mientras no se mira, no tenga la pantalla encendida sin motivo y siga en su sitio al despertar la Mac o conectar una pantalla.

## No objetivos
Cambiar el aspecto (salvo en modo de bajo consumo). Funciones nuevas: van en los specs 028 a 035.

## Datos
- **Reproductores**: Spotify (`com.spotify.client.PlaybackStateChanged`) y Music (`com.apple.Music.playerInfo`) avisan al cambiar; cada aviso provoca una lectura. La lectura periódica queda de respaldo (`Sync/PollPace.swift`):

  | Qué se ve | Spotify y Music | Navegador sonando | En pausa |
  |---|---|---|---|
  | Letras en pantalla | 0,5 s | 0,5 s | 1 s |
  | Notch abierto | 1 s | 1 s | 2 s |
  | Notch cerrado | 5 s | 2 s | 5 s |
  | Ningún reproductor abierto | 30 s, sin preguntar a nadie | | |
  | Pantallas apagadas | nunca | | |

- **Pantallas**: `Support/ScreenActivity.swift` sabe si alguna está encendida, si la sesión es la activa y si macOS está en modo de bajo consumo.
- **Letras**: `Lyrics/LyricsStore.swift` guarda en `~/Library/Caches/MycSs/Lyrics` la mejor letra de cada canción (60 días con tiempos por palabra reales, 14 si son calculados) y las canciones sin letra (7 días). El nombre del archivo es un resumen, no el título.

## Interfaz
- General, Pantalla de bloqueo: «Mostrar letras al bloquear la Mac» ahora se respeta. Modo nuevo y por defecto **«Mientras suene música»**: tras 2 minutos en pausa la pantalla se apaga como siempre. Interruptor «Con batería, dejar que se apague». Quien ya eligió un modo lo conserva.
- Menú, «Ajustar esta letra», «Buscar la letra otra vez»: olvida lo guardado de esa canción.
- Modo de bajo consumo de macOS: letra a 30 fotogramas, notch a 15 y fondo a 10, sin el halo de la palabra ni los desenfoques que se mueven. La sombra de la portada se queda: no se vuelve a dibujar y no gasta.

## Cómo se dibuja
- **Un bucle con tres ritmos** (`Support/Beat.swift`): 12 vueltas por segundo con la Mac bloqueada, el notch abierto o un botón pulsado; 2 en reposo; una cada 5 s con las pantallas apagadas. Lo que importa lo despierta al momento.
- **La letra y el fondo van en su propia ventana de SwiftUI** (`Render/Apart.swift`): SwiftUI recorre el árbol entero en cada fotograma, así que cada uno pagaba por el reloj, la portada y los controles.
- El fondo se pinta a un cuarto de tamaño y 15 fotogramas por segundo: son formas sin bordes. Solo se colocan las líneas cercanas a la que suena, y cada pantalla guarda su propia colocación.
- **Buscar la pantalla de bloqueo** recorre todas las ventanas de la Mac (1,8 ms con 125). Se hace en cada vuelta los 10 s siguientes a un cambio de espacios y, si nada cambia, una vez por segundo (`LockLook`).

## Resultado
Medido desde fuera del proceso en un MacBook con pantalla de 3024x1964 y otra de 1080p, contando instrucciones y energía. El porcentaje de CPU no sirve para comparar dibujo: macOS mueve el trabajo entre núcleos rápidos y lentos. No incluye lo que gasta el propio macOS al componer la pantalla.

| Caso | Antes | Ahora |
|---|---|---|
| Notch cerrado con Spotify | 0,99 % de un núcleo, 16,5 despertares/s | 0,17 a 0,29 %, 3,3 a 3,6 |
| Notch abierto (demo) | 4,1 %, 28,6 despertares/s | 2,0 a 2,2 %, 18,8 a 20,9 |
| Letras con resplandor (por defecto), Mac tranquila | 2750 M instrucciones/s, 1326 mW, 329 MB | 1882, 616 mW, 129 MB |
| Letras con resplandor, Mac ocupada (media de 3) | 3090, 1274 mW, 340 MB | 2090, 762 mW, 132 MB |
| Letras sobre negro, Mac tranquila | 1777, 508 mW, 69 MB | 1106, 330 mW, 57 MB |
| Letras sobre negro, Mac ocupada (media de 3) | 2258, 751 mW, 69 MB | 1772, 516 mW, 59 MB |

Las letras a pantalla completa siguen siendo lo que más gasta: 60 fotogramas por segundo de texto que se rellena. Lo siguiente sería pasar el fondo a capas que anime el propio macOS.

## Permisos y riesgos
- Ninguno nuevo.
- Spotify no avisa de los saltos dentro de una canción: con el notch cerrado la posición tarda hasta 5 s en corregirse (no se ve). Al abrirlo o bloquear se lee al momento.
- Un vídeo del navegador que no parece música (`Lyrics/MusicGuess.swift`) no se busca: una canción subida con un título raro puede quedarse sin letra.
- Los paneles del bloqueo no usan la oclusión de la ventana: viven en Spaces privados y el sistema los da por tapados o visibles sin estarlo.
- No se rehacen los paneles del bloqueo con la Mac bloqueada: una ventana creada en ese momento no se dibuja.

## Verificación
- `./scripts/verify.sh` y la prueba del notch.
- `--energy closed|open|overlay [segundos]` antes y después.
- `--demo --soak [ciclos]`: abrir, cerrar, canción, aviso y rehacer el notch; la memoria no debe crecer. 200 vueltas: entre 62 y 71 MB de principio a fin.
- A mano: bloquear con y sin música, con y sin batería, cerrar la tapa y volver, y conectar una pantalla.


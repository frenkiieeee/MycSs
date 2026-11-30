# 019 Isla sin saltos, avisos del Mac, aleatorio y repetir, y ajustes con tarjetas

Estado: hecho

## Objetivo
Cuatro cosas que pidió el uso diario. La isla (y el notch) abre y cierra con la misma animación limpia, de arriba hacia abajo, también con un segundo monitor. El notch avisa de lo que hace el Mac: el cargador y los altavoces y auriculares Bluetooth (AirPods con su modelo y batería). El reproductor gana aleatorio y repetir. Y los ajustes del notch enseñan lo que hace cada opción en vez de esconderla en un menú.

## No objetivos
- Avisar de que Bluetooth se enciende o se apaga (no hay forma pasiva y barata de saberlo: haría falta el permiso de Bluetooth o sondear `system_profiler`).
- Aleatorio y repetir en navegadores: cada web lo hace a su manera. Solo Spotify y Apple Music.
- Rehacer las demás páginas de ajustes: solo la del notch.

## Datos
- **Animación de la isla**: `.scaleEffect` sobre una vista cuyo tamaño se anima se coloca respecto al tamaño final, y la forma salía anclada a la izquierda y crecía hacia la derecha (también en el notch con recorte). Se quitó. El balanceo al apuntar (`isHovered`, +12 x +3 pt) y al pulsar (`isPressed`, -10 x -2 pt) cambia el tamaño de la propia forma, y su animación va en el cambio (`withAnimation` en `NotchModel`), no como `.animation` de la vista, que se llevaba por delante los muelles de abrir y cerrar. Con varias pantallas, solo responde la isla donde está el puntero (`hoverDisplay == display`). La prueba con ventana real mide el hueco que dibuja la ventana (`NotchProbe.lastShapeSpan`, de la imagen) en cada fotograma de la apertura y falla si la forma se desvía más de 4 pt de su eje.
- **Avisos del Mac** (`Notch/SystemEvents/`): `PowerWatcher` (IOKit: `IOPSNotificationCreateRunLoopSource`; solo avisa al enchufar, desenchufar o llegar al 100 %, no en cada punto de batería), `AudioDeviceWatcher` (CoreAudio: la lista de dispositivos; uno Bluetooth con salida de audio que aparece o desaparece. **No pide el permiso de Bluetooth**), `BluetoothAccessory` (modelo por el id del producto que da `system_profiler SPBluetoothDataType -json`, símbolo y batería de cada auricular y del estuche) y `SystemEventsModel`, que los convierte en `NotchNotification` con `symbolName`, `tint` y `accessory`. Se muestran con el camino de los avisos (la isla sale, el notch abierto los pone en su cabecera) y **no entran en el historial**. Primero sale lo que se sabe por el nombre y, 1,2 s después, lo mismo con modelo y batería (mismo `id`: se rellena, no se apila). Ajustes `notchEventPower` y `notchEventAudio`, por defecto activos.
- **Aleatorio y repetir**: órdenes `toggleShuffle` y `toggleRepeat`, `PlayModes` (aleatorio, y repetir desactivado, todo o una). Spotify: `shuffling` y `repeating` (no tiene «una»); Music: `shuffle enabled` y `song repeat`. El interruptor se mueve al instante y 0,6 s después se vuelve a leer al reproductor; también se lee al cambiar de canción y al abrir el notch (puede haberse cambiado en la app del reproductor).
- **Tarjetas** (`App/OptionCards.swift`): `OptionCards` pone las opciones de un ajuste en fila, cada una con un dibujo de lo que hace (`OptionPreview`: superficie, movimiento como la curva del muelle, cómo se abre, canción nueva, portada, visualizador, temporizador, acento, forma y reposo en pantallas sin notch, indicador de volumen). La elegida lleva un anillo amarillo. La página sigue leyendo `SettingsRevision`, así que la tarjeta pulsada se ilumina al momento.

## Interfaz
- Transporte del notch abierto: aleatorio a la izquierda y repetir a la derecha (`repeat.1` con «una»), apagados en gris, encendidos con el acento y un punto debajo. Solo con Spotify o Music.
- Cargando: icono ⚡ en verde con rebote, «Cargando», «Llena en 1 h 15 min» y el porcentaje. Sin cargador: ⚡ tachado en ámbar. Batería llena. AirPods: el símbolo de su modelo en azul, el nombre, `Izq. 100 % · Der. 96 % · Estuche 85 %` y el porcentaje más bajo. Desconectado: en gris.
- Notch › Avisos › «Avisos del Mac»: los dos interruptores.
- Notch › Aspecto y demás: tarjetas en lugar de menús para movimiento, cómo se abre, canción nueva, superficie, temporizador, acento, portada, visualizador, forma y reposo (pantallas sin notch) e indicador.

## Permisos y riesgos
- Ninguno nuevo. Bluetooth no se consulta: se escucha el audio. `system_profiler` corre solo al conectarse un dispositivo, fuera del hilo principal y con un tope de 8 s.
- Un dispositivo enlazado pero sin ruta de audio con este Mac (AirPods conectados a otro aparato) no sale: macOS no lo lista como salida hasta que se usa.
- Sin probar con hardware real: la conexión y desconexión de unos AirPods o de un altavoz, y desenchufar el cargador. Se probaron la lectura real de la batería, la de dispositivos, el análisis del informe con datos de esta Mac y todos los avisos dibujados.

## Verificación
`./scripts/verify.sh --notch`; `--selftest-pure` (aleatorio y repetir, órdenes de AppleScript, eventos de energía, diferencia de dispositivos, modelo y batería de AirPods); `--notch-selftest` (apertura centrada, botones de aleatorio y repetir con clics reales); `--notch-snapshot` (`-event-charging.png`, `-event-unplugged.png`, `-event-airpods.png`, `-event-speaker-left.png`); `--cards-snapshot /tmp/c.png`.

## Preguntas abiertas
- ¿Avisar también de la batería baja (20 %, 10 %)?
- ¿Tarjetas en las demás páginas de ajustes (letras, reloj)?

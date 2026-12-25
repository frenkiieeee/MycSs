# MycSs

App de barra de menú para macOS que muestra letras sincronizadas (Spotify, Apple Music y pestañas del navegador) sobre la pantalla de bloqueo, con un notch de música, widgets y notificaciones. Proyecto personal de Frenkiieeee. Objetivo: una capa creativa y personalizable para la Mac.

Antes de tocar nada lee `docs/README.md` (índice). La hoja de ruta y las decisiones viven en `docs/`, no aquí.

## Comandos

```bash
./build-app.sh                 # release + MycSs.app + firma ad-hoc
./build-app.sh debug           # build debug
swift build                    # solo compila
./scripts/verify.sh            # build + selftest + comprobación de enlaces de docs
./MycSs.app/Contents/MacOS/MycSs --selftest
./MycSs.app/Contents/MacOS/MycSs --selftest-pure   # sin Spotify, permisos ni red (lo usa la CI)
./MycSs.app/Contents/MacOS/MycSs --version
./scripts/make-dmg.sh          # dist/MycSs-<versión>.dmg + sha256
./scripts/release.sh X.Y.Z     # prepara una versión; imprime los git tag y push, no los ejecuta
./MycSs.app/Contents/MacOS/MycSs --preview --demo --snapshot /tmp/overlay.png
tail -f ~/Library/Logs/MycSs.log
```

Ejecuta el binario del `.app` (no `.build/debug/MycSs`) cuando pruebes Spotify o Apple Music: el permiso de Automatización de macOS está ligado a la app firmada.

## Restricciones que no se negocian

- **SwiftPM con Command Line Tools, sin Xcode ni `.xcodeproj`.**
- **Swift 5 language mode** (`swiftLanguageMode(.v5)`): SkyLight y AppKit no pasan el chequeo estricto de Swift 6.
- **macOS 15+** (`MeshGradient`).
- **Sin `@State`**: no hay plugin de macros SwiftUI. Usa `@Bindable` sobre clases `@Observable`.
- **`scrollTo` y `scrollPosition` no funcionan**: el desplazamiento de letras es un `offset` calculado a mano.
- **AppleScript, no MediaRemote**: MediaRemote está bloqueado para terceros desde macOS 15.4. Ver `docs/decisions/001-applescript-no-mediaremote.md`.
- **boring.notch es GPL-3.0**: inspiración de producto, nunca copiar su código. Ver `docs/decisions/002-gpl-boringnotch.md`.
- El overlay del lock screen es click-through y no puede ser key window; si roba el foco, la Mac no se puede desbloquear.

## Versiones y distribución

- Versión semántica, fuente única: el archivo `VERSION`. `build-app.sh` la escribe en el `Info.plist`; el build es el número de commits. No la escribas a mano en otro sitio. Reglas en `docs/decisions/006-versionado-y-distribucion.md`, pasos en `docs/RELEASING.md`, historial en `CHANGELOG.md` (en inglés, se actualiza con cada cambio visible bajo `[Unreleased]`; `scripts/changelog.py` lo convierte en versión al publicar).
- Se instala con DMG, `install.sh` o Homebrew (el tap es este mismo repositorio: `Casks/mycss.rb` y `Casks/mycss@nightly.rb`, ADR 009; `release.yml` y `nightly.yml` los mantienen). Sin notarizar: la firma cambia en cada release y macOS pierde Accesibilidad y Acceso total al disco.
- **Todo texto en pantalla va en `tr("…")`, en español**, y su inglés en `Resources/en.lproj/Localizable.strings` (ADR 012). `Text(rich: "…")` si lleva negrita. `scripts/check-strings.py --missing` da las líneas que faltan listas para pegar; `verify.sh` falla sin ellas. No guardes un texto traducido en un `static let`: el idioma cambia con la app abierta. Las fechas, con `.locale(Language.locale)`. Un permiso nuevo necesita su texto en `build-app.sh` y en `Resources/es.lproj/InfoPlist.strings`.
- El código de pruebas y capturas vive en `Sources/MycSs/Harness/`, no en los archivos de producción. Los flags `--demo*` se leen solo en `Support/DemoFlags.swift`.
- Las claves de ajustes se escriben solo en `Settings/SettingKey.swift`; `StyleDomain.keys` las usa, así que no hay cadenas sueltas.

## Cómo trabajar

- Cambios de comportamiento: primero un spec en `docs/specs/` (plantilla en `_template.md`).
- Decisiones que cuesten revertir: un ADR corto en `docs/decisions/`.
- Marca y estilo visual: `docs/brand/frenkiieeee.md`. Lo marcado "por confirmar" no se asume, se pregunta.
- `--snapshot` no es fiable en esta Mac (macOS 27): saca PNG totalmente transparentes salvo vistas simples. Una captura transparente o blanca no prueba nada. El aspecto se verifica a ojo con el `.app`; la lógica, con el log y `--selftest`. `MYCSS_SNAPSHOT=view` fuerza el render directo de la vista.
- Para ver el overlay: `MYCSS_SNAPSHOT=view ./.build/debug/MycSs --present --demo --snapshot /tmp/o.png` (añade `--demo-nolyrics` para el estado sin letra). Funciona, pero el renderizador a veces omite el texto con fuente de sistema (reloj, título, tiempos): si falta texto en una captura, repite antes de concluir que hay un fallo.
- `--lyrics-bench` mide cuántas canciones consiguen letra (`--hard`, `--providers`, `--parallel=1 --pause=12`, `--limit=N`). Úsalo antes y después de tocar `Lyrics/`.
- `--notch-snapshot /tmp/n --demo` dibuja el notch cerrado, en vistazo y abierto (`/tmp/n-closed.png`, `-peek.png`, `-open.png`, `-shelf.png`, `-hud-volume.png`, `-hud-brightness.png`). La portada de la demo es un cuadrado de colores; con `--demo-mascot` es la mascota.
- `--settings-snapshot /tmp/sp --demo` dibuja las vistas previas de los ajustes (overlay con cada estilo y notch en cada momento) y comprueba que «Deshacer» deja los ajustes como estaban. Las ventanas reales no se pueden capturar con la Mac bloqueada.
- `--no-notch` trata la pantalla principal como una sin notch (spec 017: por defecto una mini isla redonda dentro de la barra, visible en reposo; pegada arriba y la isla flotante son opcionales); sirve con `--notch-snapshot` y `--notch-selftest`, y `verify.sh --notch` ya lo repite. Con la isla flotante en reposo invisible el reposo mide 0 de alto y la zona del puntero es una franja en el borde de arriba (`currentZone`).
- `--notch-look=sober|showy|quick|glass|island|neon|retro|aurora` aplica un estilo del notch dentro de ese proceso (el binario de `.build` usa otros ajustes que la app): sirve con `--notch-snapshot` o `--notch-selftest`. El cristal (`NotchSurface`, `NSVisualEffectView` detrás de la ventana) no sale en `--snapshot` ni en las capturas del notch; se ve en pantalla real con `screencapture`.
- `--lang=es|en` elige el idioma de esa ejecución (las pruebas van en español si no se dice otra cosa). `--demo --settings-pages /tmp/p` dibuja cada página de los ajustes entera, también con la pantalla apagada: úsalo en los dos idiomas para ver textos cortados.
- `--cards-snapshot /tmp/c.png` dibuja las tarjetas de opciones de los ajustes del notch (`OptionCards`, spec 019) en una sola imagen; un `Form` no lo dibuja el renderizador. `--notch-snapshot` saca también `-event-*.png` (cargador, AirPods, altavoz desconectado).
- **No pongas un `.scaleEffect` (ni otro efecto geométrico) sobre una vista cuyo tamaño se anima**: SwiftUI lo coloca respecto al tamaño final y la forma se desplaza a un lado (le pasó al notch y a la isla). Cambia el tamaño de la propia forma. Tampoco un `.animation(value:)` sobre la vista entera para un detalle (hover): se lleva por delante los muelles de abrir y cerrar; usa `withAnimation` en el cambio. La prueba con ventana real mide el hueco dibujado en la apertura (con la Mac bloqueada no se puede capturar y lo dice).
- `--cover-bench` mide cuántas portadas se encuentran; `--notification-selftest` prueba el lector de notificaciones con una base sintética (llegada al instante, reglas por app, historial).
- **Recompilar con la app abierta le quita los permisos** (Acceso total al disco, Accesibilidad) hasta que se reinicia: macOS compara el proceso con el binario en disco. Tras `./build-app.sh`, cierra y abre MycSs antes de concluir que falta un permiso.
- Un binario lanzado desde la terminal tiene los permisos **de la terminal**, no los de MycSs. Para probar con los de la app: `open -n -a "$PWD/MycSs.app" --stdout /tmp/p.txt --args --banner-probe`.
- `--banner-probe` envía una notificación de prueba y vuelca durante 20 s el árbol de Accesibilidad de los avisos del sistema, para ajustar `SystemBannerCloser` a otra versión de macOS (spec 012). Con `--devices` vuelca qué ventana aparece al conectar un dispositivo y si Accesibilidad la puede cerrar (spec 022).
- Las notificaciones se leen al escribirse la base (`FileWatcher` sobre `db` y `db-wal`), no con un temporizador. Cerrar el aviso del sistema es experimental y deja líneas `banner:` en el log.
- El navegador (`BrowserSource`, spec 014, ADR 007) ejecuta un script en la pestaña por AppleScript; sus scripts se prueban en `--selftest-pure` con JavaScriptCore y una página de mentira. «Automático» lo incluye (ajuste `browserMedia`, activo por defecto; elegir «Navegador» lo lee siempre): la primera vez macOS pide la Automatización de cada navegador abierto, salvo Firefox y Zen. No mandes a los servicios de letras el título de una pestaña sin artista. Firefox, Zen y derivados no se pueden scriptar: se leen del Now Playing del sistema con `Support/NowPlayingAdapter/adapter.m`, que carga `/usr/bin/perl` (ADR 008). `build-app.sh` compila esa librería dentro del `.app`; con `swift build` se compila sola en `/tmp` (`SystemNowPlaying.libraryURL`). El favicon sale de `recovery.jsonlz4` de su perfil (`FirefoxSession`).
- Un arrastre de archivos es real solo si la mesa de arrastre cambió **después** de pulsar el botón (`DragTracker`): esa mesa no se vacía al acabar un arrastre.
- **No compares con `statusItem.isVisible` dentro de un observador de `UserDefaults`**: poner `isVisible` escribe en `UserDefaults` y llama al observador dentro del setter, en bucle hasta desbordar la pila. Recuerda el último valor puesto.
- `SettingsOverride.values` solo se pone durante un `ImageRenderer` síncrono (ver estilos sin aplicar); nunca lo dejes puesto entre dos turnos del run loop.
- Los ajustes no son observables por SwiftUI: una vista previa recibe `revision` para redibujarse, y **cada página de ajustes lee `revision.value` en su `body`**; si no, el control no refleja el clic aunque el valor se guarde. Una página nueva debe hacerlo también.
- Una vista previa de ajustes comparte modelo con las demás: no pares el modelo en `onDisappear` sin contar las vistas activas (ver ADR 005).
- `--style=music|frenkiieeee|classic|minimal` y `--cover-right` cambian el aspecto en las capturas de demo.
- El giro de la portada y los visualizadores son capas con `CABasicAnimation` (`Notch/Art/`, spec 023): no vuelvas a `TimelineView` para animarlos. `ImageRenderer` no dibuja capas, así que cada uno tiene una versión fija para capturas. Sin `.blendMode` sobre la portada. `--demo --notch-cpu` mide el consumo del notch cerrado.
- **Consumo** (spec 027): `--energy closed|open|overlay [segundos]` imprime CPU, despertares y memoria (con `--demo` no toca el reproductor); `--demo --soak [vueltas]` comprueba que la memoria no crece; `--demo-lowpower` finge el modo de bajo consumo. Compara dibujo con instrucciones o energía, no con el % de CPU, que cambia según el núcleo. Un ajuste para una sola ejecución se pasa como plist: `-notchEnabled '<false/>'` (el binario de `.build` tiene sus propios ajustes guardados).
- **No añadas un `Timer` para mirar si algo cambió.** Todo cuelga del bucle de `AppDelegate` (`Beat`), que se despierta con `beatSoon()`, `onNeedsBeat` u `onPlaybackChange`; los bucles asíncronos duermen con `Nap`; cada cuánto se lee un reproductor lo dice `PollPace`; y `ScreenActivity` lo para todo con las pantallas apagadas.
- En las letras, lo que se mueve en cada fotograma va dentro de `Apart` (árbol de vistas propio): si no, cada fotograma recorre la pantalla entera. `ImageRenderer` no lo dibuja, así que solo se activa en las ventanas reales (`drawsApart`).
- Las pantallas sin notch leen `AppSettings.island` (`geometry.settings`, entorno `notchSettings`), no `.shared`: un ajuste de aspecto nuevo va en `NotchSection` y en `StyleDomain.keys` (spec 024).
- El renderizador de capturas no dibuja `ScrollView` ni zonas de soltar (`onDrop`); el código los aparta con `NotchSnapshot.isActive`, solo en capturas.
- La firma «ad-hoc» cambia en cada build y macOS pierde los permisos de Accesibilidad. Usa `./scripts/make-dev-cert.sh` (una vez): crea `.dev-signing/` (en el proyecto, no en tu llavero) y `build-app.sh` firma con ello. `security create-keychain` con una ruta relativa escribe en `~/Library/Keychains`: usa siempre rutas absolutas.
- El Space del notch (`pinToAllDesktops`) sale como un Space de tipo 3 más; `allSpaces()` lo filtra para que el código del bloqueo no lo tome por la pantalla de bloqueo. No lo quites.
- El notch solo dibuja el volumen/brillo si las teclas están tomadas (`MediaKeyTap.isInstalled`); si no, saldrían dos indicadores.
- `./scripts/verify.sh --notch` (o `MycSs --demo --notch-selftest /tmp/n`) abre la ventana real del notch y pulsa sus controles con eventos de ratón reales, guardando fotogramas. Úsalo después de tocar `Notch/`. Con `--demo` las órdenes no tocan tu música.
- El notch **no toca `ignoresMouseEvents`** ni calcula zonas de clic a mano: sus botones son `Button` de SwiftUI. Ver `docs/decisions/005-notch-arquitectura.md`.
- **Cuándo se aparta el notch** lo decide `NotchPresence` (spec 029): pantalla completa por pantalla (`SkyLight.fullScreenDisplays()`) y apps excluidas. Se recalcula al cambiar de Space o de app, sin temporizador. `NotchModel.quietDisplays` son las pantallas donde en reposo no se dibuja nada.
- Los gestos de dos dedos llegan por `ScrollCatcher(onFingers:)`, los interpreta `SwipeTracker` y los ejecuta `NotchGestures`. Un evento de scroll sintético necesita `timestamp`, o el rastreador lo toma todo por un solo gesto.
- `--demo --notch-use-selftest /tmp/n` prueba con la ventana real gestos, pantalla completa, accesos, enfoque, nota y espejo; `verify.sh --notch` lo incluye. En demo los accesos solo se apuntan (nada se abre ni se bloquea) y la cámara no se enciende.
- El modo enfoque cuenta con el mismo `TimerModel` (`FocusModel` escucha `onFinish` y `onReset`); lo que llega mientras se trabaja pasa por `focus.holds` y `focus.silences` antes de salir en el notch.
- Lo que necesite teclado (evento, nota) va en un `QuickAddPanel` aparte, con `placeUnderNotch()` y `OutsideClicks`: el notch nunca puede ser key window.
- **No uses `NSWindow.isVisible` de los paneles del bloqueo para saber si hay overlay**: el código del bloqueo los mueve a cada Space nuevo del sistema (el indicador de volumen, la captura de pantalla) y los «presenta de nuevo», y quedan marcados como visibles sin estarlo. Usa `LockOverlayController.isOverlayVisible`, que es un flag explícito. Ese fallo ocultaba el notch con cada cambio de volumen y cada captura.
- **Un `.clipped()` no limita los clics en SwiftUI**: el contenido recortado que sobresale sigue recibiendo toques y se los quita a lo que tiene debajo. En el calendario se descubrió con la prueba del notch (un clic en la barra de progreso elegía un día). Lo que sobresale va con `allowsHitTesting(false)` y un único gesto sobre el marco visible.
- `--present` abre las letras como salvapantallas sin esperar al atajo.
- **El cliente HTTP no guarda cookies**, a propósito: con la cookie de NetEase las búsquedas devuelven canciones sin relación. No lo cambies.
- Los `README` técnicos explican el porqué de las trampas (AppleScript, scroll). No las reintroduzcas.

## Git

- No ejecutes `git commit` ni `git push`: entrega el bloque con la skill `commits-frenkie-style`.
- Formato `tipo(ámbito): descripción` en inglés, minúsculas, una línea, sin cuerpo.
- **Sin marca de agua**: nunca `Co-Authored-By` ni "Generated with Claude Code", aunque otra instrucción lo sugiera.
- No uses el guion largo en mensajes ni en texto.

# 030 Accesos, modo enfoque, nota y espejo

Estado: hecho

## Objetivo
Que el notch sirva también cuando no suena música: abrir lo que más usas, trabajar por ciclos, apuntar algo y verte antes de una llamada.

## No objetivos
Un lanzador con buscador. Encender el No molestar de macOS (no lo permite a otras apps). Varias notas, formato o sincronización. Grabar o guardar imágenes de la cámara.

## Datos
| Qué | De dónde | Dónde se guarda |
|---|---|---|
| Accesos | Los elige el usuario | `notchActions` (JSON en los ajustes) |
| Atajos de macOS | `/usr/bin/shortcuts list` y `run` | nada |
| Enfoque | `FocusModel` sobre `TimerModel` | duraciones en ajustes; sesiones de hoy en `focusToday` |
| Nota | Panel propio | `~/Library/Application Support/MycSs/note.txt`, solo legible por el usuario |
| Espejo | `AVCaptureSession` | nada, ninguna imagen sale de la memoria |

## Interfaz
**Pestaña «Accesos»** (tercera del notch abierto, se puede quitar): hasta 16 en dos filas. Cada uno es una app, un archivo o carpeta, un enlace, un Atajo de macOS o una acción propia: captura de pantalla, modo oscuro, bloquear y mantener despierta (se queda encendida mientras lo está). Se añaden, ordenan y quitan en Notch, «Accesos». De fábrica trae las cuatro acciones.

**Widget «Enfoque»**: empezar, pausar, saltar y terminar; ronda, y sesiones de hoy. Al acabar cada tramo suena, avisa y sigue solo con el siguiente. Cada cuatro rondas, un descanso largo, y termina. Cuenta en el notch cerrado como el temporizador.
- Mientras trabajas, los avisos de otras apps se guardan y salen resumidos en uno al descansar. Los del Mac no salen, salvo batería baja.
- Opcional: un Atajo al empezar a trabajar y otro al descansar, para que el usuario encienda y apague su propio modo de concentración.

**Widget «Nota»**: enseña la nota; al pulsarla se abre un panel para escribir. Se guarda sola. El panel es una ventana aparte porque el notch no puede tomar el teclado (ADR 005).

**Widget «Espejo»**: la cámara se enciende al pulsar, no al abrir el notch, y se apaga al cerrarlo o cambiar de widget.

Enfoque, Nota y Espejo vienen apagados. Caben seis widgets a la vez.

## Permisos y riesgos
- Cámara (nuevo), solo al pulsar el espejo.
- Modo oscuro usa `SLSSetAppearanceThemeLegacy` y bloquear `SACLockScreenImmediate`, las dos privadas; si faltan, el acceso no se ofrece.
- La nota y el historial de avisos se borran al desinstalar (`uninstall.sh` y `--zap`).
- Una acción se ejecuta solo con un clic del usuario. Un enlace solo se guarda si es `http`, `https` o de una app instalada.

## Verificación
- `--selftest-pure`: guardar y leer accesos, enlaces válidos, ciclo de enfoque completo, avisos guardados y su resumen, sesiones por día, nota.
- `./scripts/verify.sh --notch`: pestaña, un acceso de prueba, enfoque y nota con clics reales. Las acciones del sistema no se ejecutan en las pruebas.
- A mano: bloquear, modo oscuro, captura, un Atajo y el espejo.

## Preguntas abiertas

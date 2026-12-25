# Docs de MycSs

Estos documentos son la memoria del proyecto: lo que una persona o un agente necesita leer antes de cambiar algo. El código dice qué hace la app; aquí se explica por qué y hacia dónde va.

| Carpeta | Para qué |
|---|---|
| [brand/](brand/frenkiieeee.md) | Marca Frenkiieeee: paleta, tipografía, mascota, tono |
| [architecture/](architecture/overview.md) | Cómo está montada la app y [cómo fluyen los datos](architecture/data-flow.md) |
| [specs/](specs/_template.md) | Un spec por funcionalidad, antes de construirla |
| [decisions/](decisions/001-applescript-no-mediaremote.md) | Decisiones difíciles de revertir, en formato corto (la [006](decisions/006-versionado-y-distribucion.md) trata de versiones y distribución, la [009](decisions/009-tap-en-el-repositorio.md) del tap de Homebrew la [010](decisions/010-now-playing-para-music.md) del respaldo de Apple Music y la [012](decisions/012-idioma-propio.md) de los textos en dos idiomas) |
| [architecture/internals.md](architecture/internals.md) | Notas técnicas por dentro: lectura de la música, retardo, notch, permisos, trampas |
| [RELEASING.md](RELEASING.md) | Cómo se publica una versión |

## Hoja de ruta

| Fase | Contenido | Spec |
|---|---|---|
| 0 | Base: docs, harness de agentes, marca, mascota, `PlayerSource` | este directorio |
| 1 | Apple Music y letras en cualquier momento (atajo, menú, inactividad) | [001](specs/001-apple-music.md), [002](specs/002-lyrics-anywhere.md) |
| 2 | Ajustes nuevos | [003](specs/003-settings.md) |
| 3 | Motor de personalización de letras y reloj | [004](specs/004-lyrics-theme.md) |
| 3 (v1) | Estilos, reloj, portada difuminada, portada a la derecha | [004](specs/004-lyrics-theme.md) |
| 4 | Notch: música, widgets, bandeja, HUD, notificaciones, tamaño y estilos, vistas previas (pendiente de probar con los permisos reales) | [005](specs/005-notch.md), [006](specs/006-notifications.md) |
| 1b | Reproductor, salir con Esc o clic, portada centrada | [007](specs/007-player-controls.md) |
| 1c | Cambio de canción animado, con y sin letra | [008](specs/008-song-transition.md) |
| 4b | Crear eventos y recordatorios desde el notch | [009](specs/009-quick-add.md) |
| 5 | Versión, DMG, Homebrew, ajustes ordenados y restaurar | [010](specs/010-release-and-settings.md) |
| 4c | Luz del teclado con un atajo propio (⌥F2 y ⌥F1) | [011](specs/011-keyboard-light.md) |
| 4d | Notificaciones al instante, por app y sin el aviso doble | [012](specs/012-notifications-v2.md) |
| 4e | Apertura, cierre y arrastre del notch a medida | [013](specs/013-notch-timing-and-drag.md) |
| 1d | El navegador como reproductor | [014](specs/014-browser-player.md) |
| 1e | Pulido del notch, historial de avisos, portapapeles con imágenes y tap de Homebrew | [015](specs/015-notch-polish-and-tap.md) |
| 1f | Superficies del notch: cristal, teñido y temporizador de regla | [016](specs/016-notch-surfaces.md) |
| 1g | MycSs en Macs y pantallas sin notch | [017](specs/017-screens-without-notch.md) |
| 1h | El notch abre al principio y «Avisos» solo guarda lo pendiente | [018](specs/018-notch-start-and-checked-notifications.md) |
| 1i | Isla sin saltos, avisos del Mac, aleatorio y repetir, ajustes con tarjetas | [019](specs/019-island-polish-events-and-modes.md) |
| 1j | Sincronía, Apple Music y elección de la letra | [020](specs/020-sync-apple-music-lyrics.md) |
| 1k | Cambiar de reproductor con la portada | [021](specs/021-rotate-players.md) |
| 1l | Cola de avisos, solo en MycSs y más avisos del Mac | [022](specs/022-notification-queue-and-events.md) |
| 1m | Objetos de la portada y animaciones de música | [023](specs/023-cover-objects-and-music-animations.md) |
| 1n | Capas del notch y valores propios para la isla | [024](specs/024-notch-layers-and-island.md) |
| 1o | Crear y editar eventos como en Calendario | [025](specs/025-quick-add-calendar.md) |
| 1p | Aviso de versión nueva | [026](specs/026-update-notice.md) |
| 1q | Consumo y estabilidad | [027](specs/027-energy-and-stability.md) |
| 2a | Español e inglés | [028](specs/028-spanish-and-english.md) |
| 2b | Pantalla completa, apps excluidas y gestos | [029](specs/029-full-screen-and-gestures.md) |
| 2c | Accesos, modo enfoque, nota y espejo | [030](specs/030-actions-focus-note-mirror.md) |
| 6 | Notarización con Developer ID | pendiente |

## Cómo usarlos con agentes

1. El agente lee `CLAUDE.md` (raíz) y este índice.
2. Para una funcionalidad nueva, rellena primero el spec con `.claude/agents/spec-writer.md`.
3. Después de implementar, `.claude/agents/swift-reviewer.md` revisa el diff contra las restricciones de `CLAUDE.md`.
4. `./scripts/verify.sh` debe pasar antes de entregar.
5. Si una decisión cambia, se actualiza el ADR o se crea uno nuevo, no se edita en silencio.

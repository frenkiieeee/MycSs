# 022 Cola de avisos, solo en MycSs y más avisos del Mac

Estado: hecho (falta probar el aviso nativo de dispositivos con hardware)

## Objetivo
Que varios avisos a la vez se vean todos, que no salgan dos veces (notch y macOS) y que el notch cuente más cosas del Mac.

## No objetivos
- Pedir permisos nuevos.
- Ocultar avisos que macOS no deja cerrar.

## Datos
- Base de Notification Centre (spec 006): se lee entera en cada escritura, fuera del hilo principal.
- `NotificationQueue` (pura): carril de apps, agrupado por app, y carril de avisos del Mac, donde uno del mismo tipo reemplaza al anterior.
- Avisos del Mac: CoreAudio (salida de audio, micrófono), IOKit (batería, ratón y teclado), `system_profiler` (batería de auriculares), `NSWorkspace` (discos), `NSScreen` (pantallas), `Network` (internet).

## Interfaz
- Con más avisos esperando, cada uno se ve al menos 1,8 s y aparece «+N». Con 4 o más de una app, el título los resume. Apuntar con el ratón detiene la cola.
- «Solo notch» es la regla de las apps nuevas cuando hay Accesibilidad; sin ella, «Notch y sistema». Las reglas elegidas por app no cambian.
- Capas nuevas, cada una con su interruptor en Notch, Avisos: salida de audio, batería baja (20 y 10 %), batería baja de auriculares, ratón o teclado, disco externo, pantalla externa, internet, micrófono (apagado por defecto).

## Permisos y riesgos
- Cerrar un aviso de macOS también lo quita del Centro de notificaciones.
- El aviso nativo de dispositivos puede no exponer una acción de cerrar. `--banner-probe --devices` lo comprueba.

## Verificación
`./scripts/verify.sh` (cola con ráfagas de 2, 5 y 30; base sintética con 30 avisos) y `./scripts/verify.sh --notch`. A mano: AirPods, cargador y varios mensajes seguidos.

## Preguntas abiertas
Qué proceso dibuja el aviso nativo de dispositivos en macOS 27.

# 025 Crear y editar eventos como en Calendario

Estado: hecho

## Objetivo
Crear un evento o un recordatorio con todo lo que ofrece Calendario de macOS, con el aspecto del notch, y editar o borrar los eventos desde el widget.

## No objetivos
- Invitados, zonas horarias o tiempo de viaje.
- Editar toda una serie repetida: los cambios son de esa repetición.

## Datos
EventKit (spec 009). Nada sale de la Mac.

## Interfaz
- Escribir «Comida con Marta mañana 14:00» rellena día y hora (español e inglés); se ve lo entendido y se puede cambiar.
- Título, calendario con su color, todo el día, inicio y fin (el fin se mueve con el inicio). En «Más opciones»: lugar, repetición, aviso, enlace y notas.
- Mes propio con puntos en los días ocupados y aviso si el evento se solapa con otro.
- Recordatorio: lista, fecha, hora y prioridad.
- Se cierra solo con Esc, Cancelar o un clic fuera. Pulsar un evento del widget lo abre; borrar pide confirmación.

## Permisos y riesgos
Los de Calendario y Recordatorios, como antes. Solo desde el `.app`.

## Verificación
`./scripts/verify.sh` (texto, fechas, solapes, cambio de hora) y `./scripts/verify.sh --notch` (crear, editar y borrar con la agenda de demostración). A mano: en un calendario de prueba.

## Preguntas abiertas
Formato de fechas del mes: sale en el idioma que macOS dé a la app, como el resto del notch. ¿Forzar español? Por confirmar.

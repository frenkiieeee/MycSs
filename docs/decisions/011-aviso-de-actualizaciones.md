# 011 Comprobar actualizaciones una vez al día

Estado: aceptada (2026-12-24)

## Contexto
La 006 decidió que las actualizaciones solo se comprueban con un botón. Así quien ya tiene MycSs no se entera de que hay arreglos.

## Decisión
La app consulta la última release de GitHub una vez al día y avisa en el notch y en el menú. Activado por defecto, con un interruptor en «Acerca de». No descarga ni instala sola. Sustituye solo ese punto de la 006.

## Consecuencias
- Hay una petición en segundo plano sin datos del usuario, y se dice en los README.
- Solo avisa de releases numeradas: hay que publicarlas para que llegue algo.
- Quien tenga una versión anterior a esta no recibe el aviso y debe actualizar a mano una vez.

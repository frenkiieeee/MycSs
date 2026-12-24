# 026 Aviso de versión nueva

Estado: hecho (falta ver el aviso con una release real)

## Objetivo
Enterarse de que hay una versión nueva sin tener que buscarla, y poder comprobarlo a mano.

## No objetivos
Descargar o instalar solo. Sin notarizar, una actualización automática no es de fiar (ADR 006 y 011). Las compilaciones nightly no se anuncian.

## Datos
`GET /repos/frenkiieeee/MycSs/releases/latest` de GitHub, sin datos del usuario. En `UserDefaults`: fecha de la última comprobación, versión encontrada y versión ya avisada.

## Interfaz
- A los 30 s de abrir y una vez cada 24 h. Si falla, se calla y reintenta a la hora.
- El notch avisa una vez por versión; pulsarlo abre «Acerca de». Con el notch oculto se reintenta después.
- El menú muestra «Actualizar a la X.Y.Z…» o «Buscar actualizaciones…».
- «Acerca de»: buscar, descargar el DMG, ver novedades, pasos para instalar y el interruptor del aviso.

## Permisos y riesgos
Ninguno nuevo. GitHub limita las consultas sin sesión a 60 por hora e IP.

## Verificación
`./scripts/verify.sh` (comparación de versiones, elección del DMG, intervalo). El aviso real solo se ve con una release numerada más nueva que la instalada.

## Preguntas abiertas

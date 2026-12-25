# 028 Español e inglés

Estado: hecho

## Objetivo
Que MycSs se pueda usar entera en español o en inglés, y que ningún texto nuevo salga sin traducir.

## No objetivos
Otros idiomas, traducir las letras de las canciones, traducir el log y las pruebas (están en inglés).

## Datos
- El texto se escribe en español en el código, dentro de `tr("…")`; ese texto es la clave. El inglés está en `Resources/en.lproj/Localizable.strings` ([ADR 012](../decisions/012-idioma-propio.md)).
- La elección se guarda en `language` (`automatic`, `spanish`, `english`). Al elegir uno se escribe también `AppleLanguages` de la app, que es lo que miran los paneles de macOS.
- Los permisos del sistema se explican en `Info.plist` (inglés, en `build-app.sh`) y `Resources/es.lproj/InfoPlist.strings` (español).

## Interfaz
- General, «Idioma»: El de la Mac (por defecto), Español, English. Menús, ajustes y notch cambian al momento; lo de macOS, al volver a abrir.
- «El de la Mac» toma el primero de los idiomas del sistema que sea español o inglés; si no hay ninguno, inglés.
- Los días y los meses van en el idioma elegido, con la región de la Mac (formato de hora, primer día de la semana).
- El panel de eventos entiende fechas en los dos idiomas: «3 de enero», «January 3rd», «5th of February».

## Permisos y riesgos
Ningún permiso nuevo. Quien tenga la Mac con el inglés en primer lugar verá MycSs en inglés al actualizar, aunque antes estaba en español: se cambia en General.

## Verificación
- `./scripts/verify.sh` ejecuta `scripts/check-strings.py`: falla con un texto sin inglés, una clave repetida o sin uso, valores que no cuadran o un texto en pantalla fuera de `tr()`.
- `--selftest-pure`: elección del idioma, valores, contextos y meses.
- Textos cortados: `--lang=en --demo --settings-pages /tmp/p` dibuja cada página de los ajustes entera; `--lang=en` sirve también con `--notch-snapshot` y `--cards-snapshot`.

## Preguntas abiertas

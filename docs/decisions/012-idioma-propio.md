# 012 Los textos se traducen con `tr`, y el español es la clave

Estado: aceptada (2026-12-25)

## Contexto
La app tiene unos 590 textos en español repartidos por el código. Hay que ofrecerlos en inglés sin Xcode (no hay `.xcstrings` ni extracción automática con Command Line Tools), y el binario de `swift build`, que se usa para probar, no tiene recursos.

## Decisión
- Una función propia, `tr("Quedan \(minutes) min")`, busca el inglés en `en.lproj/Localizable.strings`. La clave es el texto en español con `%@` en el lugar de cada valor.
- No se usa `String(localized:)` ni la traducción automática de `Text("…")`: dependen del idioma con el que arrancó el proceso, así que cambiarlo exigiría reiniciar, y no encuentran el archivo fuera del `.app`.
- `scripts/check-strings.py` lee el código y exige que cada texto tenga su inglés.

## Consecuencias
- El idioma cambia al momento y se puede probar con `--lang=en`.
- Cambiar una coma en español cambia la clave: hay que cambiarla también en el archivo (el comprobador lo dice).
- Un texto español que necesita dos en inglés lleva contexto: `tr("Inicio", context: "sesión")` y la clave `"Inicio#sesión"`.
- Un tercer idioma es otro archivo y otro caso en `Language`; no hay plurales automáticos.

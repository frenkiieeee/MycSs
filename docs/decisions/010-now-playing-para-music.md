# 010 El Now Playing del sistema como respaldo de Apple Music

**Decisión:** cuando `current track` de Music falla, usar el aviso distribuido `com.apple.Music.playerInfo` y, si no basta, la misma librería cargada por `perl` de la [008](008-now-playing-con-perl.md), filtrada por `com.apple.Music`.

**Por qué:** desde macOS 26 hay informes de que `current track` falla con canciones de streaming que no están en la biblioteca, y AppleScript sigue siendo la vía principal ([001](001-applescript-no-mediaremote.md)). El aviso no cuesta nada pero solo cuenta cambios posteriores al arranque; Now Playing cubre ese hueco.

**Coste:** el proceso de `perl` corre mientras haga falta (lo comparten el navegador y Music, y se cuenta quién lo pide). Depende de que `perl` conserve el permiso, como en la 008.

**Revertir:** quitar `MusicPlayerInfo` y `AppleMusicSource.resolve`.

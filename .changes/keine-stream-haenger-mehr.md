# Hänger bei Live-Streams, Filmen und Serien behoben

## Was wurde verbessert?

### macOS / Flutter-Player
- **Kein Hängen mehr an Segment-Grenzen & beim Spulen**: `reconnect_at_eof=1` wurde aus `stream-lavf-o` entfernt (verursachte bei HLS-Segmenten und Filmen/Serien Endlos-Hänger an jedem normalen HTTP-EOF).
- **Flüssige Live-Wiedergabe ohne Dauer-Pufferpausen**: `cache-pause-initial=no` und reduziertes `cache-pause-wait` (0,3 s bei Live TV) verhindern ständiges Einfrieren bei Echtzeit-Streams; doppelte `User-Agent`-Header wurden beseitigt und `hwdec=auto` bleibt mit `media_kit` abgestimmt.
- **Automatische Hänger-Erkennung**: Bleibt ein Stream wegen einer abgebrochenen Server-Verbindung länger als 14 s im Puffer hängen, verbindet sich der Player automatisch neu bzw. wechselt das Format.

### LG webOS TV & Hilfsdienst
- **Korrekte Starfish-Wiedergabe**: `mediaOption` wird auf LG webOS nur noch gezielt für HLS (`.m3u8`) ohne fehlerhaftes `adaptiveStreaming`-Objekt auf MP4/MKV/TS genutzt, mit automatischem Fallback auf direkte URL ohne `mediaOption`.
- **Formatwechsel auch bei laufenden Hängern**: Hängt ein Live-Stream mehrfach mitten in der Wiedergabe, wechselt der TV-Player automatisch zwischen `.m3u8` und `.ts`.
- **Tote Keep-Alive-Verbindungen im Proxy**: Der Hilfsdienst erkennt abgerissene Keep-Alive-Sockets (`ECONNRESET` / `socket hang up`) und baut sofort eine frische Verbindung auf, statt 30 s bis zum Timeout zu hängen.

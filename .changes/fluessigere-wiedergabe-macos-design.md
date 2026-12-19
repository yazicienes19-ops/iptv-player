# Flüssigere Streams, schnelleres TV und neues MacBook-Design

## Was wurde verbessert?

### Wiedergabe & Playlist-Kompatibilität (Mac, TV, Handy)
- **Automatisches Format- und User-Agent-Fallback**: Live-Sender wechseln bei Problemen automatisch zwischen MPEG-TS (`.ts`) und HLS (`.m3u8`) sowie kompatiblen User-Agents (`IPTV Smarters`, `VLC`, `TiviMate`) und merken sich die funktionierende Kombination pro Playlist.
- **Hardware-Dekodierung & Anti-Ruckel-Puffer**: `libmpv` nutzt jetzt standardmäßig GPU-/VideoToolbox-Dekodierung, FFmpeg-Auto-Reconnect bei kurzen Server-Aussetzern und wählbare Puffer-Profile (`Schnellstart`, `Ausgewogen`, `Stabil`).
- **1-Verbindungs-Accounts & M3U-Header**: Kein doppelter Vorab-Abruf mehr auf Xtream-Live-HLS-Streams; volle Unterstützung für M3U-Header (`#EXTVLCOPT` und `|User-Agent=...&Referer=...`), selbstsignierte IPTV-Zertifikate und separate HLS-Untertitel.
- **1-Klick-Formatwechsel & Playlist-Aktualisierung**: Live-Format (`HLS`/`TS`) direkt im Player umschaltbar; Playlists per Knopf oder `⌘R` neu laden.

### LG-Fernseher (webOS) – deutlich flüssiger
- **Stall-Watchdog-Fehler behoben**: Laufende Streams werden nicht mehr fälschlich alle 15 Sekunden abgebrochen.
- **Schnellerer Hilfsdienst (Proxy)**: Gemeinsame Keep-Alive-Verbindungen für HTTP/HTTPS (ohne wiederholtes Zertifikat-Parsen pro Segment), Bild-Cache im Browser und kein Timeout-Abbruch mehr bei pausierten Filmen.
- **Direkte Hardware-Wiedergabe**: Kein dauerhaftes Umleiten aller Sender über den Proxy nach einem einzelnen Ausfall; nativer webOS-User-Agent direkt über `mediaOption` sowie `.m3u8`↔`.ts`-Fallback.
- **Flüssige Fernbedienung**: Gecachtes Raster-Layout, direkte Fokuswechsel ohne Neuaufbau, gestaffelter Katalog-Start ohne Hänger und reduzierte Grafikeffekte für Chrome 53.

### MacBook-Oberfläche
- **Randloses macOS-Fenster**: Kino-Banner und schwebende Glas-Seitenleiste fließen nahtlos bis unter die macOS-Fensterknöpfe.
- **Überarbeitetes Cinema-Design**: Tieferes Obsidian-Farbschema, schwebende Milchglas-Steuerleiste im Player, moderne Telemetrie-Pills im Live-Panel, sauberere Titel ohne Länder-Anhängsel (`_tr`, `-DE`, `✪`) und macOS-Tastenkürzel (`⌘1`–`⌘6`, `⌘R`, `⌘,`).

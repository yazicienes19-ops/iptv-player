# Turbo-Downloads mit bis zu 6 parallelen Verbindungen

## Was wurde verbessert?

### Schnellere & stabilere Downloads
- **Turbo-Modus (bis zu 6 Verbindungen)**: Filme und Serien ab 16 MB werden jetzt standardmäßig mit bis zu 6 parallelen HTTP-Range-Verbindungen geladen — auch bei Konten mit Live-Limit 1 (viele VOD-Server erlauben mehrere Verbindungen). Lehnt ein Server weitere Verbindungen ab (`403`/`429`), fällt IpFlix automatisch und ohne Abbruch zurück. Direkt in der Downloads-Ansicht per „Turbo (6×)“-Schalter ein- und ausschaltbar.
- **256-KB-Schreibpuffer & kein gzip-Overhead**: Videodateien werden ohne `Accept-Encoding: gzip` (`autoUncompress: false`) über bis zu 12 Host-Sockets geladen und gebündelt in 256-KB-Blöcken auf die Platte geschrieben.
- **Automatisches Weiterladen**: Kurzzeitige Verbindungsabbrüche mitten im Film werden bis zu zweimal automatisch ab dem letzten Byte fortgesetzt.
- **Live-Geschwindigkeit & Restzeit**: Aktive Downloads zeigen jetzt direkt die aktuelle Datenrate (`MB/s`) und die geschätzte Restzeit an.

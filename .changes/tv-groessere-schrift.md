# Größere, besser lesbare Schrift auf dem Fernseher

## Was wurde verbessert?

### Fernseher-Lesbarkeit (LG webOS TV)
- **Kein ungewolltes Schrumpfen mehr**: Ein Fehler im Stylesheet (`@media (max-width: 1440px)`) hatte Fernseher mit 1280×720-Viewport auf winzige 12px-Basisschrift geschrumpft. Smart-TVs werden jetzt erkannt (`is-tv`) und behalten immer die große proportionale 10-Fuß-Skalierung.
- **Deutlich größere Basisschrift (+22 bis +40 %)**: Die Grundschrift auf 1080p/4K-Fernsehern wurde von `100vw / 98` (~19,6 px) auf `100vw / 78` (~24,6 px) angehoben.
- **Alle kleinen Texte hochskaliert**: Seitenleiste, Kategorien, Sendernamen, Film-/Serientitel, Handlungsbeschreibungen, Episoden, Suchergebnisse, IMDb-Badges sowie Titel, Uhrzeit und Zeitleiste im Vollbild-Player sind jetzt vom Sofa aus mühelos lesbar.

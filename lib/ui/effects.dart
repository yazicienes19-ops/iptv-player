/// Grafikeffekte je Gerät.
///
/// Fernseher und TV-Sticks haben schwache Grafikchips: Weichzeichner (Milchglas,
/// unscharfe Poster) kosten dort pro Bild so viel, dass die App ruckelt und auf die
/// Fernbedienung verspätet reagiert. Mit [reduced] zeichnen diese Stellen stattdessen
/// deckende Flächen und Verläufe.
abstract final class Effects {
  static bool reduced = false;
}

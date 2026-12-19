// Katalog-Kern für den Hintergrund-Thread (catalog-worker.js) und den Hauptthread.
// Große Anbieterlisten (über 150.000 Filme) blockieren den Fernseher beim Einlesen
// minutenlang. Darum liest der Worker die ganze Liste und gibt nur kleine,
// begrenzte Ausschnitte an die Oberfläche. ES2015, kein DOM.
'use strict';

(function (scope) {
  function text(value) {
    return typeof value === 'string' && value.trim() ? value.trim() : null;
  }

  function asList(data) {
    if (Array.isArray(data)) return data;
    if (data && typeof data === 'object') return Object.keys(data).map((k) => data[k]);
    return [];
  }

  /// Gleiche Form wie Xtream.prototype.item in providers.js.
  function xtreamItem(json, section) {
    const id = String(json.stream_id != null ? json.stream_id : json.series_id);
    return {
      kind: section,
      id: id,
      name: text(json.name) || 'Ohne Namen',
      logo: text(json.stream_icon) || text(json.cover),
      catId: json.category_id == null ? null : String(json.category_id),
      ext: text(json.container_extension) || 'mp4',
      rating: parseFloat(json.rating) || null,
      year: text(json.year) || (text(json.releaseDate) || '').slice(0, 4) || null,
      addedAt: json.added != null ? json.added : json.added_at,
      imdbId: text(json.imdb_id || json.imdb),
      genres: Array.isArray(json.genres) ? json.genres : text(json.genre),
      director: text(json.director),
      cast: text(json.cast || json.actors),
      num: json.num,
    };
  }

  /// Wie fingerprint in library.js; muss identisch bleiben.
  function fingerprint(value) {
    const str = String(value || '');
    let a = 2166136261;
    let b = 5381;
    for (let i = 0; i < str.length; i++) {
      a = Math.imul(a ^ str.charCodeAt(i), 16777619);
      b = Math.imul(b, 33) ^ str.charCodeAt(i);
    }
    return (a >>> 0).toString(16) + '-' + (b >>> 0).toString(16);
  }

  function personalKey(item) {
    return item.kind + ':' + fingerprint(item.url || item.id);
  }

  function fold(value) {
    let result = String(value || '').toLowerCase();
    if (result.normalize) result = result.normalize('NFD').replace(/[\u0300-\u036f]/g, '');
    return result.replace(/ß/g, 'ss').replace(/ı/g, 'i').replace(/[^a-z0-9]+/g, ' ').trim();
  }

  function addedTime(value) {
    if (value == null || value === '') return 0;
    const number = Number(value);
    if (Number.isFinite(number)) return number < 100000000000 ? number * 1000 : number;
    return Date.parse(String(value)) || 0;
  }

  function allowedSet(cats) {
    if (!cats) return null;
    const set = Object.create(null);
    cats.forEach((id) => { set[id] = true; });
    return set;
  }

  /// Begrenzter Ausschnitt: die neuesten, die am besten bewerteten und
  /// ausdrücklich gewünschte Einträge (Verlauf, Sehzeit).
  function pool(items, options) {
    const opts = options || {};
    const allowed = allowedSet(opts.cats);
    const wanted = opts.keys && opts.keys.length ? allowedSet(opts.keys) : null;
    const visible = [];
    const result = [];
    const seen = Object.create(null);
    function take(item) {
      const key = item.kind + ':' + item.id;
      if (seen[key]) return;
      seen[key] = true;
      result.push(item);
    }
    for (let i = 0; i < items.length; i++) {
      const item = items[i];
      if (wanted && wanted[personalKey(item)]) take(item);
      if (!allowed || allowed[item.catId]) visible.push(item);
    }
    if (opts.newest) {
      visible.map((item, i) => ({ item: item, t: addedTime(item.addedAt), i: i }))
        .sort((a, b) => b.t - a.t || a.i - b.i)
        .slice(0, opts.newest)
        .forEach((entry) => take(entry.item));
    }
    if (opts.rated) {
      visible.filter((item) => item.rating > 0)
        .sort((a, b) => b.rating - a.rating)
        .slice(0, opts.rated)
        .forEach(take);
    }
    if (opts.first) visible.slice(0, opts.first).forEach(take);
    return result;
  }

  /// Grobe Vorauswahl: alle Wörter der Anfrage kommen im Namen vor.
  /// Feine Rangfolge und Tippfehler übernimmt danach catalogSearch im Hauptthread.
  function search(items, query, options) {
    const opts = options || {};
    const words = fold(query).split(' ').filter((w) => w.length > 0);
    if (!words.length) return [];
    const allowed = allowedSet(opts.cats);
    const limit = opts.limit || 300;
    const exact = [];
    const partial = [];
    const phrase = words.join(' ');
    for (let i = 0; i < items.length; i++) {
      const item = items[i];
      if (allowed && !allowed[item.catId]) continue;
      const name = fold(item.name);
      if (name.indexOf(words[0]) < 0) continue;
      let all = true;
      for (let w = 1; w < words.length && all; w++) all = name.indexOf(words[w]) >= 0;
      if (!all) continue;
      (name.indexOf(phrase) >= 0 ? exact : partial).push(item);
      if (exact.length >= limit) break;
    }
    return exact.concat(partial).slice(0, limit);
  }

  scope.CatalogCore = {
    asList: asList,
    xtreamItem: xtreamItem,
    personalKey: personalKey,
    pool: pool,
    search: search,
  };
})(typeof self !== 'undefined' ? self : window);

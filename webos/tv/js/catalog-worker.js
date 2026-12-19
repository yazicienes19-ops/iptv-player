// Hintergrund-Thread: lädt ganze Anbieterlisten, damit Einlesen und Durchsuchen
// die Fernbedienung nicht blockieren. Die Oberfläche erhält nur Ausschnitte.
'use strict';

importScripts('catalog-core.js');

const Core = self.CatalogCore;
const catalogs = Object.create(null);

function load(key, url, kind) {
  if (!catalogs[key]) {
    catalogs[key] = fetch(url)
      .then((response) => {
        if (!response.ok) throw new Error('Server-Fehler ' + response.status + '.');
        return response.text();
      })
      .then((body) => {
        let data;
        try {
          data = JSON.parse(body);
        } catch (e) {
          throw new Error('Ungültige Antwort vom Server.');
        }
        body = null;
        const list = Core.asList(data);
        const items = new Array(list.length);
        for (let i = 0; i < list.length; i++) items[i] = Core.xtreamItem(list[i], kind);
        return items;
      });
    catalogs[key].catch(() => delete catalogs[key]);
  }
  return catalogs[key];
}

self.onmessage = (event) => {
  const msg = event.data || {};
  const reply = (result) => self.postMessage({ id: msg.id, result: result });
  const fail = (error) => self.postMessage({ id: msg.id, error: (error && error.message) || String(error) });
  try {
    if (msg.op === 'load') {
      load(msg.key, msg.url, msg.kind).then((items) => reply(items.length), fail);
    } else if (msg.op === 'pool') {
      load(msg.key, msg.url, msg.kind).then((items) => reply(Core.pool(items, msg.options)), fail);
    } else if (msg.op === 'search') {
      load(msg.key, msg.url, msg.kind).then((items) => reply(Core.search(items, msg.query, msg.options)), fail);
    } else if (msg.op === 'searchMany') {
      load(msg.key, msg.url, msg.kind).then((items) => {
        const seen = Object.create(null);
        const result = [];
        (msg.queries || []).forEach((query) => {
          Core.search(items, query, { limit: msg.limit || 40 }).forEach((item) => {
            if (seen[item.id]) return;
            seen[item.id] = true;
            result.push(item);
          });
        });
        reply(result);
      }, fail);
    } else if (msg.op === 'forget') {
      Object.keys(catalogs).forEach((key) => { delete catalogs[key]; });
      reply(true);
    } else {
      fail(new Error('Unbekannter Auftrag.'));
    }
  } catch (e) {
    fail(e);
  }
};

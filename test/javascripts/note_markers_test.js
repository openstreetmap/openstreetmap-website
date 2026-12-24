//= require jquery
//= require js-cookie/dist/js.cookie
//= require osm
//= require leaflet/dist/leaflet-src
//= require leaflet.osm
//= require leaflet.map
//= require index/layers/notes

describe("note markers", function () {
  const originalFetch = window.fetch;
  const originalMaxNoteRequestArea = OSM.MAX_NOTE_REQUEST_AREA;
  const originalApiVersion = OSM.API_VERSION;

  afterEach(function () {
    window.fetch = originalFetch;
    OSM.MAX_NOTE_REQUEST_AREA = originalMaxNoteRequestArea;
    OSM.API_VERSION = originalApiVersion;
  });

  function feature(id, status, comments, created) {
    return {
      type: "Feature",
      geometry: { type: "Point", coordinates: [0, 0] },
      properties: { id, status, comments, date_created: created }
    };
  }

  function opacity(item) {
    const match = item.options.icon.options.html.match(/--marker-fill-opacity: ([\d.]+)/);
    return match ? Number(match[1]) : null;
  }

  function makeLayer() {
    const handlers = {};
    const markers = {};
    const layer = {
      on(name, callback) {
        handlers[name] = callback;
        return this;
      },
      addLayer(marker) { markers[marker.id] = marker; },
      removeLayer(marker) { delete markers[marker.id]; },
      clearLayers() {},
      handlers,
      markers
    };
    const mapHandlers = {};
    const map = {
      noteLayer: layer,
      on(name, callback) { mapHandlers[name] = callback; },
      off() {},
      fire() {},
      getBounds() { return { getSize: () => 1, toBBoxString: () => "0,0,1,1" }; }
    };
    OSM.MAX_NOTE_REQUEST_AREA = 2;
    OSM.API_VERSION = "0.6";
    OSM.initializeNotesLayer(map);
    return { layer, handlers };
  }

  it("keeps ordinary marker defaults and existing status icons", function () {
    const ordinary = OSM.getMarker({ icon: "exclam" });
    expect(ordinary.options.html).not.to.contain("marker-fill-opacity");
    expect(OSM.noteMarkers.closed).to.exist;
    expect(OSM.noteMarkers.open).to.exist;
  });

  it("includes an independent fill opacity value in each marker icon", function () {
    const first = OSM.getMarker({ icon: "exclam", fillOpacity: 0.5 });
    const second = OSM.getMarker({ icon: "exclam", fillOpacity: 0.35 });
    expect(first.options.html).to.contain("--marker-fill-opacity: 0.5");
    expect(second.options.html).to.contain("--marker-fill-opacity: 0.35");
    expect(first.options.html).not.to.equal(second.options.html);
  });

  it("computes bounded monotonic activity opacity, using latest valid activity", function () {
    const now = Date.now();
    const daysAgo = days => new Date(now - (days * 86400000)).toISOString();
    const makeOpacity = (days, comments = [], created = daysAgo(days)) => {
      const { layer, handlers } = makeLayer();
      const oldFetch = window.fetch;
      window.fetch = () => Promise.resolve({
        json: () => Promise.resolve({
          features: [feature(1, "open", comments, created)]
        })
      });
      handlers.add();
      return new Promise(resolve => setTimeout(() => {
        window.fetch = oldFetch;
        resolve(opacity(layer.markers[1]));
      }, 0));
    };

    return makeOpacity(0)
      .then(value0 => makeOpacity(7).then(value1 => [value0, value1]))
      .then(values => makeOpacity(30).then(value => values.concat(value)))
      .then(values => makeOpacity(180).then(value => values.concat(value)))
      .then(values => makeOpacity(365).then(value => values.concat(value)))
      .then(values => makeOpacity(1825).then(value => values.concat(value)))
      .then(values => makeOpacity(2000).then(value => values.concat(value)))
      .then(values => makeOpacity(1, [{ date: daysAgo(100) }, { date: daysAgo(7) }]).then(value => values.concat(value)))
      .then(values => makeOpacity(1, [{ date: "invalid" }], daysAgo(30)).then(value => values.concat(value)))
      .then(values => makeOpacity(1, [{ date: new Date(now + 86400000).toISOString() }], daysAgo(30)).then(value => values.concat(value)))
      .then(values => makeOpacity(1, [], "invalid").then(value => values.concat(value)))
      .then(values => {
        expect(values[0]).to.be.closeTo(0.8, 0.001);
        expect(values[5]).to.be.closeTo(0.35, 0.001);
        expect(values[6]).to.be.closeTo(0.35, 0.001);
        expect(values[0]).to.be.greaterThan(values[1]);
        expect(values[1]).to.be.greaterThan(values[2]);
        expect(values[2]).to.be.greaterThan(values[3]);
        expect(values[3]).to.be.greaterThan(values[4]);
        expect(values[4]).to.be.greaterThan(values[5]);
        expect(values[7]).to.be.closeTo(values[1], 0.001);
        expect(values[8]).to.be.closeTo(values[2], 0.001);
        expect(values[9]).to.be.closeTo(0.8, 0.001);
        expect(values[10]).to.be.closeTo(0.8, 0.001);
      });
  });

  it("refreshes existing markers and preserves opacity across status transitions", function () {
    const { layer, handlers } = makeLayer();
    const oldFetch = window.fetch;
    const request = properties => {
      window.fetch = () => Promise.resolve({
        json: () => Promise.resolve({
          features: [feature(9, properties.status, properties.comments, properties.date_created)]
        })
      });
      handlers.add();
    };
    request({ status: "open", comments: [], date_created: new Date(Date.now() - (1825 * 86400000)).toISOString() });
    return new Promise(resolve => setTimeout(resolve, 0)).then(() => {
      const marker = layer.markers[9];
      expect(opacity(marker)).to.be.closeTo(0.35, 0.001);
      request({ status: "closed", comments: [], date_created: new Date().toISOString() });
      return new Promise(resolve => setTimeout(resolve, 0)).then(() => {
        expect(layer.markers[9]).to.equal(marker);
        expect(marker.options.opacity).to.equal(0.8);
        expect(marker.options.icon).to.equal(OSM.noteMarkers.closed);
        request({ status: "open", comments: [{ date: new Date().toISOString() }], date_created: new Date().toISOString() });
        return new Promise(resolve => setTimeout(resolve, 0)).then(() => {
          expect(marker.options.opacity).to.equal(1);
          expect(opacity(marker)).to.be.closeTo(0.8, 0.001);
          window.fetch = oldFetch;
        });
      });
    });
  });
});

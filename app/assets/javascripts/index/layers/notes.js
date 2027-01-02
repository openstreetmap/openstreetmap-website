OSM.initializeNotesLayer = function (map) {
  let noteLoader;
  const noteLayer = map.noteLayer;
  let notes = {};

  noteLayer.on("add", () => {
    loadNotes();
    map.on("moveend", loadNotes);
    map.fire("overlayadd", { layer: noteLayer });
  }).on("remove", () => {
    if (noteLoader) noteLoader.abort();
    noteLoader = null;
    map.off("moveend", loadNotes);
    noteLayer.clearLayers();
    notes = {};
    map.fire("overlayremove", { layer: noteLayer });
  }).on("click", function (e) {
    if (e.layer.id) {
      OSM.router.click(e.originalEvent, "/note/" + e.layer.id);
    }
  });

  function getNoteInactivityDays(feature) {
    const properties = feature.properties;
    const latestCommentDate = properties.comments?.at(-1)?.date;
    const commentTimestamp = Date.parse(latestCommentDate);
    const creationTimestamp = Date.parse(properties.date_created);
    const timestamp = Number.isFinite(commentTimestamp) ? commentTimestamp : creationTimestamp;

    if (!Number.isFinite(timestamp)) return 0;

    const millisecondsPerDay = 24 * 60 * 60 * 1000;

    return Math.max(0, (Date.now() - timestamp) / millisecondsPerDay);
  }

  function getNoteOpacity(feature) {
    const inactivityDays = getNoteInactivityDays(feature);
    const maxAge = 5 * 365;

    const normalizedAge =
      Math.log1p(Math.min(inactivityDays, maxAge)) /
      Math.log1p(maxAge);

    return Math.max(0.35, 0.8 - (0.45 * normalizedAge));
  }

  function getNoteIcon(feature) {
    const status = feature.properties.status;

    if (status !== "open") return OSM.noteMarkers[status];

    return OSM.getMarker({ icon: "exclam", fillOpacity: getNoteOpacity(feature) });
  }

  function updateMarker(old_marker, feature) {
    let marker = old_marker;
    const icon = getNoteIcon(feature);

    if (marker) {
      marker.setIcon(icon);
      marker.setOpacity(feature.properties.status === "open" ? 1 : 0.8);
    } else {
      let title;
      const description = feature.properties.comments[0];

      if (description?.action === "opened") {
        title = description.text;
      }

      marker = L.marker(feature.geometry.coordinates.reverse(), {
        icon,
        title,
        opacity: feature.properties.status === "open" ? 1 : 0.8,
        interactive: true
      });
      marker.id = feature.properties.id;
      marker.addTo(noteLayer);
    }
    return marker;
  }

  noteLayer.getLayerId = function (marker) {
    return marker.id;
  };

  function loadNotes() {
    const bounds = map.getBounds();
    const size = bounds.getSize();

    if (size <= OSM.MAX_NOTE_REQUEST_AREA) {
      const url = "/api/" + OSM.API_VERSION + "/notes.json?bbox=" + bounds.toBBoxString();

      if (noteLoader) noteLoader.abort();

      noteLoader = new AbortController();
      fetch(url, { signal: noteLoader.signal })
        .then(response => response.json())
        .then(success)
        .catch(() => {})
        .finally(() => noteLoader = null);
    }

    function success(json) {
      const oldNotes = notes;
      notes = {};
      for (const feature of json.features) {
        const marker = oldNotes[feature.properties.id];
        delete oldNotes[feature.properties.id];
        notes[feature.properties.id] = updateMarker(marker, feature);
      }

      for (const id in oldNotes) {
        noteLayer.removeLayer(oldNotes[id]);
      }
    }
  }
};

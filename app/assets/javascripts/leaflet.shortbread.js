L.OSM.Shortbread = L.OSM.MaplibreGL.extend({
  onMaplibreMap: function (maplibreMap) {
    maplibreMap.setStyle("https://vector.openstreetmap.org/styles/svwd/svwd03style.json");
  }
});

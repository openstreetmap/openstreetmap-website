//= require maplibre/i18n
//= require @maptiler/maplibre-gl-omt-language

L.OSM.OpenMapTiles = L.OSM.MaplibreGL.extend({
  initialize: function (options) {
    L.OSM.MaplibreGL.prototype.initialize.call(this, {
      style:
        "https://api.maptiler.com/maps/openstreetmap/style.json?key=" +
        options.apikey,
      ...options
    });
  },
  onMaplibreMap: function (maplibreMap) {
    OSM.MapLibre.setOMTMapLanguage(maplibreMap);
  }
});

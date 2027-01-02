
L.OSM.MaplibreGL = L.LayerGroup.extend({
  initialize: function (options) {
    L.LayerGroup.prototype.initialize.call(this, [], {
      ...options,
      attributionControl: false
    });
  },

  getAttribution: function () {
    return this.options.attribution;
  },

  onAdd: function (map) {
    L.LayerGroup.prototype.onAdd.call(this, map);
    // MapLibre and the maplibre-gl-leaflet plugin are ES modules.
    // Thus, they are loaded the first time one of these layers is added to a map.
    Promise.all([import("@maplibre/maplibre-gl-leaflet"), import("osm/maplibre")])
      .then(([{ MaplibreGL }]) => {
        // removed while loading
        if (this._map !== map || this._glLayer) return;
        this._glLayer = new MaplibreGL(this.options);
        this.addLayer(this._glLayer);
        this.onMaplibreMap(this._glLayer.getMaplibreMap());
      });
  },

  onRemove: function (map) {
    if (this._glLayer) {
      this.removeLayer(this._glLayer);
      this._glLayer = null;
    }
    L.LayerGroup.prototype.onRemove.call(this, map);
  },

  onMaplibreMap: function () {}
});

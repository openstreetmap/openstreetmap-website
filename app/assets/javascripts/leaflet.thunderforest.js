//= require maplibre/i18n

L.OSM.ThunderforestVector = L.OSM.MaplibreGL.extend({
  onMaplibreMap: function (maplibreMap) {
    const styleURL = "https://api.thunderforest.com/styles/" + this.options.styleName + "/style.json?key=" + this.options.apikey;
    maplibreMap.setStyle(styleURL);
  }
});

L.OSM.TransportMapVector = L.OSM.ThunderforestVector.extend({
  options: {
    styleName: "transport"
  }
});

L.OSM.TransportDarkMapVector = L.OSM.ThunderforestVector.extend({
  options: {
    styleName: "transport-dark"
  }
});

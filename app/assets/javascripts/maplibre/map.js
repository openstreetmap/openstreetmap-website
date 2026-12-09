//= require maplibre/controls
//= require maplibre/marker
//= require maplibre/popup

maplibregl.Map.prototype._getUIString = function (key) {
  return OSM.i18n.t(`javascripts.map.${key}`);
};

OSM.MapLibre.showWebGLError = function (container) {
  const containerElement =
    typeof container === "string" ? document.getElementById(container) : container;

  if (containerElement) {
    fetch("/panes/webgl_error")
      .then(response => response.text())
      .then(html => containerElement.innerHTML = html);
  }
};

OSM.MapLibre.Map = class extends maplibregl.Map {
  constructor({ allowRotation, ...options } = {}) {
    const rotationOptions = {};
    if (allowRotation === false) {
      Object.assign(rotationOptions, {
        rollEnabled: false,
        dragRotate: false,
        pitchWithRotate: false,
        bearingSnap: 180
      });
    }

    let map;
    try {
      map = super({
        // Style validation only affects debug output.
        // Style errors are usually reported to authors, who should validate the style in CI for better error messages.
        validateStyle: false,
        ...rotationOptions,
        ...options
      });
    } catch (error) {
      const structuredError = JSON.parse(error.message);
      if (structuredError.type === "webglcontextcreationerror") {
        OSM.MapLibre.showWebGLError(options.container);
      }
      // the constructor panicked => we need to re-throw
      throw error;
    }
    if (allowRotation === false) {
      map.touchZoomRotate.disableRotation();
      map.keyboard.disableRotation();
    }
    map.on("error", (event) => {
      // MapLibre only logs errors to the console when nothing listens for them
      console.error(event.error); // eslint-disable-line no-console
      // A failed tile load doesn't trigger a render, so if the last pending tile
      // fails then the "load" and "idle" events never fire without a repaint
      map.triggerRepaint();
    });
    return map;
  }

  getZoom() {
    // Convert MapLibre's 512px based zoom to OSM's 256px based zoom.
    return super.getZoom() + 1;
  }

  setZoom(zoom, ...args) {
    return super.setZoom(zoom - 1, ...args);
  }

  zoomTo(zoom, ...args) {
    return super.zoomTo(zoom - 1, ...args);
  }
};

OSM.MapLibre.SecondaryMap = class extends OSM.MapLibre.Map {
  constructor(options = {}) {
    const defaultHomeZoom = 11;
    super({
      container: "map",
      style: OSM.LAYER_DEFINITIONS[0].style,
      attributionControl: false,
      allowRotation: false,
      maxPitch: 0,
      center: OSM.home ? [OSM.home.lon, OSM.home.lat] : [0, 0],
      zoom: OSM.home ? defaultHomeZoom : 0,
      zoomSnap: 1.0,
      ...options
    });
  }
};

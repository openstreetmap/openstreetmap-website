//= require ./directions/endpoint
//= require ./directions/engines
//= require ./directions/route-output
/* global RouteOutput, Endpoint */

export default function (map) {
  let currentController = null; // the AbortController for the current route request if a route request is in progress
  let lastLocation = null;
  let chosenEngine;
  let initialHash = "";

  let sidebarReadyPromise = null;

  const routeOutput = RouteOutput(map);

  const endpointDragCallback = function (dragging) {
    if (!routeOutput.isVisible()) return;
    if (dragging && !chosenEngine.draggable) return;
    if (dragging && currentController) return;

    getRoute(false, !dragging);
  };

  const endpoints = [
    Endpoint(map, $("input[name='route_from']"), { icon: "start", color: "var(--marker-green)" }, endpointDragCallback, getRoute),
    Endpoint(map, $("input[name='route_to']"), { icon: "destination", color: "var(--marker-red)" }, endpointDragCallback, getRoute)
  ];

  const expires = new Date();

  expires.setFullYear(expires.getFullYear() + 10);

  const modeGroup = $(".routing_modes");
  const select = $("select#routing_engines");

  $(".directions_form .reverse_directions").on("click", function () {
    const coordFrom = endpoints[0].latlng,
          coordTo = endpoints[1].latlng;
    let routeFrom = "",
        routeTo = "";

    if (coordFrom) {
      routeFrom = coordFrom.lat + "," + coordFrom.lng;
    }

    if (coordTo) {
      routeTo = coordTo.lat + "," + coordTo.lng;
    }

    endpoints[0].swapCachedReverseGeocodes(endpoints[1]);

    OSM.router.route("/directions?" + new URLSearchParams({
      route: routeTo + ";" + routeFrom
    }));
  });

  $(".directions_form .btn-close").on("click", function (e) {
    e.preventDefault();
    $(".search_form input[name='query']").val(endpoints[1].value);
    OSM.router.route("/" + OSM.formatHash(map));
  });

  function setEngine(id) {
    const engines = OSM.directionsEngines;
    const desired = engines.find(engine => engine.id === id);

    if (!desired || (chosenEngine && chosenEngine.id === id)) return;

    chosenEngine = desired;

    const modes = engines
      .filter(engine => engine.provider === chosenEngine.provider)
      .map(engine => engine.mode);

    modeGroup
      .find("input[id]")
      .prop("disabled", function () {
        return !modes.includes(this.value);
      })
      .prop("checked", function () {
        return this.value === chosenEngine.mode;
      });

    const providers = engines
      .filter(engine => engine.mode === chosenEngine.mode)
      .map(engine => engine.provider);

    select
      .find("option[value]")
      .prop("disabled", function () {
        return !providers.includes(this.value);
      });
    select.val(chosenEngine.provider);
  }

  function getRoute(fitRoute = true, reportErrors = true) {
    // Cancel any route that is already in progress
    if (currentController) currentController.abort();

    const points = endpoints.map(p => p.latlng);

    if (!points[0] || !points[1]) return;

    $(".navbar-toggler:not(.collapsed)").trigger("click");

    const hash = initialHash;
    map.setSidebarOverlaid(false);
    if (hash) map.setState(OSM.parseHash(hash), { animate: false });

    OSM.router.replace("/directions?" + new URLSearchParams({
      engine: chosenEngine.id,
      route: points.map(p => `${p.lat},${p.lng}`).join(";")
    }) + hash);

    $("#directions_loader").prop("hidden", false);
    $("#directions_error").prop("hidden", true).empty();
    $("#directions_route").prop("hidden", true);
    const requestController = new AbortController();
    currentController = requestController;
    chosenEngine.getRoute(points, requestController.signal).then(async function (route) {
      await sidebarLoaded();
      $("#directions_route").prop("hidden", false);
      routeOutput.write(route);

      if (fitRoute && !hash) {
        routeOutput.fit();
      }
    }).catch(async function (error) {
      if (error.name === "AbortError") return;

      await sidebarLoaded();
      routeOutput.remove();

      if (reportErrors) {
        $("#directions_error")
          .prop("hidden", false)
          .html("<div class=\"alert alert-danger\">" + OSM.i18n.t("javascripts.directions.errors.no_route") + "</div>");
      }
    }).finally(function () {
      if (currentController !== requestController) return;

      $("#directions_loader").prop("hidden", true);
      currentController = null;
    });
  }

  function closeButtonListener(e) {
    e.stopPropagation();
    routeOutput.remove();
    sidebarReadyPromise = null;
    map.setSidebarOverlaid(true);
  }

  setEngine("fossgis_osrm_car");
  setEngine(OSM.cookies.get("_osm_directions_engine"));

  modeGroup.on("change", "input[name='modes']", function (e) {
    setEngine(chosenEngine.provider + "_" + e.target.value);
    OSM.cookies.set("_osm_directions_engine", chosenEngine.id, { expires });
    getRoute();
  });

  select.on("change", function (e) {
    setEngine(e.target.value + "_" + chosenEngine.mode);
    OSM.cookies.set("_osm_directions_engine", chosenEngine.id, { expires });
    getRoute();
  });

  $(".directions_form").on("submit", function (e) {
    e.preventDefault();
    getRoute();
  });

  $(".routing_marker_column span").on("dragstart", function (e) {
    const dt = e.originalEvent.dataTransfer;

    dt.effectAllowed = "move";

    const jqthis = $(this);

    dt.setData("text", JSON.stringify(jqthis.data()));

    if (dt.setDragImage) {
      const img = jqthis.clone()
        .appendTo(document.body);

      img.find("svg")
        .toggleClass("position-absolute bottom-100 end-100")
        .attr({ width: "25", height: "40" });
      dt.setDragImage(img.get(0), 12, 21);
      setTimeout(() => img.remove(), 0);
    }
  });

  function sendStartingLocation({ latlng: { lat, lng } }) {
    map.fire("startinglocation", { lat, lng });
  }

  function startingLocationListener({ lat, lng }) {
    if (endpoints[0].value) return;

    endpoints[0].setValue(`${lat}, ${lng}`);
  }

  map
    .on("locationfound", ({ latlng: { lat, lng } }) => lastLocation = { lat, lng })
    .on("locateactivate", () => {
      map.once("startinglocation", startingLocationListener);
    });

  function initializeFromParams() {
    const params = new URLSearchParams(location.search),
          route = (params.get("route") || "").split(";");

    if (params.has("engine")) setEngine(params.get("engine"));

    const lastLocationAsString = lastLocation ? `${lastLocation.lat}, ${lastLocation.lng}` : "";
    // Setting both coordinates starts the route request synchronously.
    initialHash = OSM.parseHash().center ? location.hash : "";
    endpoints[0].setValue(params.get("from") || route[0] || lastLocationAsString);
    endpoints[1].setValue(params.get("to") || route[1] || "");
    initialHash = "";
  }

  function enableListeners() {
    $("#sidebar .sidebar-close-controls button").on("click", closeButtonListener);

    $("#map").on("dragend dragover", function (e) {
      e.preventDefault();
    });

    $("#map").on("drop", function (e) {
      e.preventDefault();

      const oe = e.originalEvent;
      const dragData = JSON.parse(oe.dataTransfer.getData("text"));
      const type = dragData.type;
      const pt = L.DomEvent.getMousePosition(oe, map.getContainer()); // co-ordinates of the mouse pointer at present

      pt.y += 20;

      const ll = map.containerPointToLatLng(pt);
      const { lat, lng } = OSM.cropLocation(ll, map.getZoom());

      endpoints[type === "from" ? 0 : 1].setValue(`${lat}, ${lng}`);
    });

    map.on("locationfound", sendStartingLocation);

    endpoints[0].enableListeners();
    endpoints[1].enableListeners();
  }

  function sidebarLoaded() {
    if ($("#directions_route").length) {
      sidebarReadyPromise = null;

      return Promise.resolve();
    }

    return sidebarReadyPromise ??= OSM.loadSidebarContent("/directions");
  }

  return {
    load() { this.init(); },

    init() {
      initializeFromParams();

      $(".search_form").hide();
      $(".directions_form").show();

      sidebarLoaded().then(enableListeners);

      map.setSidebarOverlaid(!endpoints[0].latlng || !endpoints[1].latlng);
    },

    unload() {
      $(".search_form").show();
      $(".directions_form").hide();

      $("#sidebar .sidebar-close-controls button").off("click", closeButtonListener);
      $("#map").off("dragend dragover drop");
      map.off("locationfound", sendStartingLocation);

      endpoints[0].disableListeners();
      endpoints[1].disableListeners();

      endpoints[0].clearValue();
      endpoints[1].clearValue();

      routeOutput.remove();

      sidebarReadyPromise = null;
    }
  };
}

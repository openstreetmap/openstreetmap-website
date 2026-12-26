/* exported Endpoint */
function Endpoint(map, input, marker, dragCallback, changeCallback) {
  const endpoint = {};
  const listId = input.attr("list");
  const datalist = listId ? $(document.getElementById(listId)) : $();
  const geocodeResults = new Map();

  endpoint.marker = L.marker([0, 0], {
    icon: OSM.getMarker(marker),
    draggable: true,
    autoPan: true
  });

  endpoint.enableListeners = function () {
    endpoint.marker.on("drag", markerDragListener);
    endpoint.marker.on("dragend", markerDragListener);
    input.on("keydown", inputKeydownListener);
    input.on("input", inputListener);
    input.on("change", inputChangeListener);
  };

  endpoint.disableListeners = function () {
    endpoint.marker.off("drag", markerDragListener);
    endpoint.marker.off("dragend", markerDragListener);
    input.off("keydown", inputKeydownListener);
    input.off("input", inputListener);
    input.off("change", inputChangeListener);
  };

  function markerDragListener(e) {
    const { lat, lng } = OSM.cropLocation(e.target.getLatLng(), map.getZoom());
    const latlng = L.latLng(lat, lng);

    if (endpoint.geocodeRequest) endpoint.geocodeRequest.abort();
    delete endpoint.geocodeRequest;
    clearGeocodeResults();

    setLatLng(latlng);
    setInputValueFromLatLng(latlng);
    endpoint.value = input.val();
    if (e.type === "dragend") getReverseGeocode();
    dragCallback(e.type === "drag");
  }

  function inputKeydownListener() {
    input.removeClass("is-invalid");
  }

  function inputListener(e) {
    const selectedResult = geocodeResults.get(e.target.value);
    if (selectedResult) {
      selectGeocodeResult(selectedResult);
    }
  }

  function inputChangeListener(e) {
    // make text the same in both text boxes
    const value = e.target.value;
    if (value === endpoint.value && endpoint.latlng) return;
    endpoint.setValue(value);
  }

  endpoint.setValue = function (value) {
    if (endpoint.geocodeRequest) endpoint.geocodeRequest.abort();
    delete endpoint.geocodeRequest;
    input.removeClass("is-invalid");

    const selectedResult = geocodeResults.get(value);
    if (selectedResult) {
      selectGeocodeResult(selectedResult);
      return;
    }

    clearGeocodeResults();

    const coordinatesMatch = value.match(/^\s*([+-]?\d+(?:\.\d*)?)(?:\s+|\s*[/,]\s*)([+-]?\d+(?:\.\d*)?)\s*$/);
    const latlng = coordinatesMatch && L.latLng(coordinatesMatch[1], coordinatesMatch[2]);

    if (latlng && endpoint.cachedReverseGeocode && endpoint.cachedReverseGeocode.latlng.equals(latlng)) {
      setLatLng(latlng);
      if (endpoint.cachedReverseGeocode.notFound) {
        endpoint.value = value;
        input.addClass("is-invalid");
      } else {
        endpoint.value = endpoint.cachedReverseGeocode.value;
      }
      input.val(endpoint.value);
      changeCallback();
      return;
    }

    endpoint.value = value;
    removeLatLng();
    input.val(value);

    if (latlng) {
      setLatLng(latlng);
      setInputValueFromLatLng(latlng);
      getReverseGeocode();
      changeCallback();
    } else if (endpoint.value) {
      getGeocode();
    }
  };

  endpoint.clearValue = function () {
    if (endpoint.geocodeRequest) endpoint.geocodeRequest.abort();
    delete endpoint.geocodeRequest;
    clearGeocodeResults();
    removeLatLng();
    delete endpoint.value;
    input.val("");
    map.removeLayer(endpoint.marker);
  };

  endpoint.swapCachedReverseGeocodes = function (otherEndpoint) {
    const g0 = endpoint.cachedReverseGeocode;
    const g1 = otherEndpoint.cachedReverseGeocode;
    delete endpoint.cachedReverseGeocode;
    delete otherEndpoint.cachedReverseGeocode;
    if (g0) otherEndpoint.cachedReverseGeocode = g0;
    if (g1) endpoint.cachedReverseGeocode = g1;
  };

  function findPreferredEntrance(entrances, types) {
    if (!entrances) return null;

    for (const t of types) {
      const matchId = entrances.find(e => e.type === t);
      if (matchId) return matchId;
    }

    return null;
  }

  function selectGeocodeResult(result) {
    clearGeocodeResults();
    setLatLng(L.latLng(findPreferredEntrance(result.entrances, ["main", "yes"]) || result));
    endpoint.value = result.display_name;
    input.val(result.display_name);
    changeCallback();
  }

  function setGeocodeResults(results) {
    clearGeocodeResults();
    if (!datalist.length) return;

    for (const result of results) {
      if (!result.display_name || geocodeResults.has(result.display_name)) continue;

      geocodeResults.set(result.display_name, result);
      datalist.append($("<option>").attr("value", result.display_name));
    }
  }

  function clearGeocodeResults() {
    geocodeResults.clear();
    datalist.empty();
  }

  function getGeocode() {
    const viewbox = map.getBounds().toBBoxString(), // <sw lon>,<sw lat>,<ne lon>,<ne lat>
          geocodeUrl = OSM.NOMINATIM_URL + "search?" + new URLSearchParams({ q: endpoint.value, format: "json", viewbox, limit: 5, entrances: 1 });

    endpoint.geocodeRequest = new AbortController();
    fetch(geocodeUrl, { signal: endpoint.geocodeRequest.signal })
      .then(r => r.json())
      .then(success)
      .catch(() => {});

    function success(json) {
      delete endpoint.geocodeRequest;
      if (json.length === 0) {
        input.addClass("is-invalid");
        OSM.showAlert(OSM.i18n.t("javascripts.directions.errors.no_place.title"),
                      OSM.i18n.t("javascripts.directions.errors.no_place.body", { place: endpoint.value }));
        return;
      }

      if (json.length === 1) {
        selectGeocodeResult(json[0]);
        return;
      }

      setGeocodeResults(json);
      setLatLng(L.latLng(findPreferredEntrance(json[0].entrances, ["main", "yes"]) || json[0]));
      changeCallback();
    }
  }

  function getReverseGeocode() {
    const latlng = endpoint.latlng.clone(),
          { lat, lng } = latlng,
          reverseGeocodeUrl = OSM.NOMINATIM_URL + "reverse?" + new URLSearchParams({ lat, lon: lng, format: "json" });

    endpoint.geocodeRequest = new AbortController();
    fetch(reverseGeocodeUrl, { signal: endpoint.geocodeRequest.signal })
      .then(r => r.json())
      .then(success)
      .catch(() => {});

    function success(json) {
      delete endpoint.geocodeRequest;
      if (!json || !json.display_name) {
        endpoint.cachedReverseGeocode = { latlng: latlng, notFound: true };
        return;
      }

      endpoint.value = json.display_name;
      input.val(json.display_name);
      endpoint.cachedReverseGeocode = { latlng: latlng, value: endpoint.value };
    }
  }

  function setLatLng(ll) {
    input
      .attr("data-lat", ll.lat)
      .attr("data-lon", ll.lng);
    endpoint.latlng = ll;
    endpoint.marker
      .setLatLng(ll)
      .addTo(map);
  }

  function removeLatLng() {
    input
      .removeAttr("data-lat")
      .removeAttr("data-lon");
    delete endpoint.latlng;
  }

  function setInputValueFromLatLng(latlng) {
    input.val(latlng.lat + ", " + latlng.lng);
  }

  return endpoint;
};

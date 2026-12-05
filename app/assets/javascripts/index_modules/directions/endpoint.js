/* exported Endpoint */
function Endpoint(map, input, marker, dragCallback, changeCallback) {
  const endpoint = {};
  const entrancePicker = input.next("select");
  let entrances = [];

  endpoint.marker = L.marker([0, 0], {
    icon: OSM.getMarker(marker),
    draggable: true,
    autoPan: true
  });

  endpoint.enableListeners = function () {
    endpoint.marker.on("drag", markerDragListener);
    endpoint.marker.on("dragend", markerDragListener);
    input.on("keydown", inputKeydownListener);
    input.on("change", inputChangeListener);
    entrancePicker.on("change", entranceChangeListener);
  };

  endpoint.disableListeners = function () {
    endpoint.marker.off("drag", markerDragListener);
    endpoint.marker.off("dragend", markerDragListener);
    input.off("keydown", inputKeydownListener);
    input.off("change", inputChangeListener);
    entrancePicker.off("change", entranceChangeListener);
  };

  function entranceChangeListener(e) {
    entrancePicker.val(e.target.value);
    setLatLng(L.latLng(entrances[e.target.value]));
    changeCallback();
  }

  function clearEntrances() {
    entrances = [];
    entrancePicker.empty().prop("hidden", true);
  }

  function markerDragListener(e) {
    const { lat, lng } = OSM.cropLocation(e.target.getLatLng(), map.getZoom());
    const latlng = L.latLng(lat, lng);

    if (endpoint.geocodeRequest) endpoint.geocodeRequest.abort();
    delete endpoint.geocodeRequest;

    clearEntrances();
    setLatLng(latlng);
    setInputValueFromLatLng(latlng);
    endpoint.value = input.val();
    if (e.type === "dragend") getReverseGeocode();
    dragCallback(e.type === "drag");
  }

  function inputKeydownListener() {
    input.removeClass("is-invalid");
  }

  function inputChangeListener(e) {
    // make text the same in both text boxes
    const value = e.target.value;
    endpoint.setValue(value);
  }

  endpoint.setValue = function (value) {
    if (endpoint.geocodeRequest) endpoint.geocodeRequest.abort();
    delete endpoint.geocodeRequest;
    input.removeClass("is-invalid");
    clearEntrances();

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
    clearEntrances();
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

  function setGeocodedLocation(place) {
    const publicEntrances = [],
          otherEntrances = [];
    for (const entrance of place.entrances || []) {
      const isPublic = ["main", "yes"].includes(entrance.type) &&
        ["yes", "public", "permissive", "designated"].includes(entrance.extratags?.access || "yes");
      (isPublic ? publicEntrances : otherEntrances).push(entrance);
    }

    const preferred = publicEntrances.find(e => e.type === "main") || publicEntrances[0] || place;
    setLatLng(L.latLng(preferred));
    if (!otherEntrances.length && publicEntrances.length < 2) return;

    // With only special-purpose or restricted doors, keep the place as the default.
    entrances = preferred === place ? [place] : [];
    if (preferred === place) entrancePicker.append(new Option(OSM.i18n.t("javascripts.directions.place_location"), 0));

    for (const [group, items] of [["public_entrances", publicEntrances], ["other_entrances", otherEntrances]]) {
      if (!items.length) continue;
      const options = $("<optgroup>").attr("label", OSM.i18n.t("javascripts.directions." + group));
      for (const entrance of items) {
        const label = entrance.extratags?.name || entrance.extratags?.ref || `${entrance.lat}, ${entrance.lon}`;
        const key = entrance.type === "main" ? "main_entrance" : "entrance";
        let text = OSM.i18n.t("javascripts.directions." + key, { label });
        if (items === otherEntrances) {
          const tags = [`entrance=${entrance.type}`];
          if (entrance.extratags?.access) tags.push(`access=${entrance.extratags.access}`);
          text += ` — ${tags.join(", ")}`;
        }
        options.append(new Option(text, entrances.length));
        entrances.push(entrance);
      }
      entrancePicker.append(options);
    }
    entrancePicker.val(String(entrances.indexOf(preferred))).prop("hidden", false);
  }

  function getGeocode() {
    const viewbox = map.getBounds().toBBoxString(), // <sw lon>,<sw lat>,<ne lon>,<ne lat>
          geocodeUrl = OSM.NOMINATIM_URL + "search?" + new URLSearchParams({ q: endpoint.value, format: "json", viewbox, limit: 1, entrances: 1 });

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

      setGeocodedLocation(json[0]);

      endpoint.value = json[0].display_name;
      input.val(json[0].display_name);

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

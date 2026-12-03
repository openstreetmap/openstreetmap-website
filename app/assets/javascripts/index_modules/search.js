export default function (map) {
  $("#sidebar_content")
    .on("click", ".search_more a", clickSearchMore)
    .on("click", ".search_results_entry a.set_position", clickSearchResult);

  const markers = L.layerGroup().addTo(map);

  function clickSearchMore(e) {
    e.preventDefault();
    e.stopPropagation();

    const div = $(this).parents(".search_more");

    $(this).hide();
    div.find(".loader").prop("hidden", false);

    fetchReplace(this, div, true);
  }

  function fetchReplace({ href }, $target, focusNewResults = false) {
    return fetch(href, {
      method: "POST",
      body: new URLSearchParams(OSM.csrf)
    })
      .then(response => response.text())
      .then(html => {
        const sources = $("#sidebar_content .search_results_entry[data-href]");
        const source = $target.closest(".search_results_entry[data-href]");
        const sourceIndex = sources.index(source);
        if (sourceIndex === -1) return;

        const offset = source.find(".results-list > li").length;
        const result = $(html);
        $target.replaceWith(result);
        // Interleave the sources so each can draw its markers as soon as it responds.
        result.filter(".results-list").children().each((i, item) => {
          const rowOffset = (offset + i) * sources.length;
          showSearchResult($(item), rowOffset + sourceIndex);
        });
        if (focusNewResults) {
          // The focused "More results" link was replaced, so continue at the first new result.
          const $firstNewResult = source.find(".results-list > li").eq(offset).find("a.set_position").first();
          $firstNewResult.trigger("focus");
        }
      });
  }

  function showSearchResult(listItem, index) {
    const inverseGoldenAngle = (Math.sqrt(5) - 1) * 180;
    const color = `hwb(${(index * inverseGoldenAngle) % 360}deg 5% 5%)`;
    listItem.css("--marker-color", color);
    const data = listItem.find("a.set_position").data();
    const marker = L.marker([data.lat, data.lon], { icon: OSM.getMarker({ color, className: "activatable" }) });
    marker.on("mouseover", () => listItem.addClass("bg-body-secondary"));
    marker.on("mouseout", () => listItem.removeClass("bg-body-secondary"));
    marker.on("click", function (e) {
      OSM.router.click(e.originalEvent, listItem.find("a.set_position").attr("href"));
    });
    markers.addLayer(marker);
    listItem.on("mouseover", () => $(marker.getElement()).addClass("active"));
    listItem.on("mouseout", () => $(marker.getElement()).removeClass("active"));
  }

  function panToSearchResult(data) {
    if (data.minLon && data.minLat && data.maxLon && data.maxLat) {
      map.fitBounds([[data.minLat, data.minLon], [data.maxLat, data.maxLon]]);
    } else {
      map.setView([data.lat, data.lon], data.zoom);
    }
  }

  function clickSearchResult(e) {
    const data = $(this).data();

    panToSearchResult(data);

    // Let clicks to object browser links propagate.
    if (data.type && data.id) return;

    e.preventDefault();
    e.stopPropagation();
  }

  return {
    load(path) {
      const params = new URLSearchParams(path.substring(path.indexOf("?")));
      if (params.has("query")) {
        $(".search_form input[name=query]").val(params.get("query"));
      } else if (params.has("lat") && params.has("lon")) {
        $(".search_form input[name=query]").val(params.get("lat") + ", " + params.get("lon"));
      }
      OSM.loadSidebarContent(path)
        .then(this.init);
    },

    init() {
      $(".search_results_entry[data-href]").each(function (index) {
        const entry = $(this);
        fetchReplace(this.dataset, entry.children().first())
          .then(() => {
            // go to first result of first geocoder
            if (index === 0 && this.isConnected) {
              const firstResult = entry.find("*[data-lat][data-lon]:first").first();
              if (firstResult.length) {
                panToSearchResult(firstResult.data());
              }
            }
          });
      });

      return map.getState();
    },

    unload() {
      markers.clearLayers();
    }
  };
}

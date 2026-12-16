//= require leaflet.sidebar-pane
//= require leaflet.share

describe("L.OSM.share", function () {
  it("rounds the image scale up to stay within the four megapixel limit", function () {
    const $container = $("<div>").css({ width: 500, height: 410 }).appendTo("body"),
          map = new L.OSM.Map($container[0], { center: [0, 0], zoom: 17 }),
          $ui = $("<form id='export-image'><input id='csrf_export'><input id='mapnik_scale'>" +
                  "<a id='long_link'></a><a id='short_link'></a><a id='embed_link'></a></form>").appendTo("body"),
          share = L.OSM.share({}),
          csrf = OSM.csrf;

    try {
      OSM.csrf = { token: "test" };
      share.onAddPane(map, null, $ui);
      share.onContentLoaded();

      // At this zoom and size, 1:965 would produce a 2210 × 1812 image.
      $("#mapnik_scale").val(1).trigger("change");
      expect($("#mapnik_scale").val()).to.eq("970");

      $("#mapnik_scale").val(966).trigger("change");
      expect($("#mapnik_scale").val()).to.eq("966");
    } finally {
      OSM.csrf = csrf;
      map.remove();
      $container.remove();
      $ui.remove();
    }
  });
});

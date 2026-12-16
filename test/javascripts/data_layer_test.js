//= require index/layers/data

describe("OSM.initializeDataLayer", function () {
  it("lets the user turn off the data layer after a load error", async function () {
    const map = new L.OSM.Map(document.createElement("div"), { center: [0, 0], zoom: 14 });
    const status = $("<div id='browse_status'>").appendTo("body");
    const originalFetch = window.fetch;
    let requests = 0;
    window.fetch = async () => {
      requests++;
      return { ok: false, status: 400, text: async () => "Too many nodes" };
    };

    try {
      OSM.initializeDataLayer(map);
      map.addLayer(map.dataLayer);
      await new Promise(resolve => setTimeout(resolve, 0));

      status.find(".btn-close").trigger("click");
      expect(map.hasLayer(map.dataLayer)).to.be.true;
      expect(status.is(":empty")).to.be.true;

      map.fire("moveend");
      await new Promise(resolve => setTimeout(resolve, 0));

      status.find("button:not(.btn-close)").trigger("click");
      expect(map.hasLayer(map.dataLayer)).to.be.false;
      expect(status.is(":empty")).to.be.true;

      map.fire("moveend");
      expect(requests).to.eq(2);
    } finally {
      window.fetch = originalFetch;
      map.remove();
      status.remove();
    }
  });
});

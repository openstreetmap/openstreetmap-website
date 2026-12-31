# frozen_string_literal: true

require "application_system_test_case"

class DirectionsSystemTest < ApplicationSystemTestCase
  test "updates route output on mode change" do
    visit directions_path

    fill_in "route_from", :with => "60 30"
    stub_straight_routing(:start_instruction => "Start popup text")
    fill_in("route_to", :with => "61 31").send_keys :enter

    within "#sidebar" do
      assert_content "Start popup text (car)"
    end

    choose :option => "bicycle", :allow_label_click => true

    within "#sidebar" do
      assert_content "Start popup text (bicycle)"
    end
  end

  test "changing modes cancels the previous route and keeps the new one loading" do
    visit directions_path

    stub_disable_reverse_geocoding
    stub_routing <<~JS
      return new Promise((resolve, reject) => {
        signal.addEventListener("abort", () => reject(signal.reason));
        if (this.mode === "bicycle") window.failBicycleRoute = () => reject(new Error());
      });
    JS

    fill_in "route_from", :with => "60 30"
    fill_in("route_to", :with => "61 31").send_keys :tab
    assert_selector "#directions_loader"

    choose :option => "bicycle", :allow_label_click => true
    choose :option => "foot", :allow_label_click => true
    execute_script "window.failBicycleRoute()"

    assert_selector "#directions_loader"
    assert_no_selector "#directions_error"
  end

  test "swaps route endpoints on reverse button click" do
    visit directions_path

    fill_in "route_from", :with => "60 30"
    stub_straight_routing(:start_instruction => "Start popup text")
    stub_disable_reverse_geocoding
    fill_in("route_to", :with => "61 31").send_keys :enter

    click_on :class => "reverse_directions"

    start_location = find_by_id("route_from").value
    finish_location = find_by_id("route_to").value

    click_on :class => "reverse_directions"

    assert_equal finish_location, find_by_id("route_from").value
    assert_equal start_location, find_by_id("route_to").value
  end

  test "removes popup on sidebar close" do
    visit directions_path

    fill_in "route_from", :with => "60 30"
    stub_straight_routing(:start_instruction => "Start popup text")
    fill_in("route_to", :with => "61 31").send_keys :enter

    within "#map" do
      assert_no_content "Start popup text"
    end

    within_sidebar do
      direction_entry = find "td", :text => "Start popup text"
      direction_entry.click
    end

    within "#map" do
      assert_content "Start popup text"
    end

    find("#sidebar .sidebar-close-controls button[aria-label='Close']").click

    within "#map" do
      assert_no_content "Start popup text"
    end
  end

  test "shows the route again on enter after sidebar close" do
    visit directions_path

    fill_in "route_from", :with => "60 30"
    stub_straight_routing(:start_instruction => "Start popup text")
    fill_in("route_to", :with => "61 31").send_keys :enter

    within_sidebar do
      assert_content "Start popup text"
    end

    find("#sidebar .sidebar-close-controls button[aria-label='Close']").click

    assert_no_selector "#sidebar_content", :text => "Start popup text"

    find_by_id("route_to").send_keys :enter

    within_sidebar do
      assert_content "Start popup text"
    end
  end

  test "populates datalist and lets user pick from multiple geocode results" do
    visit directions_path

    results = [
      { :lat => "39.7817", :lon => "-89.6501", :display_name => "Springfield, Illinois, United States" },
      { :lat => "37.2090", :lon => "-93.2923", :display_name => "Springfield, Missouri, United States" }
    ]
    stub_nominatim_search(results)

    fill_in("route_from", :with => "Springfield").send_keys :enter

    assert_selector "#route_from_results option[value='Springfield, Illinois, United States']", :visible => :all
    assert_selector "#route_from_results option[value='Springfield, Missouri, United States']", :visible => :all
    assert_equal "Springfield", find_by_id("route_from").value
    assert_equal "39.7817", find_by_id("route_from")["data-lat"]
    assert_equal "-89.6501", find_by_id("route_from")["data-lon"]

    fill_in "route_from", :with => "Springfield, Missouri, United States"

    assert_no_selector "#route_from_results option", :visible => :all
    assert_equal "37.209", find_by_id("route_from")["data-lat"]
    assert_equal "-93.2923", find_by_id("route_from")["data-lon"]
  end

  test "resolves single geocode result directly without populating datalist" do
    visit directions_path

    results = [
      { :lat => "51.5074", :lon => "-0.1278", :display_name => "London, Greater London, United Kingdom" }
    ]
    stub_nominatim_search(results)

    fill_in("route_to", :with => "London").send_keys :enter

    assert_field "route_to", :with => "London, Greater London, United Kingdom"
    assert_equal "51.5074", find_by_id("route_to")["data-lat"]
    assert_equal "-0.1278", find_by_id("route_to")["data-lon"]
    assert_no_selector "#route_to_results option", :visible => :all
  end

  private

  def stub_straight_routing(start_instruction: "Start here", finish_instruction: "Finish there")
    stub_routing <<~CALLBACK
      const distance = points[0].distanceTo(points[1]);
      const time = distance * 30;
      return Promise.resolve({
        line: points,
        steps: [
          ["start", `<b>1.</b> #{start_instruction} (${this.mode})`, distance, points],
          ["destination", `<b>2.</b> #{finish_instruction} (${this.mode})`, 0, [points[1]]]
        ],
        distance,
        time
      });
    CALLBACK
  end

  def stub_routing(callback_code)
    execute_script <<~SCRIPT
      $(() => {
        for (const engine of OSM.directionsEngines) {
          engine.getRoute = function(points, signal) {
              #{callback_code}
          };
        }
      });
    SCRIPT
  end

  def stub_disable_reverse_geocoding
    execute_script <<~SCRIPT
      $(() => {
        const originalFetch = window.fetch;
        window.fetch = function(input, init) {
          if (!input?.url?.startsWith(OSM.NOMINATIM_URL)) return originalFetch.apply(this, arguments);
          return Promise.resolve(new Response(JSON.stringify({}), {
            status: 200,
            headers: { "Content-Type": "application/json" }
          }));
        };
      });
    SCRIPT
  end

  def stub_nominatim_search(results)
    execute_script <<~SCRIPT, results.to_json
      const results = JSON.parse(arguments[0]);
      const originalFetch = window.fetch;
      window.fetch = function(input, init) {
        const url = typeof input === "string" ? input : input?.url;
        if (!url?.startsWith(OSM.NOMINATIM_URL + "search?")) return originalFetch.apply(this, arguments);
        return Promise.resolve(new Response(JSON.stringify(results), {
          status: 200,
          headers: { "Content-Type": "application/json" }
        }));
      };
    SCRIPT
  end
end

# frozen_string_literal: true

require "application_system_test_case"

class DirectionsSystemTest < ApplicationSystemTestCase
  test "opening a route respects the map position in the link" do
    visit directions_path
    assert_selector ".directions_form"

    stub_straight_routing
    stub_disable_reverse_geocoding

    execute_script "OSM.router.route('/directions?route=60,30;61,31#map=15/60.5/30.5')"

    assert_selector "#directions_route", :text => "Start here"
    assert_equal "#map=15/60.5/30.5", evaluate_script("location.hash")
  end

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
end

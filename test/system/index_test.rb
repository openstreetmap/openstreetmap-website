# frozen_string_literal: true

require "application_system_test_case"

class IndexTest < ApplicationSystemTestCase
  test "allows exporting an area exactly at the API limit" do
    visit "/export#map=9/51.25/0.25"

    within ".export_form" do
      click_on "Manually select a different area"
      assert_selector "#export_osm_too_large"

      fill_in "minlon", :with => "0"
      fill_in "maxlon", :with => "0.5"
      fill_in "minlat", :with => "51"
      fill_in("maxlat", :with => "51.5").send_keys :tab

      assert_button "Export"
      assert_no_selector "#export_osm_too_large"
    end
  end

  test "keeps typed export coordinates when the map finishes moving" do
    visit "/export#map=9/51.25/0.25"

    within ".export_form" do
      click_on "Manually select a different area"
      fill_in "minlon", :with => "0"
      # Moving to the next field commits the previous one, which pans the map
      fill_in "maxlon", :with => "0.5"
    end

    # Leaflet sets this class on the map while a pan is animating
    assert_selector "#map .leaflet-pan-anim"
    assert_no_selector "#map .leaflet-pan-anim"

    assert_field "maxlon", :with => "0.5"
  end

  test "shows the selected area in the export coordinates" do
    visit "/export#map=9/51.25/0.25"

    within ".export_form" do
      assert_field "minlon", :with => /\d/
      original_value = find_field("minlon").value

      click_on "Manually select a different area"

      assert_no_field "minlon", :with => original_value
      assert_operator find_field("minlon").value.to_f, :>, original_value.to_f
    end
  end

  test "should remove and add an overlay on share button click" do
    node = create(:node)

    visit node_path(node)

    assert_selector "#content.overlay-right-sidebar"

    within "#map" do
      click_on "Share"
    end

    assert_no_selector "#content.overlay-right-sidebar"

    within "#map" do
      click_on "Share"
    end

    assert_selector "#content.overlay-right-sidebar"
  end

  test "should add an overlay on close" do
    node = create(:node)

    visit node_path(node)

    within "#map" do
      click_on "Share"
    end

    assert_no_selector "#content.overlay-right-sidebar"

    within "#map-ui" do
      click_on "Close"
    end

    assert_selector "#content.overlay-right-sidebar"
  end

  test "should not add overlay when not closing right menu popup" do
    node = create(:node)

    visit node_path(node)

    within "#map" do
      click_on "Share"
      click_on "Legend"
    end

    assert_no_selector "#content.overlay-right-sidebar"

    within "#map" do
      click_on "Layers"
    end

    assert_no_selector "#content.overlay-right-sidebar"

    within "#map" do
      click_on "Legend"
    end

    assert_no_selector "#content.overlay-right-sidebar"

    within "#map" do
      click_on "Legend"
    end

    assert_selector "#content.overlay-right-sidebar"
  end

  test "node included in edit link" do
    node = create(:node)
    visit node_path(node)
    assert_selector "#editanchor[href*='?node=#{node.id}#']"

    find("#sidebar .btn-close").click
    assert_no_selector "#editanchor[href*='?node=#{node.id}#']"
  end

  test "note included in edit link" do
    note = create(:note_with_comments)
    visit note_path(note)
    assert_selector "#editanchor[href*='?note=#{note.id}#']"

    find("#sidebar .btn-close").click
    assert_no_selector "#editanchor[href*='?note=#{note.id}#']"
  end

  test "can navigate from hidden note to visible note" do
    sign_in_as(create(:moderator_user))
    hidden_note = create(:note, :status => "hidden", :description => "Hidden Note Description")
    create(:note_comment, :note => hidden_note, :body => "this-is-a-hidden-note", :event => "opened")
    position = (1.003 * GeoRecord::SCALE).to_i
    visible_note = create(:note, :latitude => position, :longitude => position, :description => "Visible Note Description")
    create(:note_comment, :note => visible_note, :body => "this-is-a-visible-note", :event => "opened")

    visit root_path(:anchor => "map=15/1/1") # view place of hidden note in case it is not rendered during note_path(hidden_note)
    visit note_path(hidden_note)

    within "#map" do
      click_on "Layers"
    end
    within "#map-ui" do
      check "Map Notes"
    end

    within_sidebar do
      assert_text "Hidden Note Description"
    end

    visible_note_marker = find(".leaflet-marker-icon[title=this-is-a-visible-note]")
    visible_note_marker.click

    within_sidebar do
      assert_text "Visible Note Description"
    end
  end
end

# frozen_string_literal: true

require "application_system_test_case"

class EmbedTest < ApplicationSystemTestCase
  test "shows localized report link" do
    visit export_embed_path
    assert_link "Report a problem", :wait => 30
  end

  test "opens attribution links in a new tab" do
    visit export_embed_path
    assert_link "Report a problem", :wait => 30

    within ".maplibregl-ctrl-attrib-inner" do
      assert_link "OpenStreetMap contributors", :href => "/copyright"
      assert_link "Make a Donation", :href => "https://supporting.openstreetmap.org"
      assert_link "Website and API terms"
      assert_no_css "a:not([target='_blank'])"
    end
  end

  test "opens layer credit links in a new tab" do
    visit export_embed_path(:layer => "cyclosm")
    assert_link "Report a problem", :wait => 30

    within ".maplibregl-ctrl-attrib-inner" do
      assert_link "CyclOSM"
      assert_link "OpenStreetMap France"
      assert_no_css "a:not([target='_blank'])"
    end
  end
end

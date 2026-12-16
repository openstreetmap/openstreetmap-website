# frozen_string_literal: true

require "application_system_test_case"

class ChangesetSystemTest < ApplicationSystemTestCase
  test "show existing changeset" do
    changeset = create(:changeset)

    visit changeset_path(changeset)
    within_sidebar do
      assert_text "Changeset: #{changeset.id}"
    end
  end

  test "keeps the comment anchor when displaying the changeset on the map" do
    changeset = create(:changeset, :closed, :bbox => [50, 50, 51, 51])
    comment = create(:changeset_comment, :changeset => changeset)

    visit changeset_path(changeset, :anchor => "c#{comment.id}")

    assert_selector "#map .leaflet-overlay-pane path"
    assert_equal "c#{comment.id}", URI.parse(current_url).fragment
  end

  test "show error message for a changeset that doesn't exist" do
    visit changeset_path(0)
    within_sidebar do
      assert_text "changeset #0 could not be found"
    end
  end
end

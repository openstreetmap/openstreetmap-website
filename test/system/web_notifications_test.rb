# frozen_string_literal: true

require "application_system_test_case"

class WebNotificationsTest < ApplicationSystemTestCase
  test "no notifications available" do
    user = create(:user)
    sign_in_as(user)

    click_on user.display_name
    click_on "My Notifications"

    assert_text "Notifications"
    assert_text "You have no notifications"
  end

  test "read latest notifications" do
    changeset_author = create(:user)
    commenter = create(:user, :display_name => "Commenter")
    setup_changeset_comment(
      :changeset_author => changeset_author,
      :commenter => commenter
    )

    sign_in_as(changeset_author)

    click_on changeset_author.display_name
    click_on "My Notifications"

    assert_text "Notifications"
    assert_text "Changeset comment"
    assert_text "User Commenter left a comment on changeset"
  end

  test "pagination" do
    changeset_author = create(:user)
    commenter = create(:user, :display_name => "Commenter")
    1.upto(30).each do |i|
      setup_changeset_comment(
        :changeset_author => changeset_author,
        :commenter => commenter,
        :comment_attrs => {
          :body => "This is comment number #{i}"
        }
      )
    end

    sign_in_as(changeset_author)

    click_on changeset_author.display_name
    click_on "My Notifications"

    assert_selector ".web-notification", :count => 20
    assert_text "This is comment number 30"
    assert_no_text "This is comment number 10"
    click_on "Older Notifications"
    assert_selector ".web-notification", :count => 10
    assert_no_text "This is comment number 30"
    assert_text "This is comment number 10"

    # We can select all without interference from Turbo
    assert_selector "input.notification-mark-as-read:checked", :count => 0
    checkbox_for_all = find_by_id("select_page")
    checkbox_for_all.click
    assert_selector "input.notification-mark-as-read:checked", :count => 10

    # Don't stay checked when we move to a different page
    assert_selector "#select_page:checked"
    click_on "Newer Notifications"
    assert_no_selector "#select_page:checked"
  end

  test "changeset notification opens comment and returns to notifications" do
    changeset_author = create(:user)
    commenter = create(:user, :display_name => "Commenter")
    comment = setup_changeset_comment(:changeset_author => changeset_author, :commenter => commenter)
    notification = changeset_author.web_notifications.first
    sign_in_as(changeset_author)
    visit notifications_path
    assert_selector ".bg-success-subtle .web-notification", :count => 1

    link = find(".web-notification h2 a", :text => "Changeset comment")
    assert_equal notification_path(notification), URI.parse(link[:href]).path
    link.click
    assert_selector "#map .leaflet-pane"
    assert_selector "article#c#{comment.id}", :text => comment.body
    page.go_back
    assert_current_path notifications_path
    assert_text "Changeset comment"
    assert_no_selector ".bg-success-subtle .web-notification"
  end

  test "opening a notification marks only that one as read" do
    changeset_author = create(:user)
    commenter = create(:user)
    setup_changeset_comment(
      :changeset_author => changeset_author,
      :commenter => commenter,
      :comment_attrs => { :body => "First comment" }
    )
    second_comment = setup_changeset_comment(
      :changeset_author => changeset_author,
      :commenter => commenter,
      :comment_attrs => { :body => "Second comment" }
    )

    sign_in_as(changeset_author)
    visit notifications_path
    assert_selector ".bg-success-subtle .web-notification", :count => 2

    within ".web-notification", :text => "Second comment" do
      click_on "Changeset comment"
    end
    assert_selector "article#c#{second_comment.id}"

    visit notifications_path
    assert_selector ".web-notification", :count => 2
    assert_selector ".bg-success-subtle .web-notification", :count => 1
    assert_selector ".bg-success-subtle .web-notification", :text => "First comment"

    find(".user-menu.dropdown [data-bs-toggle]").click
    assert_selector ".badge-user-notifications", :text => 1
  end

  test "mark multiple notifications as read/unread" do
    changeset_author = create(:user)
    commenter = create(:user)
    1.upto(5).map do |i|
      setup_changeset_comment(
        :changeset_author => changeset_author,
        :commenter => commenter,
        :comment_attrs => {
          :body => "This is comment number #{i}"
        }
      )
    end

    sign_in_as(changeset_author)

    visit notifications_path
    assert_selector ".bg-success-subtle .web-notification", :count => 5

    checkboxes = all(".notification-mark-as-read")
    checkboxes.first.click
    checkboxes[1].click
    checkboxes.last.click
    click_on "Mark selected read"
    assert_selector ".web-notification", :count => 5
    assert_selector ".bg-success-subtle .web-notification", :count => 2

    checkboxes = all(".notification-mark-as-read")
    checkboxes.last.click
    click_on "Mark selected unread"
    assert_selector ".web-notification", :count => 5
    assert_selector ".bg-success-subtle .web-notification", :count => 3
  end

  test "checkbox to select all notifications in current page" do
    changeset_author = create(:user)
    commenter = create(:user, :display_name => "Commenter")
    1.upto(5).map do |i|
      setup_changeset_comment(
        :changeset_author => changeset_author,
        :commenter => commenter,
        :comment_attrs => {
          :body => "This is comment number #{i}"
        }
      )
    end

    sign_in_as(changeset_author)

    visit notifications_path
    assert_selector ".bg-success-subtle .web-notification", :count => 5

    checkbox_for_all = find_by_id("select_page")
    checkbox_for_all.click
    checkboxes = all(".notification-mark-as-read")
    checkboxes.first.click
    checkboxes.last.click
    click_on "Mark selected read"
    assert_selector ".bg-success-subtle .web-notification", :count => 2

    checkbox_for_all = find_by_id("select_page")
    checkbox_for_all.click
    checkboxes = all(".notification-mark-as-read")
    checkboxes[1].click
    click_on "Mark selected unread"
    assert_selector ".bg-success-subtle .web-notification", :count => 4
  end

  private

  def setup_changeset_comment(changeset_author:, commenter:, comment_attrs: {})
    changeset = create(:changeset, :user => changeset_author)
    create(:changeset_subscription, :changeset => changeset, :subscriber => changeset_author)

    comment = create(:changeset_comment, :changeset => changeset, :author => commenter, **comment_attrs)
    create(:changeset_subscription, :changeset => changeset, :subscriber => commenter)
    ChangesetCommentNotifier.with(:record => comment).deliver
    comment
  end
end

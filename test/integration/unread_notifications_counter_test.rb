# frozen_string_literal: true

require "test_helper"

class UnreadNotificationsCounterTest < ActionDispatch::IntegrationTest
  test "count is reset when a notification is received" do
    user = create(:user, :display_name => "Changeset author")

    assert_difference -> { user.unread_notifications_count }, 1 do
      trigger_changeset_comment_notification(:changeset_author => user)
      user.reload
    end
  end

  test "count is reset when notifications are marked read" do
    user = create(:user, :display_name => "Changeset author")
    1.upto(3) do
      trigger_changeset_comment_notification(:changeset_author => user)
    end
    session_for(user)

    n1, _n2, n3 = user.web_notifications
    assert_difference -> { user.unread_notifications_count }, -2 do
      post notifications_reads_path, :params => { :notification_ids => [n1.id, n3.id] }
      user.reload
    end
  end

  test "count is reset when notifications are marked unread" do
    user = create(:user, :display_name => "Changeset author")
    1.upto(3) do
      trigger_changeset_comment_notification(:changeset_author => user)
    end
    user.web_notifications.update(:read_at => Time.zone.now)
    user.update_unread_notifications_count!
    session_for(user)

    n1, _n2, n3 = user.web_notifications
    assert_difference -> { user.unread_notifications_count }, 2 do
      delete notifications_reads_path, :params => { :notification_ids => [n1.id, n3.id] }
      user.reload
    end
  end
end

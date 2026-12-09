# frozen_string_literal: true

require "test_helper"

class NotificationsControllerTest < ActionDispatch::IntegrationTest
  def test_routes
    assert_routing(
      { :path => "/notifications", :method => :get },
      { :controller => "notifications", :action => "index" }
    )
    assert_routing(
      { :path => "/notifications/1", :method => :get },
      { :controller => "notifications", :action => "show", :id => "1" }
    )
  end

  def test_index
    session_for(create(:user))
    get notifications_path

    assert_response :success
    assert_template "index"
    assert_includes response.headers["Cache-Control"], "no-store"
  end

  def test_index_unauthorized
    get notifications_path

    assert_redirected_to login_path(:referer => notifications_path)
  end

  def test_show
    user = create(:user)
    notification = create(:changeset_comment_notification, :recipient => user)
    comment = notification.record

    session_for(user)
    get notification_path(notification)

    assert_redirected_to changeset_path(comment.changeset, :anchor => "c#{comment.id}")
    assert_predicate notification.reload, :read?
  end

  def test_show_already_read
    user = create(:user)
    notification = create(:changeset_comment_notification, :recipient => user, :read_at => 1.day.ago)
    comment = notification.record
    read_at = notification.reload.read_at

    session_for(user)
    get notification_path(notification)

    assert_redirected_to changeset_path(comment.changeset, :anchor => "c#{comment.id}")
    assert_equal read_at, notification.reload.read_at
  end

  def test_show_without_target
    user = create(:user)
    notification = create(:gpx_import_failure_notification, :recipient => user)

    session_for(user)
    get notification_path(notification)

    assert_redirected_to notifications_path
    assert_predicate notification.reload, :read?
  end

  def test_show_other_user
    notification = create(:changeset_comment_notification)

    session_for(create(:user))
    get notification_path(notification)

    assert_response :not_found
    assert_predicate notification.reload, :unread?
  end

  def test_show_not_web_notification
    user = create(:user)
    notification = create(:direct_message_notification, :recipient => user)

    session_for(user)
    get notification_path(notification)

    assert_response :not_found
    assert_predicate notification.reload, :unread?
  end

  def test_show_unauthorized
    notification = create(:changeset_comment_notification)

    get notification_path(notification)

    assert_redirected_to login_path(:referer => notification_path(notification))
    assert_predicate notification.reload, :unread?
  end

  def test_show_database_readonly
    user = create(:user)
    notification = create(:changeset_comment_notification, :recipient => user)
    comment = notification.record

    session_for(user)
    with_settings(:status => "database_readonly") do
      get notification_path(notification)
    end

    assert_redirected_to changeset_path(comment.changeset, :anchor => "c#{comment.id}")
    assert_predicate notification.reload, :unread?
  end
end

# frozen_string_literal: true

require "test_helper"

class GpxImportSuccessNotifierTest < ActiveSupport::TestCase
  def setup
    ActionMailer::Base.deliveries.clear
  end

  def test_send_email_when_subscribed
    candidate_recipient = create(:user)
    candidate_recipient.notification_preferences.update("gpx_import_success" => ["email"])

    trigger_notification(candidate_recipient)

    email = ActionMailer::Base.deliveries.first
    assert_equal [candidate_recipient.email], email.to
  end

  def test_do_not_send_email_when_not_subscribed
    candidate_recipient = create(:user)
    candidate_recipient.notification_preferences.update("gpx_import_success" => [])

    trigger_notification(candidate_recipient)

    assert_empty ActionMailer::Base.deliveries
  end

  def test_deleted_trace
    candidate_recipient = create(:user)
    candidate_recipient.notification_preferences.update("gpx_import_success" => ["email"])

    trace = create(:trace, :user => candidate_recipient)
    trace.destroy

    perform_enqueued_jobs do
      GpxImportSuccessNotifier.with(:record => trace, :possible_points => 5).deliver
    end

    assert_empty ActionMailer::Base.deliveries
  end

  def test_target_path
    trace = build_stubbed(:trace, :user => build_stubbed(:user, :display_name => "Tracer"))
    notification = build_stubbed(:notification, :record => trace, :notifier_class => GpxImportSuccessNotifier)

    assert_equal "/user/Tracer/traces/#{trace.id}", notification.target_path
  end

  def test_target_path_deleted_trace
    notification = build_stubbed(:notification, :record => nil, :notifier_class => GpxImportSuccessNotifier)

    assert_nil notification.target_path
  end

  private

  def trigger_notification(trace_author)
    trace = create(:trace, :user => trace_author)

    perform_enqueued_jobs do
      GpxImportSuccessNotifier.with(:record => trace, :possible_points => 5).deliver
    end
  end
end

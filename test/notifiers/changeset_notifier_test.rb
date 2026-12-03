# frozen_string_literal: true

require "test_helper"

class ChangesetCommentNotifierTest < ActiveSupport::TestCase
  def setup
    ActionMailer::Base.deliveries.clear
  end

  def test_send_email_when_subscribed
    candidate_recipient = create(:user)
    candidate_recipient.notification_preferences.update("changeset_comment" => ["email"])

    trigger_changeset_comment_notification(:changeset_author => candidate_recipient)

    email = ActionMailer::Base.deliveries.first
    assert_equal [candidate_recipient.email], email.to
  end

  def test_do_not_send_email_when_not_subscribed
    candidate_recipient = create(:user)
    candidate_recipient.notification_preferences.update("changeset_comment" => [])

    trigger_changeset_comment_notification(:changeset_author => candidate_recipient)

    assert_empty ActionMailer::Base.deliveries
  end
end

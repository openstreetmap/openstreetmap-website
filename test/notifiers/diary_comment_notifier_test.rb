# frozen_string_literal: true

require "test_helper"

class DiaryCommentNotifierTest < ActiveSupport::TestCase
  def setup
    ActionMailer::Base.deliveries.clear
  end

  def test_send_email_when_subscribed
    candidate_recipient = create(:user)
    candidate_recipient.notification_preferences.update("diary_comment" => ["email"])

    trigger_notification(candidate_recipient)

    email = ActionMailer::Base.deliveries.first
    assert_equal [candidate_recipient.email], email.to
  end

  def test_do_not_send_email_when_not_subscribed
    candidate_recipient = create(:user)
    candidate_recipient.notification_preferences.update("diary_comment" => [])

    trigger_notification(candidate_recipient)

    assert_empty ActionMailer::Base.deliveries
  end

  def test_target_path
    diary_author = build_stubbed(:user, :display_name => "Diarist")
    diary_entry = build_stubbed(:diary_entry, :user => diary_author)
    diary_comment = build_stubbed(:diary_comment, :diary_entry => diary_entry)
    notification = build_stubbed(:notification, :record => diary_comment)

    assert_equal "/user/Diarist/diary/#{diary_entry.id}#c#{diary_comment.id}", notification.target_path
  end

  def test_target_path_deleted_comment
    notification = build_stubbed(:notification, :record => nil, :notifier_class => DiaryCommentNotifier)

    assert_nil notification.target_path
  end

  private

  def trigger_notification(diary_author)
    create(:language, :code => "en")
    diary_entry = create(:diary_entry, :user => diary_author)
    create(:diary_entry_subscription, :diary_entry => diary_entry, :user => diary_author)

    comment_author = create(:user)
    diary_comment = create(:diary_comment, :user => comment_author, :diary_entry => diary_entry)

    perform_enqueued_jobs do
      DiaryCommentNotifier.with(:record => diary_comment).deliver
    end
  end
end

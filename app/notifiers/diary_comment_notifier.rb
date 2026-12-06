# frozen_string_literal: true

class DiaryCommentNotifier < ApplicationNotifier
  recipients -> { record.notifiable_subscribers }

  validates :record, :presence => true

  deliver_by :email do |config|
    config.mailer = "UserMailer"
    config.method = "diary_comment_notification"
    config.if = -> { recipient.notification_preferences.diary_comment.include?("email") }
  end

  notification_methods do
    def target_path
      diary_entry_path(record.diary_entry.user, record.diary_entry, :anchor => "c#{record.id}") if record
    end
  end
end

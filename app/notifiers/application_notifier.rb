# frozen_string_literal: true

class ApplicationNotifier < Noticed::Event
  notification_methods do
    def record_required?
      true
    end

    # Path of the page the notification is about, if there is one
    def target_path
      nil
    end
  end

  def self.web_notification_types
    %w[
      ChangesetCommentNotifier::Notification
      DiaryCommentNotifier::Notification
      GpxImportFailureNotifier::Notification
      GpxImportSuccessNotifier::Notification
      NewFollowerNotifier::Notification
      NoteCommentNotifier::Notification
    ].freeze
  end
end

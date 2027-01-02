# frozen_string_literal: true

class ApplicationNotifier < Noticed::Event
  notification_methods do
    def record_required?
      true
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

  def self.mark_notifications_as_read(user, records)
    user.web_notifications.unread
        .where(:event => Noticed::Event.where(:record_type => records.klass.polymorphic_name, :record_id => records.select(:id)))
        .update(:read_at => Time.zone.now)
  end
end

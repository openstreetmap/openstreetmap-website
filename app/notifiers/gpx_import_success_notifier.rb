# frozen_string_literal: true

class GpxImportSuccessNotifier < ApplicationNotifier
  recipients -> { record.user }

  validates :record, :presence => true

  deliver_by :email do |config|
    config.mailer = "UserMailer"
    config.method = "gpx_success"
    config.if = -> { record && recipient.notification_preferences.gpx_import_success.include?("email") }
  end

  notification_methods do
    def target_path
      show_trace_path(record.user, record) if record
    end
  end
end

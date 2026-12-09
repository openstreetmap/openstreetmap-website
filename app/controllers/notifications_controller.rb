# frozen_string_literal: true

class NotificationsController < ApplicationController
  include PaginationMethods

  layout :site_layout

  before_action :authorize_web
  before_action :set_locale

  authorize_resource :class => false

  before_action :check_database_readable

  def index
    # Opening a notification marks it read, so make the browser fetch
    # this list again when the user comes back to it
    no_store

    notifications = current_user.web_notifications
    @notifications = get_page_items(notifications)
    @params = params.permit
  end

  def show
    notification = current_user.web_notifications.find(params.expect(:id))
    notification.mark_as_read if notification.unread? && database_status == "online"
    redirect_to notification.target_path || notifications_path
  end
end

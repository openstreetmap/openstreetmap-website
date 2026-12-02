# frozen_string_literal: true

class AddUnreadNotificationsCountToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :unread_notifications_count, :integer
  end
end

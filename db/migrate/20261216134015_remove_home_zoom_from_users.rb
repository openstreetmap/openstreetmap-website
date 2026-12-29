# frozen_string_literal: true

class RemoveHomeZoomFromUsers < ActiveRecord::Migration[8.1]
  def change
    safety_assured do
      remove_column :users, :home_zoom, :integer, :default => 3
    end
  end
end

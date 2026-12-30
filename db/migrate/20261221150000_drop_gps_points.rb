# frozen_string_literal: true

class DropGpsPoints < ActiveRecord::Migration[8.1]
  def change
    reversible do |dir|
      dir.up do
        # The points are saved in gpx_tracks now. Stop if some traces still
        # have their points only in gps_points, so that they are not lost.
        raise <<~MESSAGE if unconverted_traces?
          Some traces have points in gps_points that are not in gpx_tracks yet.
          Run `bundle exec rails db:gpx_tracks` to convert them, and then run the migrations again.
        MESSAGE
      end
    end

    drop_table :gps_points, :id => false do |t|
      t.float :altitude
      t.integer :trackid, :null => false
      t.integer :latitude, :null => false
      t.integer :longitude, :null => false
      t.bigint :gpx_id, :null => false
      t.datetime :timestamp, :precision => nil
      t.bigint :tile

      t.index :gpx_id, :name => "points_gpxid_idx"
      t.index :tile, :name => "points_tile_idx"
      t.foreign_key :gpx_files, :column => :gpx_id, :name => "gps_points_gpx_id_fkey"
    end
  end

  private

  # True when an imported trace has no rows in gpx_tracks.
  # Only the traces that db:gpx_tracks converts are checked.
  def unconverted_traces?
    select_value(<<~SQL.squish)
      SELECT EXISTS (
        SELECT 1 FROM gpx_files
        WHERE inserted AND visible
          AND NOT EXISTS (SELECT 1 FROM gpx_tracks WHERE gpx_tracks.gpx_id = gpx_files.id)
      )
    SQL
  end
end

# frozen_string_literal: true

# == Schema Information
#
# Table name: gpx_tracks
#
#  gpx_id     :bigint           not null, primary key
#  trackid    :integer          not null, primary key
#  segment    :integer          not null, primary key
#  geom       :st_geometry      not null, geometry, 4326
#  started_at :datetime
#  ended_at   :datetime
#
# Indexes
#
#  index_gpx_tracks_on_geom  (geom) USING gist
#
# Foreign Keys
#
#  fk_rails_...  (gpx_id => gpx_files.id)
#

class GpxTrack < ApplicationRecord
  validates :trackid, :segment, :geom, :presence => true

  belongs_to :trace, :foreign_key => "gpx_id", :inverse_of => :gpx_tracks

  # One GPS point read out of a segment. path is its position in the segment,
  # starting at 1, so (gpx_id, trackid, segment, path) identifies a point.
  Point = Struct.new(:gpx_id, :trackid, :segment, :path, :latitude, :longitude, :altitude, :timestamp, :trace) do
    def lat
      GeoRecord::Coord.new(latitude)
    end

    def lon
      GeoRecord::Coord.new(longitude)
    end
  end

  scope :bbox, ->(bbox) { where("gpx_tracks.geom && ST_MakeEnvelope(?, ?, ?, ?, 4326)", bbox.min_lon, bbox.min_lat, bbox.max_lon, bbox.max_lat) }

  # Returns the points inside the bbox of trackable and identifiable traces,
  # ordered by gpx_id desc, trackid, segment and path, in one query.
  #
  # - after: cursor mode. The last segment of the previous page as
  #   [gpx_id, trackid, segment]; the points start with the next segment.
  # - offset: page mode. The number of points to skip (page * per_page).
  #
  # The subquery sorts the segments first, so PostgreSQL opens them one by
  # one in that order and stops when it has limit points. Segments after the
  # page are never opened.
  def self.points_in_bbox(bbox, limit:, offset: nil, after: nil)
    segments = bbox(bbox).joins(:trace).where(:gpx_files => { :visibility => Trace::VISIBILITIES })
    segments = segments.where(<<~SQL.squish, :gpx_id => after[0], :trackid => after[1], :segment => after[2]) if after
      gpx_tracks.gpx_id < :gpx_id OR
      (gpx_tracks.gpx_id = :gpx_id AND (gpx_tracks.trackid, gpx_tracks.segment) > (:trackid, :segment))
    SQL
    segments = segments.select(:gpx_id, :trackid, :segment, :geom).order(:gpx_id => :desc, :trackid => :asc, :segment => :asc)

    points = points_inside(from(segments, :gpx_tracks), bbox)
    # The subquery already returns the segments in order. Only page mode
    # sorts the points again, to skip the same points with the offset.
    points = points.order(:gpx_id => :desc, :trackid => :asc, :segment => :asc).order(Arel.sql("point.path[1]")).offset(offset) if offset

    rows = points.limit(limit).pluck(:gpx_id, :trackid, :segment,
                                     Arel.sql("point.path[1]"), Arel.sql("ST_Y(point.geom)"), Arel.sql("ST_X(point.geom)"),
                                     Arel.sql("ST_Z(point.geom)"), Arel.sql("ST_M(point.geom)"))

    traces = Trace.where(:id => rows.map(&:first).uniq).includes(:user).index_by(&:id)
    rows.map { |row| Point.new(*row.first(7), point_time(row.last), traces[row.first]) }
  end

  # The points of these segments that are inside the bbox.
  # TraceLinestringJob saves the coordinates with ST_QuantizeCoordinates,
  # which can change them a little (-76.98 is saved as -76.97999998927).
  # So we round them to 7 decimals, the precision of gps_points, before we
  # compare them with the bbox. Without this, a point on the edge of the
  # bbox would be left out.
  private_class_method def self.points_inside(segments, bbox)
    segments
      .joins("CROSS JOIN LATERAL ST_DumpPoints(gpx_tracks.geom) AS point")
      .where("round(ST_X(point.geom)::numeric, 7) BETWEEN ? AND ?", bbox.min_lon, bbox.max_lon)
      .where("round(ST_Y(point.geom)::numeric, 7) BETWEEN ? AND ?", bbox.min_lat, bbox.max_lat)
  end

  # Time of a point from its M value, nil when the point has no timestamp
  # (M is -Infinity, see TraceLinestringJob).
  private_class_method def self.point_time(epoch)
    Time.at(epoch).utc if epoch.finite?
  end
end

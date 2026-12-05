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

  # Segments read per query while filling a page, and segments counted per
  # query while skipping the points before the page in the old page mode.
  SEGMENT_BATCH = 20
  SKIP_BATCH = 200

  scope :bbox, ->(bbox) { where("gpx_tracks.geom && ST_MakeEnvelope(?, ?, ?, ?, 4326)", bbox.min_lon, bbox.min_lat, bbox.max_lon, bbox.max_lat) }

  # Returns one page of points inside the bbox, ordered by gpx_id desc,
  # trackid, segment and path. The page can start in two ways:
  #
  # - after: cursor mode, the default. The last point of the previous page as
  #   [gpx_id, trackid, segment, path]; the page starts right after it.
  # - offset: page mode, kept so current clients keep working while they move
  #   to the cursor. The number of points to skip (page * per_page).
  #
  # A page is built in three steps. Each step is a simple query that
  # PostgreSQL can run in only one way, so it cannot pick a slow plan:
  #
  # 1. Find the segments that touch the bbox with the GiST index on geom.
  #    Only their keys (gpx_id, trackid, segment) are read, in page order.
  #    - Cursor mode: in Ruby, drop the segments before the cursor. Keep the
  #      cursor segment: the last page may have ended in the middle of it,
  #      so its next points go on this page.
  #    - Page mode: all the segments are kept.
  # 2. Load the traces of those segments by id, only trackable and
  #    identifiable ones. In Ruby, drop the segments of public and private
  #    traces.
  # 3. Read the points inside the bbox, SEGMENT_BATCH segments at a time,
  #    until the page is full. Segments after the page are never read.
  #    - Cursor mode: start right after the cursor point.
  #    - Page mode: first skip offset points. The points of each segment
  #      are counted, not read, until the segment where the page starts
  #      (see skip_points).
  #
  # In cursor mode the cost of a page depends on the bbox, not on the page
  # number: step 1 is the same on every page, steps 2 and 3 get smaller as
  # the cursor moves. In page mode step 3 also counts the skipped points, so
  # later pages cost more.
  def self.points_in_bbox(bbox, limit:, offset: 0, after: nil)
    # Step 1
    keys = segment_keys_in_bbox(bbox)
    keys = keys.drop_while { |key| before_cursor?(key, after) } if after

    # Step 2
    traces = Trace.where(:id => keys.map(&:first).uniq, :visibility => Trace::VISIBILITIES)
                  .includes(:user).index_by(&:id)
    keys = keys.select { |key| traces.key?(key.first) }

    # Step 3
    points = []
    index, rows = offset.positive? ? skip_points(keys, bbox, offset) : [0, []]

    loop do
      rows.each { |row| points << Point.new(*row.first(7), point_time(row.last), traces[row.first]) }
      break if points.size >= limit || index >= keys.size

      rows = points_of_segments(keys[index, SEGMENT_BATCH], bbox, after)
      index += SEGMENT_BATCH
    end

    points.first(limit)
  end

  # Old page mode. Skips offset points by counting the points of each segment
  # in the bbox, without reading them, and opens only the segment where the
  # page starts. Returns the index of the next segment and the first rows.
  def self.skip_points(keys, bbox, offset)
    index = 0

    while index < keys.size
      counts = point_counts(keys[index, SKIP_BATCH], bbox)

      keys[index, SKIP_BATCH].each do |key|
        count = counts.fetch(key, 0)

        if offset < count
          rows = points_of_segments([key], bbox, nil).drop(offset)
          return [index + 1, rows]
        end

        offset -= count
        index += 1
      end
    end

    [index, []]
  end

  # Keys of the segments in the bbox, in page order. The bbox is the only
  # condition, so the GiST index is the only plan; cursor and visibility are
  # applied on the keys afterwards.
  def self.segment_keys_in_bbox(bbox)
    bbox(bbox).order(:gpx_id => :desc, :trackid => :asc, :segment => :asc)
              .pluck(:gpx_id, :trackid, :segment)
  end

  # True when the segment comes before the cursor in page order.
  def self.before_cursor?(key, after)
    gpx_id, trackid, segment = key
    cursor_gpx_id, cursor_trackid, cursor_segment, _path = after

    gpx_id > cursor_gpx_id ||
      (gpx_id == cursor_gpx_id && (trackid < cursor_trackid ||
                                   (trackid == cursor_trackid && segment < cursor_segment)))
  end

  # Points of these segments inside the bbox, in page order. A row is
  # gpx_id, trackid, segment, path, latitude, longitude, altitude, epoch.
  def self.points_of_segments(keys, bbox, after)
    points = points_inside(keys, bbox)

    if after
      gpx_id, trackid, segment, path = after

      # Inside the cursor segment, only the points after the cursor.
      points = points.where(<<~SQL.squish, :gpx_id => gpx_id, :trackid => trackid, :segment => segment, :path => path)
        NOT (gpx_tracks.gpx_id = :gpx_id AND gpx_tracks.trackid = :trackid
             AND gpx_tracks.segment = :segment AND point.path[1] <= :path)
      SQL
    end

    points.order(:gpx_id => :desc, :trackid => :asc, :segment => :asc).order(Arel.sql("point.path[1]"))
          .pluck(:gpx_id, :trackid, :segment,
                 Arel.sql("point.path[1]"), Arel.sql("ST_Y(point.geom)"), Arel.sql("ST_X(point.geom)"),
                 Arel.sql("ST_Z(point.geom)"), Arel.sql("ST_M(point.geom)"))
  end

  # The points of these segments that are inside the bbox.
  # TraceLinestringJob saves the coordinates with ST_QuantizeCoordinates,
  # which can change them a little (-76.98 is saved as -76.97999998927).
  # So we round them to 7 decimals, the precision of gps_points, before we
  # compare them with the bbox. Without this, a point on the edge of the
  # bbox would be left out.
  def self.points_inside(keys, bbox)
    where([:gpx_id, :trackid, :segment] => keys)
      .joins("CROSS JOIN LATERAL ST_DumpPoints(gpx_tracks.geom) AS point")
      .where("round(ST_X(point.geom)::numeric, 7) BETWEEN ? AND ?", bbox.min_lon, bbox.max_lon)
      .where("round(ST_Y(point.geom)::numeric, 7) BETWEEN ? AND ?", bbox.min_lat, bbox.max_lat)
  end

  # Time of a point from its M value, nil when the point has no timestamp
  # (M is -Infinity, see TraceLinestringJob).
  def self.point_time(epoch)
    Time.at(epoch).utc if epoch.finite?
  end

  # Number of points of these segments inside the bbox, by segment key.
  def self.point_counts(keys, bbox)
    points_inside(keys, bbox)
      .group(:gpx_id, :trackid, :segment)
      .count
  end

  private_class_method :segment_keys_in_bbox, :before_cursor?, :points_of_segments, :skip_points, :point_time, :point_counts, :points_inside
end

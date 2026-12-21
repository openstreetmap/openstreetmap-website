# frozen_string_literal: true

require "test_helper"

class GpxTrackTest < ActiveSupport::TestCase
  BBOX = BoundingBox.new(0.9, 0.9, 1.1, 1.1)
  START_TIME = Time.utc(2026, 1, 1)

  def test_points_in_bbox_serves_trackable_and_identifiable_traces
    trackable = trace_with_points("trackable", 2)
    identifiable = trace_with_points("identifiable", 2)
    trace_with_points("public", 2)
    trace_with_points("private", 2)

    points = GpxTrack.points_in_bbox(BBOX, :limit => 100)

    assert_equal [identifiable.id, identifiable.id, trackable.id, trackable.id], points.map(&:gpx_id)
    assert_equal [identifiable, trackable], points.map(&:trace).uniq
  end

  def test_points_in_bbox_leaves_out_the_points_outside_the_bbox
    # 4 points 0.04 degrees apart, the last one is outside the bbox but in the
    # same segment as the others
    trace_with_points("trackable", 4, :spacing => 0.04)

    points = GpxTrack.points_in_bbox(BBOX, :limit => 100)

    assert_equal [1, 2, 3], points.map(&:path)
    assert_equal [0, 0, 0], points.map(&:segment)
  end

  # A point on the edge of the bbox is inside and a point 0.0000001 degrees
  # out is not, as with the old query on gps_points. The stored coordinates
  # move a little towards zero (see points_inside), so both the min and the
  # max edge are tested, with positive and negative coordinates.
  def test_points_in_bbox_on_the_edges_of_the_bbox
    edges = [[0.8999999, 0.9, 0.91], [1.09, 1.1, 1.1000001]]

    [1, -1].each do |sign|
      low, high = [0.9 * sign, 1.1 * sign].sort
      bbox = BoundingBox.new(low, low, high, high)
      edges.each do |latitudes|
        trace = create(:trace)
        create(:gpx_track, :trace => trace,
                           :points => latitudes.each_with_index.map { |latitude, index| [latitude * sign, sign, Time.utc(2026, 1, 1) + index] })

        all = GpxTrack.points_in_bbox(bbox, :limit => 100)
        expected = latitudes.grep(0.9..1.1).map { |latitude| latitude * sign }
        assert_equal expected, all.select { |point| point.gpx_id == trace.id }.map { |point| point.latitude.round(7) }, "latitudes #{latitudes} with sign #{sign}"

        # the page mode counts the same points
        assert_equal all.size - 1, GpxTrack.points_in_bbox(bbox, :limit => 100, :offset => 1).size
      end
    end
  end

  def test_points_in_bbox_returns_the_points_in_page_order
    with_settings(:max_points_per_track_segment => 2) do
      older = trace_with_points("trackable", 3, :trackid => 2)
      trace_with_points("trackable", 3, :trackid => 1, :trace => older)
      newer = trace_with_points("trackable", 3)

      points = GpxTrack.points_in_bbox(BBOX, :limit => 100)

      assert_equal([[newer.id, 1, 0, 1], [newer.id, 1, 0, 2], [newer.id, 1, 1, 1],
                    [older.id, 1, 0, 1], [older.id, 1, 0, 2], [older.id, 1, 1, 1],
                    [older.id, 2, 0, 1], [older.id, 2, 0, 2], [older.id, 2, 1, 1]], points.map { |point| key(point) })
    end
  end

  def test_points_in_bbox_returns_the_point_data
    timestamp = Time.utc(2026, 1, 1, 12, 0, 0)
    trace = create(:trace)
    create(:gpx_track, :trace => trace, :points => [[1, 1, timestamp, 100.5], [1.00001, 1.00002, timestamp + 1, 101.5]])

    points = GpxTrack.points_in_bbox(BBOX, :limit => 100)

    assert_equal 2, points.size
    assert_equal [trace.id, 1, 0, 2], key(points.last)
    assert_in_delta 1.00001, points.last.latitude, 0.0000001
    assert_in_delta 1.00002, points.last.longitude, 0.0000001
    assert_in_delta 101.5, points.last.altitude, 0.001
    assert_equal timestamp + 1, points.last.timestamp
    assert_equal "1.0000100", points.last.lat.to_s
    assert_equal "1.0000200", points.last.lon.to_s
  end

  def test_points_in_bbox_keeps_the_points_without_timestamp
    trace = create(:trace)
    create(:gpx_track, :trace => trace, :points => [[1, 1, Time.utc(2026, 1, 1)], [1.00001, 1, nil]])

    points = GpxTrack.points_in_bbox(BBOX, :limit => 100)

    assert_equal [Time.utc(2026, 1, 1), nil], points.map(&:timestamp)
  end

  def test_points_in_bbox_respects_the_limit
    trace_with_points("trackable", 5)

    assert_equal 3, GpxTrack.points_in_bbox(BBOX, :limit => 3).size
  end

  def test_cursor_starts_after_the_cursor_segment
    with_settings(:max_points_per_track_segment => 2) do
      trace_with_points("trackable", 3)
      trace_with_points("trackable", 3)
      all = GpxTrack.points_in_bbox(BBOX, :limit => 100)

      # all the segments after the second one
      points = GpxTrack.points_in_bbox(BBOX, :limit => 100, :after => segment_key(all[2]))

      assert_equal 6, all.size
      assert_equal(all.drop(3).map { |point| key(point) }, points.map { |point| key(point) })
    end
  end

  def test_cursor_skips_the_segments_before_it
    older = trace_with_points("trackable", 2)
    newer = trace_with_points("trackable", 2)

    points = GpxTrack.points_in_bbox(BBOX, :limit => 100, :after => [newer.id, 1, 0])

    assert_equal([[older.id, 1, 0, 1], [older.id, 1, 0, 2]], points.map { |point| key(point) })
  end

  # The trace of the cursor was deleted between two pages, so its segments
  # are no longer there.
  def test_cursor_on_a_trace_that_was_deleted
    older = trace_with_points("trackable", 2)
    newer = trace_with_points("trackable", 2)
    newer.destroy

    points = GpxTrack.points_in_bbox(BBOX, :limit => 100, :after => [newer.id, 1, 0])

    assert_equal([[older.id, 1, 0, 1], [older.id, 1, 0, 2]], points.map { |point| key(point) })
  end

  def test_offset_skips_points
    with_settings(:max_points_per_track_segment => 2) do
      trace_with_points("trackable", 5)
      all = GpxTrack.points_in_bbox(BBOX, :limit => 100)

      assert_equal(all.map { |point| key(point) }, GpxTrack.points_in_bbox(BBOX, :limit => 100, :offset => 0).map { |point| key(point) })
      assert_equal(all.drop(1).first(2).map { |point| key(point) }, GpxTrack.points_in_bbox(BBOX, :limit => 2, :offset => 1).map { |point| key(point) })
      assert_equal(all.drop(3).map { |point| key(point) }, GpxTrack.points_in_bbox(BBOX, :limit => 2, :offset => 3).map { |point| key(point) })
      assert_empty GpxTrack.points_in_bbox(BBOX, :limit => 2, :offset => 5)
      assert_empty GpxTrack.points_in_bbox(BBOX, :limit => 2, :offset => 50)
    end
  end

  def test_offset_counts_only_the_points_inside_the_bbox
    # One segment that goes out of the bbox and comes back: the third point
    # is outside.
    trace = create(:trace)
    create(:gpx_track, :trace => trace,
                       :points => [1.0, 1.08, 1.14, 1.08, 1.0].each_with_index.map { |latitude, index| [latitude, 1, Time.utc(2026, 1, 1) + index] })

    assert_equal 1, trace.gpx_tracks.count
    assert_equal [1, 2, 4, 5], GpxTrack.points_in_bbox(BBOX, :limit => 100).map(&:path)
    assert_equal [2, 4, 5], GpxTrack.points_in_bbox(BBOX, :limit => 100, :offset => 1).map(&:path)
    assert_equal [4, 5], GpxTrack.points_in_bbox(BBOX, :limit => 100, :offset => 2).map(&:path)
    assert_equal [5], GpxTrack.points_in_bbox(BBOX, :limit => 100, :offset => 3).map(&:path)
  end

  def test_create_segments_saves_a_track_as_a_linestring
    trace = create(:trace)

    GpxTrack.create_segments(trace, track_points(3))

    assert_equal [["ST_LineString", 3]], segments(trace)

    segment = trace.gpx_tracks.first

    assert_equal 0, segment.trackid
    assert_equal 0, segment.segment
    assert_equal START_TIME, segment.started_at
    assert_equal START_TIME + 2, segment.ended_at
  end

  def test_create_segments_saves_a_track_with_one_point_as_a_point
    trace = create(:trace)

    GpxTrack.create_segments(trace, track_points(1))

    assert_equal [["ST_Point", 1]], segments(trace)

    segment = trace.gpx_tracks.first

    assert_equal START_TIME, segment.started_at
    assert_equal START_TIME, segment.ended_at
  end

  def test_create_segments_saves_the_data_of_the_points
    trace = create(:trace)

    GpxTrack.create_segments(trace, [GPX::TrkPt.new(3, 12.3456789, -77.0123456, 100.5, START_TIME + 0.25),
                                     GPX::TrkPt.new(3, 12.345679, -77.0123455, 101.5, START_TIME + 1)])

    assert_equal [3], trace.gpx_tracks.pluck(:trackid)

    lon, lat, altitude, time = trace.gpx_tracks.pick(Arel.sql("ST_X(ST_PointN(geom, 1))"), Arel.sql("ST_Y(ST_PointN(geom, 1))"),
                                                     Arel.sql("ST_Z(ST_PointN(geom, 1))"), Arel.sql("ST_M(ST_PointN(geom, 1))"))

    # The saved coordinates can change a little (see points_inside)
    assert_in_delta(-77.0123456, lon, 0.00000005)
    assert_in_delta(12.3456789, lat, 0.00000005)
    assert_in_delta(100.5, altitude, 0.001)
    assert_in_delta(START_TIME.to_i + 0.25, time, 0.001)
  end

  def test_create_segments_sorts_the_points_by_time
    trace = create(:trace)
    points = track_points(4)
    # The third point is the oldest, and the first two have the same time
    points[2].timestamp = START_TIME - 10
    points[1].timestamp = points[0].timestamp

    GpxTrack.create_segments(trace, points)

    altitudes = trace.gpx_tracks.pick(Arel.sql("ARRAY(SELECT ST_Z(point.geom) FROM ST_DumpPoints(geom) AS point ORDER BY point.path)"))

    assert_equal [2.0, 0.0, 1.0, 3.0], altitudes
  end

  def test_create_segments_splits_a_track_by_number_of_points
    trace = create(:trace)

    with_settings(:max_points_per_track_segment => 2) do
      GpxTrack.create_segments(trace, track_points(5))
    end

    assert_equal [["ST_LineString", 2], ["ST_LineString", 2], ["ST_Point", 1]], segments(trace)
    assert_equal [0, 1, 2], trace.gpx_tracks.order(:segment).pluck(:segment)
  end

  def test_create_segments_splits_a_track_at_a_big_jump
    trace = create(:trace)

    # The second group is one degree north, about 111 km away.
    GpxTrack.create_segments(trace, track_points(2) + track_points(3, :offset => 10, :latitude => 2))

    assert_equal [["ST_LineString", 2], ["ST_LineString", 3]], segments(trace)
  end

  def test_create_segments_counts_the_points_again_after_a_jump
    trace = create(:trace)

    with_settings(:max_points_per_track_segment => 2) do
      GpxTrack.create_segments(trace, track_points(3) + track_points(3, :offset => 10, :latitude => 2))
    end

    assert_equal [["ST_LineString", 2], ["ST_Point", 1], ["ST_LineString", 2], ["ST_Point", 1]], segments(trace)
    assert_equal [0, 1, 2, 3], trace.gpx_tracks.order(:segment).pluck(:segment)
  end

  def test_create_segments_splits_a_track_by_length
    trace = create(:trace)

    # Five points 0.05 degrees apart, about 5.5 km each.
    with_settings(:max_track_segment_length => 12_000) do
      GpxTrack.create_segments(trace, track_points(5, :spacing => 0.05))
    end

    assert_equal [["ST_LineString", 3], ["ST_LineString", 2]], segments(trace)
  end

  def test_create_segments_does_not_count_a_jump_in_the_length
    trace = create(:trace)

    # The jump is about 105 km, and the track is 5.5 km before it and 5.5 km
    # after it, so the track is shorter than the limit.
    with_settings(:max_track_segment_length => 11_500) do
      GpxTrack.create_segments(trace, track_points(2, :spacing => 0.05) + track_points(2, :offset => 10, :latitude => 2, :spacing => 0.05))
    end

    assert_equal [["ST_LineString", 2], ["ST_LineString", 2]], segments(trace)
  end

  private

  ##
  # the points of a track, one step north of each other and one second apart
  # spacing is the step in degrees, and the altitude of a point is its index
  def track_points(count, offset: 0, latitude: 1, spacing: 0.0000001)
    Array.new(count) do |index|
      GPX::TrkPt.new(0, latitude + (spacing * index), 1, index, START_TIME + offset + index)
    end
  end

  ##
  # geometry type and number of points of every segment of a trace, in order
  def segments(trace)
    trace.gpx_tracks.order(:trackid, :segment).pluck(Arel.sql("ST_GeometryType(geom)"), Arel.sql("ST_NPoints(geom)"))
  end

  ##
  # create a trace with count points inside the bbox, one step north of each
  # other, in one track, cut in segments of max_points_per_track_segment
  # points as TraceLinestringJob does
  # pass trace to add a track to an existing trace
  def trace_with_points(visibility, count, trackid: 1, spacing: 0.001, trace: nil)
    trace ||= create(:trace, :without_validations, :visibility => visibility)

    points = Array.new(count) { |index| [1 + (spacing * index), 1, Time.utc(2026, 1, 1) + (trackid * 1000) + index] }
    points.each_slice(Settings.max_points_per_track_segment).with_index do |slice, segment|
      create(:gpx_track, :trace => trace, :trackid => trackid, :segment => segment, :points => slice)
    end

    trace
  end

  ##
  # the key of a point
  def key(point)
    [point.gpx_id, point.trackid, point.segment, point.path]
  end

  ##
  # the cursor key of the segment of a point
  def segment_key(point)
    [point.gpx_id, point.trackid, point.segment]
  end
end

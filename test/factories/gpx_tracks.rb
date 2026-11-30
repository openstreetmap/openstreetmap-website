# frozen_string_literal: true

FactoryBot.define do
  factory :gpx_track do
    trace
    trackid { 1 }
    segment { 0 }

    transient do
      # Points as [latitude, longitude, time] or [latitude, longitude, time, altitude].
      # Time can be nil, altitude is 0 when it is not given.
      points { [[1, 1, Time.utc(2026, 1, 1)]] }
    end

    started_at { points.filter_map { |point| point[2] }.min }
    ended_at { points.filter_map { |point| point[2] }.max }

    # Build geom in SQL, because WKT cannot store an M of -Infinity,
    # which is how a point with no time is saved. The coordinates are
    # quantized like in TraceLinestringJob.
    to_create do |track, evaluator|
      points = evaluator.points.map do |latitude, longitude, time, altitude|
        GpxTrack.sanitize_sql_array(["ST_MakePoint(?, ?, ?, ?::float8)", longitude, latitude, altitude || 0, time ? time.to_i : "-Infinity"])
      end
      geom = points.one? ? points.first : "ST_MakeLine(ARRAY[#{points.join(', ')}])"

      GpxTrack.connection.execute(GpxTrack.sanitize_sql_array([<<~SQL.squish, track.trace.id, track.trackid, track.segment, track.started_at, track.ended_at]))
        INSERT INTO gpx_tracks (gpx_id, trackid, segment, geom, started_at, ended_at)
        VALUES (?, ?, ?, ST_QuantizeCoordinates(ST_SetSRID(#{geom}, 4326), 7), ?, ?)
      SQL

      track.gpx_id = track.trace.id
      track.reload
    end
  end
end

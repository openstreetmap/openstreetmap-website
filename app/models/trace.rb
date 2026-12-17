# frozen_string_literal: true

# == Schema Information
#
# Table name: gpx_files
#
#  id          :bigint           not null, primary key
#  user_id     :bigint           not null
#  visible     :boolean          default(TRUE), not null
#  name        :string           default(""), not null
#  size        :bigint
#  latitude    :float
#  longitude   :float
#  timestamp   :datetime         not null
#  description :string           default(""), not null
#  inserted    :boolean          not null
#  visibility  :enum             default("trackable"), not null
#
# Indexes
#
#  gpx_files_timestamp_idx            (timestamp)
#  gpx_files_visible_visibility_idx   (visible,visibility)
#  index_gpx_files_on_user_id_and_id  (user_id,id)
#
# Foreign Keys
#
#  gpx_files_user_id_fkey  (user_id => users.id)
#

class Trace < ApplicationRecord
  self.table_name = "gpx_files"

  belongs_to :user, :counter_cache => true
  has_many :tags, :class_name => "Tracetag", :foreign_key => "gpx_id", :dependent => :delete_all, :inverse_of => :trace
  has_many :points, :class_name => "Tracepoint", :foreign_key => "gpx_id", :dependent => :delete_all, :inverse_of => :trace
  has_many :gpx_tracks, :foreign_key => "gpx_id", :dependent => :delete_all, :inverse_of => :trace

  scope :visible, -> { where(:visible => true) }
  scope :visible_to, ->(u) { visible.where(:visibility => %w[public identifiable]).or(visible.where(:user => u)) }
  scope :visible_to_all, -> { where(:visibility => %w[public identifiable]) }
  scope :tagged, ->(t) { joins(:tags).where(:gpx_file_tags => { :tag => t }) }
  scope :imported, -> { where(:inserted => true) }

  has_one_attached :file, :service => Settings.trace_file_storage
  has_one_attached :image, :service => Settings.trace_image_storage
  has_one_attached :icon, :service => Settings.trace_icon_storage

  # Visibility values for new uploads, and the old ones kept for existing traces.
  VISIBILITIES = %w[trackable identifiable].freeze
  LEGACY_VISIBILITIES = %w[private public].freeze

  validates :user, :associated => true
  validates :name, :presence => true, :length => 1..255, :characters => true
  # Some old traces have no description, so only require one for new traces
  # and for traces that already have one
  validates :description, :presence => true, :if => -> { new_record? || description_in_database.present? }
  validates :description, :length => ..255, :characters => true
  validates :timestamp, :presence => true
  validates :visibility, :inclusion => VISIBILITIES + LEGACY_VISIBILITIES
  validates :visibility, :inclusion => { :in => VISIBILITIES }, :on => :create
  validate :visibility_not_changed_to_legacy, :on => :update
  validate :validate_tags

  after_save :set_filename

  # True if a new upload can use this visibility.
  def self.valid_visibility?(visibility)
    VISIBILITIES.include?(visibility)
  end

  # True if this is an old visibility (private or public) that new uploads no longer use.
  def self.legacy_visibility?(visibility)
    LEGACY_VISIBILITIES.include?(visibility)
  end

  # Visibility for new uploads when the user has no preference.
  def self.default_visibility
    "trackable"
  end

  # Visibilities this trace can use, including its legacy one if it has one.
  def selectable_visibilities
    if Trace.legacy_visibility?(visibility)
      [visibility] + VISIBILITIES
    else
      VISIBILITIES
    end
  end

  def tagstring
    tags.collect(&:tag).join(", ")
  end

  def tagstring=(s)
    names = if s.include? ","
              s.split(",").map(&:strip).reject(&:empty?)
            else
              # do as before for backwards compatibility:
              s.split
            end

    tags.clear

    names.each do |name|
      tags.build(:tag => name)
    end
  end

  def file=(attachable)
    case attachable
    when ActionDispatch::Http::UploadedFile, Rack::Test::UploadedFile
      type = content_type(attachable.path)

      if type == Mime[:gpx] && !compressed?(attachable.path)
        # Gzip plain GPX before sending to storage service to save space.
        gz = Tempfile.new(["trace", ".gpx.gz"])
        gz.binmode

        writer = Zlib::GzipWriter.new(gz)
        File.open(attachable.path, "rb") { |source| IO.copy_stream(source, writer) }
        writer.finish
        gz.rewind
        # Delete the temp file from disk now, but keep gz open. Active Storage still
        # reads this open handle to upload on save same as xml_file.
        gz.unlink

        # Mark the file as gzipped by the server, so the download and xml_file
        # know to decompress it. The value is a string because S3 only takes
        # strings in the object metadata.
        metadata = { "server_gzipped" => "true" }

        super(:io => gz,
              :filename => attachable.original_filename,
              :content_type => "application/gpx+xml",
              :metadata => { "custom" => metadata },
              :identify => false)
      else
        super(:io => attachable,
              :filename => attachable.original_filename,
              :content_type => type,
              :identify => false)
      end
    else
      super
    end
  end

  def public?
    %w[public identifiable].include?(visibility)
  end

  def trackable?
    %w[trackable identifiable].include?(visibility)
  end

  # True when the server stored this GPX gzipped. Only new files, old traces
  # return false.
  def gzipped_by_server?
    file.custom_metadata["server_gzipped"].present?
  end

  def identifiable?
    visibility == "identifiable"
  end

  def large_picture
    image.blob.download
  end

  def icon_picture
    icon.blob.download
  end

  def mime_type
    file.content_type
  end

  def extension_name
    case mime_type
    when "application/x-tar+gzip" then ".tar.gz"
    when "application/x-tar+x-bzip2" then ".tar.bz2"
    when "application/x-tar" then ".tar"
    when "application/zip" then ".zip"
    when "application/gzip" then ".gpx.gz"
    when "application/x-bzip2" then ".gpx.bz2"
    else ".gpx"
    end
  end

  def update_from_xml(xml, create: false)
    p = XML::Parser.string(xml, :options => XML::Parser::Options::NOERROR)
    doc = p.parse
    pt = doc.find_first("//osm/gpx_file")

    if pt
      update_from_xml_node(pt, :create => create)
    else
      raise OSM::APIBadXMLError.new("trace", xml, "XML doesn't contain an osm/gpx_file element.")
    end
  rescue LibXML::XML::Error, ArgumentError => e
    raise OSM::APIBadXMLError.new("trace", xml, e.message)
  end

  def update_from_xml_node(pt, create: false)
    raise OSM::APIBadXMLError.new("trace", pt, "visibility missing") if pt["visibility"].nil?

    self.visibility = pt["visibility"]

    unless create
      raise OSM::APIBadXMLError.new("trace", pt, "ID is required when updating.") if pt["id"].nil?

      id = pt["id"].to_i
      # .to_i will return 0 if there is no number that can be parsed.
      # We want to make sure that there is no id with zero anyway
      raise OSM::APIBadUserInput, "ID of trace cannot be zero when updating." if id.zero?
      raise OSM::APIBadUserInput, "The id in the url (#{self.id}) is not the same as provided in the xml (#{id})" unless self.id == id
    end

    # We don't care about the time, as it is explicitly set on create/update/delete
    # We don't care about the visibility as it is implicit based on the action
    # and set manually before the actual delete
    self.visible = true

    description = pt.find("description").first
    raise OSM::APIBadXMLError.new("trace", pt, "description missing") if description.nil?

    self.description = description.content

    tags.clear

    pt.find("tag").each do |tag|
      tags.build(:tag => tag.content)
    end
  end

  def xml_file
    # Gzipped if the user sent a .gz or the server gzipped it.
    gzipped = file.content_type.end_with?("gzip") || gzipped_by_server?
    bzipped = file.content_type.end_with?("bzip2")
    zipped = file.content_type.start_with?("application/zip")
    tarred = file.content_type.start_with?("application/x-tar")

    file.open do |tracefile|
      if gzipped || bzipped || zipped || tarred
        file = Tempfile.new("trace.#{id}")

        if tarred && gzipped
          system("tar", "-zxOf", tracefile.path, :out => file.path)
        elsif tarred && bzipped
          system("tar", "-jxOf", tracefile.path, :out => file.path)
        elsif tarred
          system("tar", "-xOf", tracefile.path, :out => file.path)
        elsif gzipped
          system("gunzip", "-c", tracefile.path, :out => file.path)
        elsif bzipped
          system("bunzip2", "-c", tracefile.path, :out => file.path)
        elsif zipped
          system("unzip", "-p", tracefile.path, "-x", "__MACOSX/*", :out => file.path, :err => "/dev/null")
        end

        file.unlink
      else
        file = File.open(tracefile.path)
      end

      file
    end
  end

  def import
    logger.info("GPX Import importing #{name} (#{id}) from #{user.email}")

    file.open do |file|
      gpx = GPX::File.new(file.path, :maximum_points => Settings.max_trace_size)

      f_lat = 0
      f_lon = 0
      first = true

      # If there are any existing points for this trace then delete them
      Tracepoint.where(:trace => id).delete_all

      gpx.points.each_slice(1_000) do |points|
        # Gather the trace points together for a bulk import
        tracepoints = []

        points.each do |point|
          if first
            f_lat = point.latitude
            f_lon = point.longitude
            first = false
          end

          tp = Tracepoint.new
          tp.lat = point.latitude
          tp.lon = point.longitude
          tp.altitude = point.altitude
          tp.timestamp = point.timestamp
          tp.gpx_id = id
          tp.trackid = point.segment
          tracepoints << tp
        end

        # Run the before_save and before_create callbacks, and then import them in bulk with activerecord-import
        tracepoints.each do |tp|
          tp.run_callbacks(:save) { false }
          tp.run_callbacks(:create) { false }
        end

        Tracepoint.import!(tracepoints)
      end

      if gpx.actual_points.positive?
        max_lat = Tracepoint.where(:trace => id).maximum(:latitude)
        min_lat = Tracepoint.where(:trace => id).minimum(:latitude)
        max_lon = Tracepoint.where(:trace => id).maximum(:longitude)
        min_lon = Tracepoint.where(:trace => id).minimum(:longitude)

        max_lat = max_lat.to_f / 10000000
        min_lat = min_lat.to_f / 10000000
        max_lon = max_lon.to_f / 10000000
        min_lon = min_lon.to_f / 10000000

        self.latitude = f_lat
        self.longitude = f_lon
        image.attach(:io => gpx.picture(min_lat, min_lon, max_lat, max_lon, gpx.actual_points), :filename => "#{id}.gif", :content_type => "image/gif")
        icon.attach(:io => gpx.icon(min_lat, min_lon, max_lat, max_lon), :filename => "#{id}_icon.gif", :content_type => "image/gif")
        self.size = gpx.actual_points
        self.inserted = true
        save!
      end

      logger.info "done trace #{id}"

      gpx
    end
  end

  def schedule_import
    TraceImporterJob.new(self).enqueue(:priority => user.traces.where(:inserted => false).count)
  end

  def schedule_destruction
    TraceDestroyerJob.perform_later(self)
  end

  private

  def content_type(file)
    file_type = Open3.capture2("/usr/bin/file", "-Lb", file).first.chomp

    case file_type
    when /\bcompressed data,/ then file_type = Open3.capture2("/usr/bin/file", "-Lbz", file).first.chomp
    end

    case file_type
    when /\btar archive\b.*\bgzip\b/ then "application/x-tar+gzip"
    when /\btar archive\b.*\bbzip2\b/ then "application/x-tar+x-bzip2"
    when /\btar archive\b/ then "application/x-tar"
    when /\bZip archive\b/ then "application/zip"
    when /\bXML\b.*\bgzip\b/ then "application/gzip"
    when /\bXML\b.*\bbzip2\b/ then "application/x-bzip2"
    else "application/gpx+xml"
    end
  end

  # True when the file is already compressed. content_type falls back to plain
  # GPX when it can't tell what a compressed file holds, so we check this
  # before we gzip an upload.
  def compressed?(file)
    Open3.capture2("/usr/bin/file", "-Lb", file).first.match?(/\bcompressed data,/)
  end

  def set_filename
    file.blob.update(:filename => "#{id}#{extension_name}") if file.attached?
  end

  # Prevent an existing trace from changing its visibility from a current value back to a legacy one.
  def visibility_not_changed_to_legacy
    return unless visibility_changed?
    return unless Trace.legacy_visibility?(visibility) && Trace.valid_visibility?(visibility_was)

    errors.add(:visibility, :cannot_change_to_legacy)
  end

  # Report problems with new tags against the tag string, so that they
  # are shown next to the tags field when uploading or editing a trace
  def validate_tags
    tags.select(&:new_record?).reject(&:valid?).each do |tag|
      tag.errors.each { |error| errors.import(error, :attribute => :tagstring) }
    end
  end
end

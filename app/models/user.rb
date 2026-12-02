# frozen_string_literal: true

# == Schema Information
#
# Table name: users
#
#  email                      :string           not null
#  id                         :bigint           not null, primary key
#  pass_crypt                 :string           not null
#  creation_time              :datetime         not null
#  display_name               :string           default(""), not null
#  data_public                :boolean          default(FALSE), not null
#  description                :text             default(""), not null
#  home_lat                   :float
#  home_lon                   :float
#  home_zoom                  :integer          default(3)
#  pass_salt                  :string
#  email_valid                :boolean          default(FALSE), not null
#  new_email                  :string
#  languages                  :string
#  status                     :enum             default("pending"), not null
#  terms_agreed               :datetime
#  consider_pd                :boolean          default(FALSE), not null
#  auth_uid                   :string
#  preferred_editor           :string
#  terms_seen                 :boolean          default(FALSE), not null
#  description_format         :enum             default("markdown"), not null
#  changesets_count           :integer          default(0), not null
#  traces_count               :integer          default(0), not null
#  diary_entries_count        :integer          default(0), not null
#  image_use_gravatar         :boolean          default(FALSE), not null
#  auth_provider              :string
#  home_tile                  :bigint
#  tou_agreed                 :datetime
#  diary_comments_count       :integer          default(0)
#  note_comments_count        :integer          default(0)
#  creation_address           :inet
#  home_location_name         :string
#  company                    :string
#  public_heatmap             :boolean          default(TRUE), not null
#  unread_notifications_count :integer
#
# Indexes
#
#  index_users_on_creation_address   (creation_address inet_ops) USING gist
#  users_auth_idx                    (auth_provider,auth_uid) UNIQUE
#  users_display_name_canonical_idx  (lower(NORMALIZE(display_name, NFKC)))
#  users_display_name_idx            (display_name) UNIQUE
#  users_email_idx                   (email) UNIQUE
#  users_email_lower_idx             (lower((email)::text))
#  users_home_idx                    (home_tile)
#

class User < ApplicationRecord
  include AASM

  has_many :traces, -> { where(:visible => true) }
  has_many :diary_entries, -> { order(:created_at => :desc) }, :inverse_of => :user
  has_many :diary_comments, -> { order(:created_at => :desc) }, :inverse_of => :user
  has_many :diary_entry_subscriptions, :class_name => "DiaryEntrySubscription"
  has_many :diary_subscriptions, :through => :diary_entry_subscriptions, :source => :diary_entry
  has_many :messages, -> { where(:to_user_visible => true, :muted => false).order(:sent_on => :desc).preload(:sender, :recipient) }, :foreign_key => :to_user_id
  has_many :new_messages, -> { where(:to_user_visible => true, :muted => false, :message_read => false).order(:sent_on => :desc) }, :class_name => "Message", :foreign_key => :to_user_id
  has_many :sent_messages, -> { where(:from_user_visible => true).order(:sent_on => :desc).preload(:sender, :recipient) }, :class_name => "Message", :foreign_key => :from_user_id
  has_many :muted_messages, -> { where(:to_user_visible => true, :muted => true).order(:sent_on => :desc).preload(:sender, :recipient) }, :class_name => "Message", :foreign_key => :to_user_id
  has_many :follows, -> { joins(:following).where(:users => { :status => %w[active confirmed] }) }
  has_many :followings, :through => :follows, :source => :following
  has_many :preferences, :class_name => "UserPreference"
  has_many :changesets, -> { order(:created_at => :desc) }, :inverse_of => :user
  has_many :changeset_comments, :foreign_key => :author_id, :inverse_of => :author
  has_many :changeset_subscriptions, :foreign_key => :subscriber_id
  has_many :note_comments, :foreign_key => :author_id, :inverse_of => :author
  has_many :notes, :through => :note_comments
  has_many :note_subscriptions, :class_name => "NoteSubscription"
  has_many :subscribed_notes, :through => :note_subscriptions, :source => :note

  has_many :oauth2_applications, :class_name => Doorkeeper.config.application_model.name, :as => :owner
  has_many :access_grants, :class_name => Doorkeeper.config.access_grant_model.name, :foreign_key => :resource_owner_id
  has_many :access_tokens, :class_name => Doorkeeper.config.access_token_model.name, :foreign_key => :resource_owner_id

  has_many :blocks, :class_name => "UserBlock"
  has_many :blocks_created, :class_name => "UserBlock", :foreign_key => :creator_id, :inverse_of => :creator

  has_many :mutes, -> { order(:created_at => :desc) }, :class_name => "UserMute", :foreign_key => :owner_id, :inverse_of => :owner
  has_many :muted_users, :through => :mutes, :source => :subject

  has_many :roles, :class_name => "UserRole"

  has_many :issues, :class_name => "Issue", :foreign_key => :reported_user_id, :inverse_of => :reported_user
  has_many :issue_comments

  has_many :reports

  has_many :web_notifications, -> { where(:type => ApplicationNotifier.web_notification_types) }, :as => :recipient, :class_name => "Noticed::Notification"

  has_many :social_links
  accepts_nested_attributes_for :social_links, :allow_destroy => true

  scope :visible, -> { where(:status => %w[pending active confirmed]) }
  scope :active, -> { where(:status => %w[active confirmed]) }
  scope :identifiable, -> { where(:data_public => true) }

  # Types which a) have trusted libvips loaders and also b) can be shown in browsers and email clients,
  # either directly or because their variants are converted to PNG
  AVATAR_CONTENT_TYPES = %w[image/png image/jpeg image/gif image/webp image/tiff image/heic image/heif image/avif].freeze

  has_one_attached :avatar, :service => Settings.avatar_storage

  validates :display_name, :presence => true, :length => { :maximum => 255 },
                           :exclusion => %w[new terms save confirm confirm-email go_public reset-password forgot-password suspended]
  validates :display_name, :if => proc { |u| u.display_name_changed? },
                           :normalized_uniqueness => { :case_sensitive => false }
  validates :display_name, :if => proc { |u| u.display_name_changed? },
                           :characters => { :url_safe => true },
                           :whitespace => { :leading => false, :trailing => false },
                           :width => { :minimum => 3 }
  validate :display_name_cannot_be_user_id_with_other_id, :if => proc { |u| u.display_name_changed? }
  validates :email, :presence => true, :characters => true
  validates :email, :if => proc { |u| u.email_changed? },
                    :uniqueness => { :case_sensitive => false }
  validates :email, :if => proc { |u| u.email_changed? },
                    :whitespace => { :leading => false, :trailing => false }
  validates :new_email, :characters => true
  validates :pass_crypt, :confirmation => true, :length => 8..255
  validates :home_lat, :allow_nil => true, :numericality => true, :inclusion => { :in => -90..90 }
  validates :home_lon, :allow_nil => true, :numericality => true, :inclusion => { :in => -180..180 }
  validates :home_zoom, :allow_nil => true, :numericality => { :only_integer => true }
  validates :preferred_editor, :inclusion => Editors::ALL_EDITORS, :allow_nil => true
  validates :auth_uid, :unless => proc { |u| u.auth_provider.nil? },
                       :uniqueness => { :scope => :auth_provider }
  validates :avatar, :if => proc { |u| u.attachment_changes["avatar"] },
                     :attached => true,
                     :content_type => { :in => AVATAR_CONTENT_TYPES },
                     :size => { :less_than_or_equal_to => proc { Settings.max_avatar_size } }
  validates :avatar, :processable_file => true
  validates :description, :length => 0..65536

  validates :email, :deliverable_email => true, :if => proc { |u| u.email_changed? }
  validates :new_email, :deliverable_email => true, :allow_blank => true, :if => proc { |u| u.new_email_changed? }

  alias_attribute :created_at, :creation_time

  before_save :encrypt_password
  before_save :update_tile
  before_save :normalise_avatar
  after_save :spam_check

  generates_token_for :new_user, :expires_in => 1.week do
    fingerprint
  end

  generates_token_for :new_email, :expires_in => 1.week do
    fingerprint(new_email)
  end

  generates_token_for :password_reset, :expires_in => 1.week do
    fingerprint
  end

  def display_name_cannot_be_user_id_with_other_id
    display_name&.match(/^user_(\d+)$/i) do |m|
      errors.add :display_name, I18n.t("activerecord.errors.messages.display_name_is_user_n") unless m[1].to_i == id
    end
  end

  def to_param
    display_name
  end

  def self.lookup(username)
    username.strip!

    user = find_by("email = ? OR display_name = ?", username, username)

    if user.nil?
      users = where("LOWER(email) = LOWER(?) OR LOWER(NORMALIZE(display_name, NFKC)) = LOWER(NORMALIZE(?, NFKC))", username, username)

      user = users.first if users.one?
    end

    user if user && user.status != "deleted"
  end

  def password_expired?
    !PasswordHash.valid?(pass_crypt, pass_salt)
  end

  def password_matches?(password)
    if PasswordHash.check(pass_crypt, pass_salt, password)
      if PasswordHash.upgrade?(pass_crypt, pass_salt)
        self.pass_crypt, self.pass_salt = PasswordHash.create(password)
        save
      end

      true
    else
      false
    end
  end

  aasm :column => :status, :no_direct_assignment => true do
    state :pending, :initial => true
    state :active
    state :confirmed
    state :suspended
    state :deleted

    # A normal account is active
    event :activate do
      transitions :from => :pending, :to => :active
    end

    # Used in test suite, not something that we would normally need to do.
    if Rails.env.test?
      event :deactivate do
        transitions :from => :active, :to => :pending
      end
    end

    # To confirm an account is used to override the spam scoring
    event :confirm do
      transitions :from => [:pending, :active, :suspended], :to => :confirmed
    end

    # To unconfirm an account is to make it subject to future spam scoring again
    event :unconfirm do
      transitions :from => :confirmed, :to => :active
    end

    # Accounts can be automatically suspended by spam_check
    event :suspend do
      before do
        close_open_issues
      end

      transitions :from => [:pending, :active, :confirmed], :to => :suspended
    end

    # Unsuspending an account moves it back to active without overriding the spam scoring
    event :unsuspend do
      transitions :from => :suspended, :to => :active
    end

    # Mark the account as deleted but keep all data intact
    # Only to be used in tests. There's currently no production
    # use for this transition.
    event :mark_deleted do
      before do
        close_open_issues
      end

      transitions :from => [:pending, :active, :confirmed, :suspended], :to => :deleted
    end

    event :undelete do
      transitions :from => [:deleted], :to => :active
    end

    # Mark the account as deleted and remove personal data
    event :soft_destroy do
      before do
        close_open_issues
        revoke_authentication_tokens
        remove_personal_data
      end

      transitions :from => [:pending, :active, :confirmed, :suspended], :to => :deleted
    end
  end

  def description
    RichText.new(self[:description_format], self[:description])
  end

  def languages
    attribute_present?(:languages) ? self[:languages].split(/ *[, ] */) : []
  end

  def languages=(languages)
    self[:languages] = languages.join(",")
  end

  def preferred_languages
    @preferred_languages ||= Locale.list(languages)
  end

  def preferred_color_scheme(*priority_list)
    color_preferences = preferences.color_schemes.where.not(:v => "auto").pluck(:k, :v).to_h
    priority_list.each do |target|
      scheme = color_preferences["#{target}.color_scheme"]
      return scheme unless scheme.nil?
    end
    nil
  end

  def default_diary_language
    diary_language_preference = preferences.find_by(:k => "diary.default_language")
    if diary_language_preference
      diary_language_preference.v
    else
      languages.find { |l| Language.exists?(:code => l) }
    end
  end

  def default_diary_language=(language)
    preference = preferences.find_or_create_by(:k => "diary.default_language")
    preference.update!(:v => language)
  end

  def default_trace_visibility
    visibility = preferences.find_by(:k => "gps.trace.visibility")&.v
    if Trace.valid_visibility?(visibility)
      visibility
    else
      Trace.default_visibility
    end
  end

  def notification_preferences
    @notification_preferences ||= UserNotificationPreferences.new(self)
  end

  def home_location?
    home_lat && home_lon
  end

  def nearby(radius = Settings.nearby_radius, num = Settings.nearby_users)
    if home_location?
      gc = OSM::GreatCircle.new(home_lat, home_lon)
      sql_for_area = QuadTile.sql_for_area(gc.bounds(radius), "home_")
      sql_for_distance = gc.sql_for_distance("home_lat", "home_lon")
      nearby = User.active.identifiable
                   .where.not(:id => id)
                   .where(sql_for_area)
                   .where("#{sql_for_distance} <= ?", radius)
                   .order(Arel.sql(sql_for_distance))
                   .limit(num)
    else
      nearby = []
    end
    nearby
  end

  def distance(nearby_user)
    OSM::GreatCircle.new(home_lat, home_lon).distance(nearby_user.home_lat, nearby_user.home_lon)
  end

  def follows?(user)
    follows.exists?(:following => user)
  end

  ##
  # returns true if a user is visible
  def visible?
    %w[pending active confirmed].include? status
  end

  ##
  # returns true if a user is active
  def active?
    %w[active confirmed].include? status
  end

  ##
  # returns true if the user has the moderator role, false otherwise
  def moderator?
    role? "moderator"
  end

  ##
  # returns true if the user has the administrator role, false otherwise
  def administrator?
    role? "administrator"
  end

  ##
  # returns true if the user has the importer role, false otherwise
  def importer?
    role? "importer"
  end

  ##
  # returns true if the user has the requested role
  def role?(role)
    roles.any? { |r| r.role == role }
  end

  ##
  # returns the first active block which would require users to view
  # a message, or nil if there are none.
  def blocked_on_view
    blocks.active.detect(&:needs_view?)
  end

  ##
  # close any open issues
  def close_open_issues
    issues.with_status(:open).each(&:resolve!)
  end

  ##
  # revoke any authentication tokens
  def revoke_authentication_tokens
    access_tokens.not_expired.each(&:revoke)
  end

  ##
  # remove personal data - leave the account but purge most personal data
  def remove_personal_data
    avatar.purge_later

    self.display_name = "user_#{id}"
    self.description = ""
    self.home_lat = nil
    self.home_lon = nil
    self.email_valid = false
    self.new_email = nil
    self.auth_provider = nil
    self.auth_uid = nil

    save
  end

  ##
  # return a spam score for a user
  def spam_score
    SpamScorer.new_from_user(self).score
  end

  ##
  # perform a spam check on a user
  def spam_check
    suspend! if !confirmed? && may_suspend? && spam_score > Settings.spam_threshold
  end

  ##
  # suspend the user only if allowed by aasm rules
  def suspend_if_possible!
    suspend! if may_suspend?
  end

  ##
  # return an oauth 2 access token for a specified application
  def oauth_token(application_id)
    application = Doorkeeper.config.application_model.find_by(:uid => application_id)

    Doorkeeper.config.access_token_model.find_or_create_for(
      :application => application,
      :resource_owner => self,
      :scopes => application.scopes
    )
  end

  def fingerprint(*extra)
    digest = Digest::SHA256.new
    digest.update(email)
    digest.update(pass_crypt)
    extra.each { |value| digest.update(value.to_s) }
    digest.hexdigest
  end

  def active_reports
    issues
      .with_status(:open)
      .joins(:reports)
      .where("reports.updated_at >= COALESCE(issues.resolved_at, '1970-01-01')")
      .count
  end

  def max_messages_per_hour
    account_age_in_seconds = Time.now.utc - created_at
    account_age_in_hours = account_age_in_seconds / 3600
    recent_messages = messages.where(:sent_on => (Time.now.utc - 3600)..).count
    max_messages = account_age_in_hours.ceil + recent_messages - (active_reports * 10)
    max_messages.clamp(0, Settings.max_messages_per_hour)
  end

  def max_follows_per_hour
    account_age_in_seconds = Time.now.utc - created_at
    account_age_in_hours = account_age_in_seconds / 3600
    recent_follows = Follow.where(:following => self).where(:created_at => (Time.now.utc - 3600)..).count
    max_follows = account_age_in_hours.ceil + recent_follows - (active_reports * 10)
    max_follows.clamp(0, Settings.max_follows_per_hour)
  end

  def max_changeset_comments_per_hour
    if moderator?
      Settings.moderator_changeset_comments_per_hour
    else
      previous_comments = changeset_comments.limit(Settings.comments_to_max_changeset_comments).count
      max_comments = previous_comments / Settings.comments_to_max_changeset_comments.to_f * Settings.max_changeset_comments_per_hour
      max_comments = max_comments.floor.clamp(Settings.initial_changeset_comments_per_hour, Settings.max_changeset_comments_per_hour)
      max_comments /= 2**active_reports
      max_comments.floor.clamp(Settings.min_changeset_comments_per_hour, Settings.max_changeset_comments_per_hour)
    end
  end

  def deletion_allowed_at
    unless Settings.user_account_deletion_delay.nil?
      last_changeset = changesets.reorder(:closed_at => :desc).first
      return last_changeset.closed_at.utc + Settings.user_account_deletion_delay.hours if last_changeset
    end
    creation_time.utc
  end

  def deletion_allowed?
    deletion_allowed_at <= Time.now.utc
  end

  ##
  # check if this user has a gravatar and set the user pref is true
  def gravatar_enable!
    # code from example https://en.gravatar.com/site/implement/images/ruby/
    return false if avatar.attached?

    begin
      hash = Digest::MD5.hexdigest(email.downcase)
      url = "https://www.gravatar.com/avatar/#{hash}?d=404" # without d=404 we will always get an image back
      response = OSM.http_client.get(URI.parse(url))
      available = response.success?
    rescue StandardError
      available = false
    end

    oldsetting = image_use_gravatar
    self.image_use_gravatar = available
    oldsetting != image_use_gravatar
  end

  def unread_notifications_count
    super || update_unread_notifications_count!
  end

  def update_unread_notifications_count!
    web_notifications.unread.reload.size.tap do |count|
      update_attribute!(:unread_notifications_count, count)
    end
  end

  private

  def encrypt_password
    if pass_crypt_confirmation
      self.pass_crypt, self.pass_salt = PasswordHash.create(pass_crypt)
      self.pass_crypt_confirmation = nil
    end
  end

  def update_tile
    self.home_tile = QuadTile.tile_for_point(home_lat, home_lon) if home_location?
  end

  # Replace a newly uploaded avatar with a normalised copy, before it is stored.
  def normalise_avatar
    change = attachment_changes["avatar"]
    return if change.nil? || change.is_a?(ActiveStorage::Attached::Changes::DeleteOne)
    raise ArgumentError, "Unsupported avatar change: #{change.class}" unless change.is_a?(ActiveStorage::Attached::Changes::CreateOne)

    source = case change.attachable
             when ActionDispatch::Http::UploadedFile then change.attachable
             when Hash then change.attachable.fetch(:io)
             else raise ArgumentError, "Unsupported avatar attachable: #{change.attachable.class}"
             end

    self.avatar = AvatarNormaliser.normalise(source, change.blob.content_type)
  rescue Vips::Error
    errors.add(:avatar, :file_not_processable)
    throw :abort
  end
end

# frozen_string_literal: true

require "test_helper"

class UserTest < ActiveSupport::TestCase
  include Rails::Dom::Testing::Assertions::SelectorAssertions

  def test_invalid_with_empty_attributes
    user = build(:user, :email => nil,
                        :pass_crypt => nil,
                        :display_name => nil,
                        :home_lat => nil,
                        :home_lon => nil)
    assert_not_predicate user, :valid?
    assert_predicate user.errors[:email], :any?
    assert_predicate user.errors[:pass_crypt], :any?
    assert_predicate user.errors[:display_name], :any?
    assert_predicate user.errors[:home_lat], :none?
    assert_predicate user.errors[:home_lon], :none?
  end

  def test_unique_email
    existing_user = create(:user)
    new_user = build(:user, :email => existing_user.email)
    assert_not new_user.save
    assert_includes new_user.errors[:email], "has already been taken"
  end

  def test_unique_display_name
    create(:user, :display_name => "H\u{e9}nryIV")

    %W[H\u{e9}nryIV he\u{301}nryiv H\u{c9}nry\u2163 he\u{301}nry\u2173].each do |name|
      new_user = build(:user, :display_name => name)
      assert_not new_user.save
      assert_includes new_user.errors[:display_name], "has already been taken"
    end
  end

  def test_email_valid
    ok = %w[a@s.com test@shaunmcdonald.me.uk hello_local@ping-d.ng
            test_local@openstreetmap.org test-local@example.com]
    bad = %w[hi ht@ n@ @.com help@.me.uk help"hi.me.uk も対@応します
             輕觸搖晃的遊戲@ah.com も対応します@s.name a!b@example.com]

    ok.each do |email|
      user = build(:user)
      user.email = email
      assert user.valid?(:save), "#{email} isn't valid when it should be"
    end

    bad.each do |email|
      user = build(:user)
      user.email = email
      assert user.invalid?(:save), "#{email} is valid when it shouldn't be"
    end
  end

  def test_new_email_valid
    ok = %w[a@s.com]
    bad = %w[help@.me.uk a!b@example.com]

    ok.each do |email|
      user = build(:user)
      user.new_email = email
      assert user.valid?(:save), "#{email} isn't valid when it should be"
    end

    bad.each do |email|
      user = build(:user)
      user.new_email = email
      assert user.invalid?(:save), "#{email} is valid when it shouldn't be"
    end
  end

  def test_display_name_length
    user = build(:user)
    user.display_name = "123"
    assert_predicate user, :valid?, "should allow 3 char name name"
    user.display_name = "12"
    assert_not_predicate user, :valid?, "should not allow 2 char name"
    user.display_name = ""
    assert_not_predicate user, :valid?, "should not allow blank/0 char name"
    user.display_name = nil
    assert_not_predicate user, :valid?, "should not allow nil value"
  end

  def test_display_name_width
    user = build(:user)
    user.display_name = "123"
    assert_predicate user, :valid?, "should allow 3 column name name"
    user.display_name = "12"
    assert_not_predicate user, :valid?, "should not allow 2 column name"
    user.display_name = "1\u{200B}2"
    assert_not_predicate user, :valid?, "should not allow 2 column name"
    user.display_name = "\u{200B}\u{200B}\u{200B}"
    assert_not_predicate user, :valid?, "should not allow 0 column name"
    user.display_name = "\u{202E}" * 7
    assert_not_predicate user, :valid?, "should not allow right-to-left overrides"
    user.display_name = "\u{2800}\u{2800}\u{2800}"
    assert_not_predicate user, :valid?, "should not allow blank braille patterns"
    user.display_name = "\u{AD}\u{AD}\u{AD}"
    assert_not_predicate user, :valid?, "should not allow soft hyphens"
    user.display_name = "\u{81}\u{81}\u{81}"
    assert_not_predicate user, :valid?, "should not allow C1 control codes"
    user.display_name = "\u{E000}\u{E000}\u{E000}"
    assert_not_predicate user, :valid?, "should not allow private use codepoints"
    user.display_name = "\u{50000}\u{50000}\u{50000}"
    assert_not_predicate user, :valid?, "should not allow unassigned codepoints"
    user.display_name = "\u{1D159}\u{1D159}\u{1D159}"
    assert_not_predicate user, :valid?, "should not allow null noteheads"
    user.display_name = "1 2"
    assert_not_predicate user, :valid?, "should not count spaces"
    user.display_name = "王伟"
    assert_predicate user, :valid?, "should allow 2 wide codepoints"
    user.display_name = "田中"
    assert_predicate user, :valid?, "should allow 2 wide codepoints"
    user.display_name = "기호"
    assert_predicate user, :valid?, "should allow 2 wide codepoints"
    user.display_name = "می\u{200C}خواهم"
    assert_predicate user, :valid?, "should allow zero width non-joiners"
  end

  def test_display_name_width_unchanged_is_valid
    user = build(:user, :display_name => "\u{2800}\u{2800}\u{2800}")
    user.save(:validate => false)
    user.reload

    assert_predicate user, :valid?, "blank display_name is invalid but it hasn't been changed"
  end

  def test_display_name_valid
    # Due to sanitisation in the view some of these that you might not
    # expect are allowed
    # However, would they affect the xml planet dumps?
    ok = ["Name", "'me", "he\"", "<hr>", "*ho", "\"help\"@",
          "vergrößern", "ルシステムにも対応します", "輕觸搖晃的遊戲", "space space"]
    # These need to be 3 chars in length, otherwise the length test above
    # should be used.
    bad = ["<hr/>", "test@example.com", "s/f", "aa/", "aa;", "aa.",
           "aa,", "aa?", "/;.,?", "も対応します/", "#ping",
           "foo\x1fbar", "foo\x7fbar", "foo\ufffebar", "foo\uffffbar",
           "new", "terms", "save", "confirm", "confirm-email",
           "go_public", "reset-password", "forgot-password", "suspended",
           "trailing whitespace ", " leading whitespace"]
    ok.each do |display_name|
      user = build(:user)
      user.display_name = display_name
      assert_predicate user, :valid?, "#{display_name} is invalid, when it should be"
    end

    bad.each do |display_name|
      user = build(:user)
      user.display_name = display_name
      assert_not_predicate user, :valid?, "#{display_name} is valid when it shouldn't be"
    end
  end

  def test_display_name_user_id_new
    existing_user = create(:user)
    user = build(:user)

    user.display_name = "user_#{existing_user.id}"
    assert_not_predicate user, :valid?, "user_<id> name is valid for existing user id when it shouldn't be"

    user.display_name = "user_#{existing_user.id + 1}"
    assert_not_predicate user, :valid?, "user_<id> name is valid for new user id when it shouldn't be"
  end

  def test_display_name_user_id_rename
    existing_user = create(:user)
    user = create(:user)

    user.display_name = "user_#{existing_user.id}"
    assert_not_predicate user, :valid?, "user_<id> name is valid for existing user id when it shouldn't be"

    user.display_name = "user_#{user.id}"
    assert_predicate user, :valid?, "user_<id> name is invalid for own id, when it should be"
  end

  def test_display_name_user_id_unchanged_is_valid
    user = build(:user, :display_name => "user_0")
    user.save(:validate => false)
    user.reload

    assert_predicate user, :valid?, "user_0 display_name is invalid but it hasn't been changed"
  end

  def test_description_length
    user = build(:user)
    user.description = "x" * 65536
    assert_predicate user, :valid?, "should allow 65536 char description"
    user.description = "x" * 65537
    assert_not_predicate user, :valid?, "should not allow 65537 char description"
    user.description = ""
    assert_predicate user, :valid?, "should allow blank/0 char description"
    user.description = nil
    assert_predicate user, :valid?, "should allow nil value"
  end

  def test_spam_score
    user = build(:user, :description => "foo [bar](http://example.com/) baz")
    assert_equal 12, user.spam_score
  end

  def test_suspend_if_possible
    active = create(:user, :active)
    active.suspend_if_possible!
    assert_equal "suspended", active.reload.status

    confirmed = create(:user, :confirmed)
    confirmed.suspend_if_possible!
    assert_equal "suspended", confirmed.reload.status

    suspended = create(:user, :suspended)
    suspended.suspend_if_possible!
    assert_equal "suspended", suspended.reload.status
  end

  def test_follows
    alice = create(:user, :active)
    bob = create(:user, :active)
    charlie = create(:user, :active)
    create(:follow, :follower => alice, :following => bob)

    assert alice.follows?(bob)
    assert_not alice.follows?(charlie)
    assert_not bob.follows?(alice)
    assert_not bob.follows?(charlie)
    assert_not charlie.follows?(bob)
    assert_not charlie.follows?(alice)
  end

  def test_users_nearby
    alice = create(:user, :active, :home_lat => 51.0, :home_lon => 1.0, :data_public => false)
    bob = create(:user, :active, :home_lat => 51.1, :home_lon => 1.0, :data_public => true)
    charlie = create(:user, :active, :home_lat => 51.1, :home_lon => 1.1, :data_public => true)
    david = create(:user, :active, :home_lat => 10.0, :home_lon => -123.0, :data_public => true)
    _edward = create(:user, :suspended, :home_lat => 10.0, :home_lon => -123.0, :data_public => true)
    south_pole_user = create(:user, :active, :home_lat => -90.0, :home_lon => 0.0, :data_public => true)
    vagrant_user = create(:user, :active, :home_lat => nil, :home_lon => nil, :data_public => true)

    # bob and charlie are both near alice
    assert_equal [bob, charlie], alice.nearby
    # charlie and alice are both near bob, but alice has their data private
    assert_equal [charlie], bob.nearby
    # david has no user nearby, since edward is not active
    assert_empty david.nearby
    # south_pole_user has no user nearby, and doesn't throw exception
    assert_empty south_pole_user.nearby
    # vagrant_user has no home location
    assert_empty vagrant_user.nearby
  end

  def test_friends
    norm = create(:user, :active)
    sec = create(:user, :active)
    create(:follow, :follower => norm, :following => sec)

    assert_equal [sec], norm.followings
    assert_equal 1, norm.followings.size

    assert_empty sec.followings
    assert_equal 0, sec.followings.size
  end

  def test_user_preferred_editor
    user = create(:user)
    assert_nil user.preferred_editor
    user.preferred_editor = "id"
    assert_equal "id", user.preferred_editor
    user.save!

    user.preferred_editor = "invalid_editor"
    assert_raise(ActiveRecord::RecordInvalid) { user.save! }
  end

  def test_heatmap_public_by_default
    # A bit roundabout, but want to make sure that
    # the factory doesn't betray us here by setting
    # a default value.
    attrs = attributes_for(:user)
    attrs.delete(:public_heatmap)
    user = User.new(attrs)
    user.save!
    assert_predicate user, :public_heatmap?
  end

  def test_visible
    pending = create(:user, :pending)
    active = create(:user, :active)
    confirmed = create(:user, :confirmed)
    suspended = create(:user, :suspended)
    deleted = create(:user, :deleted)

    assert User.visible.find(pending.id)
    assert User.visible.find(active.id)
    assert User.visible.find(confirmed.id)
    assert_raise ActiveRecord::RecordNotFound do
      User.visible.find(suspended.id)
    end
    assert_raise ActiveRecord::RecordNotFound do
      User.visible.find(deleted.id)
    end
  end

  def test_active
    pending = create(:user, :pending)
    active = create(:user, :active)
    confirmed = create(:user, :confirmed)
    suspended = create(:user, :suspended)
    deleted = create(:user, :deleted)

    assert User.active.find(active.id)
    assert User.active.find(confirmed.id)
    assert_raise ActiveRecord::RecordNotFound do
      User.active.find(pending.id)
    end
    assert_raise ActiveRecord::RecordNotFound do
      User.active.find(suspended.id)
    end
    assert_raise ActiveRecord::RecordNotFound do
      User.active.find(deleted.id)
    end
  end

  def test_identifiable
    public_user = create(:user, :data_public => true)
    private_user = create(:user, :data_public => false)

    assert User.identifiable.find(public_user.id)
    assert_raise ActiveRecord::RecordNotFound do
      User.identifiable.find(private_user.id)
    end
  end

  def test_languages
    user = create(:user, :languages => ["en"])
    assert_equal ["en"], user.languages
    user.languages = %w[de fr en]
    assert_equal %w[de fr en], user.languages
    user.languages = %w[fr de sl]
    assert_equal %w[fr de sl], user.preferred_languages.map(&:to_s)
    user = create(:user, :languages => %w[en de])
    assert_equal %w[en de], user.languages
  end

  def test_preferred_color_scheme_nil_if_nothing_selected
    user = create(:user)
    assert_nil user.preferred_color_scheme(:map, :site)
  end

  def test_preferred_color_scheme_as_selected
    preferences = [
      create(:user_preference, :k => "map.color_scheme", :v => "dark"),
      create(:user_preference, :k => "site.color_scheme", :v => "light")
    ]
    user = create(:user, :preferences => preferences)

    assert_equal "dark", user.preferred_color_scheme(:map, :site)
  end

  def test_preferred_color_scheme_fallback_if_auto
    preferences = [
      create(:user_preference, :k => "map.color_scheme", :v => "auto"),
      create(:user_preference, :k => "site.color_scheme", :v => "light")
    ]
    user = create(:user, :preferences => preferences)

    assert_nil user.preferred_color_scheme(:map)
    assert_equal "light", user.preferred_color_scheme(:map, :site)
  end

  def test_preferred_color_scheme_fallback_if_missing
    preferences = [
      create(:user_preference, :k => "site.color_scheme", :v => "light")
    ]
    user = create(:user, :preferences => preferences)

    assert_nil user.preferred_color_scheme(:map)
    assert_equal "light", user.preferred_color_scheme(:map, :site)
  end

  def test_default_diary_language_undefined
    create(:language, :code => "en")
    user = create(:user, :languages => [])
    assert_nil user.default_diary_language
  end

  def test_default_diary_language_known
    create(:language, :code => "en")
    user = create(:user, :languages => ["en"])
    assert_equal "en", user.default_diary_language
  end

  def test_default_diary_language_known_with_fallback
    create(:language, :code => "en")
    create(:language, :code => "fr")
    user = create(:user, :languages => ["fr en"])
    assert_equal "fr", user.default_diary_language
  end

  def test_default_diary_language_unknown
    create(:language, :code => "en")
    user = create(:user, :languages => ["unknown"])
    assert_nil user.default_diary_language
  end

  def test_default_diary_language_unknown_with_known_fallback
    create(:language, :code => "en")
    user = create(:user, :languages => ["unknown en"])
    assert_equal "en", user.default_diary_language
  end

  def test_default_diary_language_set
    create(:language, :code => "en")
    user = create(:user, :languages => [])

    assert_difference "user.preferences.count", 1 do
      assert_equal "en", (user.default_diary_language = "en")
    end

    user.reload
    assert_equal "en", user.default_diary_language
    preference = user.preferences.find_by(:k => "diary.default_language")
    assert_equal "en", preference.v
  end

  def test_default_diary_language_set_twice
    create(:language, :code => "en")
    create(:language, :code => "fr")
    user = create(:user, :languages => [])

    assert_difference "user.preferences.count", 1 do
      assert_equal "en", (user.default_diary_language = "en")
    end
    assert_difference "user.preferences.count", 0 do
      assert_equal "fr", (user.default_diary_language = "fr")
    end

    user.reload
    assert_equal "fr", user.default_diary_language
    preference = user.preferences.find_by(:k => "diary.default_language")
    assert_equal "fr", preference.v
  end

  def test_default_trace_visibility_undefined
    user = create(:user)
    assert_equal "trackable", user.default_trace_visibility
  end

  def test_default_trace_visibility_known
    user = create(:user)
    create(:user_preference, :user => user, :k => "gps.trace.visibility", :v => "identifiable")
    assert_equal "identifiable", user.default_trace_visibility
  end

  def test_default_trace_visibility_unsupported
    user = create(:user)
    create(:user_preference, :user => user, :k => "gps.trace.visibility", :v => "public")
    assert_equal "trackable", user.default_trace_visibility
  end

  def test_visible?
    assert_predicate build(:user, :pending), :visible?
    assert_predicate build(:user, :active), :visible?
    assert_predicate build(:user, :confirmed), :visible?
    assert_not_predicate build(:user, :suspended), :visible?
    assert_not_predicate build(:user, :deleted), :visible?
  end

  def test_active?
    assert_not_predicate build(:user, :pending), :active?
    assert_predicate build(:user, :active), :active?
    assert_predicate build(:user, :confirmed), :active?
    assert_not_predicate build(:user, :suspended), :active?
    assert_not_predicate build(:user, :deleted), :active?
  end

  def test_moderator?
    assert_not_predicate create(:user), :moderator?
    assert_predicate create(:moderator_user), :moderator?
  end

  def test_administrator?
    assert_not_predicate create(:user), :administrator?
    assert_predicate create(:administrator_user), :administrator?
  end

  def test_role?
    assert_not create(:user).role?("administrator")
    assert_not create(:user).role?("moderator")
    assert create(:administrator_user).role?("administrator")
    assert create(:moderator_user).role?("moderator")
  end

  def test_suspend
    user = create(:user)
    user.suspend
    assert_equal "suspended", user.status
  end

  def test_suspend_closes_issues
    user = create(:user)
    issue = create(:issue, :reportable => user)
    user.suspend
    assert_equal "suspended", user.status
    assert_equal "resolved", issue.reload.status
  end

  def test_avatar_supported_types
    %w[.png .jpg .gif .webp .tif].each do |extension|
      user = build(:user)
      user.avatar = { :io => StringIO.new(Vips::Image.black(1, 1).write_to_buffer(extension)), :filename => "avatar#{extension}" }
      assert_predicate user, :valid?, "#{extension} avatar should be accepted"
    end
  end

  def test_avatar_unsupported_types
    {
      "avatar.bmp" => ["BM", 58, 0, 0, 54, 40, 1, 1, 1, 24, 0, 4, 2835, 2835, 0, 0].pack("a2Vv2V4v2V6") + ("\0" * 4),
      "avatar.ico" => "\0\0\1\0\1\0#{"\0" * 40}",
      "avatar.psd" => "8BPS\0\1#{"\0" * 40}",
      "avatar.svg" => '<svg xmlns="http://www.w3.org/2000/svg" width="1" height="1"/>'
    }.each do |filename, data|
      user = build(:user)
      user.avatar = { :io => StringIO.new(data), :filename => filename }
      assert_not_predicate user, :valid?, "#{filename} should be rejected"
      assert_includes user.errors.details[:avatar].pluck(:error), :content_type_invalid
    end
  end

  # libvips loads these with libheif, whose decoder plugins aren't always
  # installed (e.g. there's no HEIC decoder on Ubuntu by default), so only
  # check that the content type is accepted
  def test_avatar_heif_types
    {
      "avatar.heic" => "\0\0\0\x18ftypheic\0\0\0\0mif1heic#{"\0" * 20}",
      "avatar.heif" => "\0\0\0\x18ftypmif1\0\0\0\0mif1heic#{"\0" * 20}",
      "avatar.avif" => "\0\0\0\x1cftypavif\0\0\0\0avifmif1miaf#{"\0" * 20}"
    }.each do |filename, data|
      user = build(:user)
      user.avatar = { :io => StringIO.new(data), :filename => filename }
      user.validate
      assert_not_includes user.errors.details[:avatar].pluck(:error), :content_type_invalid, "#{filename} should be accepted"
    end
  end

  def test_avatar_size_limit
    user = build(:user)
    user.avatar = { :io => StringIO.new(Vips::Image.black(100, 100).write_to_buffer(".png")), :filename => "avatar.png" }
    assert_predicate user, :valid?

    with_settings(:max_avatar_size => user.avatar.blob.byte_size - 1) do
      assert_not_predicate user, :valid?
      assert_includes user.errors.details[:avatar].pluck(:error), :file_size_not_less_than_or_equal_to
    end
  end

  def test_avatar_unsupported_type_already_attached
    user = create(:user)
    blob = ActiveStorage::Blob.create_and_upload!(:io => StringIO.new('<svg xmlns="http://www.w3.org/2000/svg" width="1" height="1"/>'), :filename => "avatar.svg")
    ActiveStorage::Attachment.create!(:name => "avatar", :record => user, :blob => blob)
    user.reload

    assert_predicate user, :valid?
  end

  def test_avatar_normalised_strips_metadata
    image = Vips::Image.black(20, 10, :bands => 3).copy
    image.set_type(GObject::GSTR_TYPE, "exif-ifd0-ImageDescription", "Somewhere secret")
    image.set_type(GObject::GINT_TYPE, "orientation", 6)
    data = image.write_to_buffer(".jpg")
    assert_includes Vips::Image.new_from_buffer(data, "").get_fields, "exif-data"

    user = create(:user)
    user.avatar.attach(:io => StringIO.new(data), :filename => "IMG_1234.jpg")

    stored = Vips::Image.new_from_buffer(user.avatar.blob.download, "")
    assert_empty stored.get_fields.grep(/exif|xmp|iptc|icc|orientation/)
    assert_equal [10, 20], [stored.width, stored.height], "should be rotated upright before orientation is stripped"
    assert_equal "image/jpeg", user.avatar.content_type
    assert_equal "avatar.jpg", user.avatar.filename.to_s
    assert_equal 1, ActiveStorage::Blob.count, "should not store the original image"
  end

  def test_avatar_normalised_colour_profile
    srgb_green = Vips::Image.black(10, 10).new_from_image([0, 128, 0])
    # Converting to Display P3 changes the pixel values, and embeds the P3 profile
    p3_green = srgb_green.icc_transform("p3", :input_profile => "srgb")
    data = p3_green.write_to_buffer(".png")
    loaded = Vips::Image.new_from_buffer(data, "")
    assert_includes loaded.get_fields, "icc-profile-data"
    [55, 126, 34].zip(loaded.getpoint(0, 0)).each do |expected, actual|
      assert_in_delta expected, actual, 2, "should be stored as P3 values"
    end

    user = create(:user)
    user.avatar.attach(:io => StringIO.new(data), :filename => "avatar.png")

    stored = Vips::Image.new_from_buffer(user.avatar.blob.download, "")
    assert_not_includes stored.get_fields, "icc-profile-data"
    [0, 128, 0].zip(stored.getpoint(0, 0)).each do |expected, actual|
      assert_in_delta expected, actual, 2, "should be converted back to sRGB values"
    end
  end

  def test_avatar_normalised_size
    data = Vips::Image.black(1000, 600).write_to_buffer(".png")

    user = create(:user)
    user.avatar.attach(:io => StringIO.new(data), :filename => "avatar.png")

    stored = Vips::Image.new_from_buffer(user.avatar.blob.download, "")
    assert_equal [512, 307], [stored.width, stored.height]
    assert_equal "image/png", user.avatar.content_type
  end

  def test_avatar_normalised_small_image_not_enlarged
    data = Vips::Image.black(30, 40).write_to_buffer(".png")

    user = create(:user)
    user.avatar.attach(:io => StringIO.new(data), :filename => "avatar.png")

    stored = Vips::Image.new_from_buffer(user.avatar.blob.download, "")
    assert_equal [30, 40], [stored.width, stored.height]
  end

  def test_avatar_normalised_first_frame_only
    # libvips represents an animation as its frames stacked vertically, so tell
    # the saver how tall each frame is
    black = Vips::Image.black(10, 10)
    white = black.new_from_image(255)
    data = black.join(white, :vertical).write_to_buffer(".gif", :page_height => 10)
    assert_equal 2, Vips::Image.new_from_buffer(data, "").get("n-pages")

    user = create(:user)
    user.avatar.attach(:io => StringIO.new(data), :filename => "avatar.gif")

    stored = Vips::Image.new_from_buffer(user.avatar.blob.download, "")
    assert_equal 1, stored.get("n-pages"), "should only store one frame"
    assert_equal [10, 10], [stored.width, stored.height]
    assert_equal [0, 0, 0, 255], stored.getpoint(0, 0), "should be the first frame (opaque black)"
    assert_equal "image/gif", user.avatar.content_type
  end

  def test_avatar_normalised_non_web_type_converted_to_png
    data = Vips::Image.black(10, 10).write_to_buffer(".tif")

    user = create(:user)
    user.avatar.attach(:io => StringIO.new(data), :filename => "avatar.tif")

    assert_equal "image/png", user.avatar.content_type
    assert_equal "avatar.png", user.avatar.filename.to_s
    assert_equal "image/png", Marcel::MimeType.for(StringIO.new(user.avatar.blob.download)), "should store PNG data"
  end

  def test_avatar_normalisation_failure
    data = Vips::Image.black(10, 10).write_to_buffer(".png")

    user = create(:user)

    Vips::Image.stub(:new_from_buffer, ->(*) { raise Vips::Error, "decode failed" }) do
      user.avatar = { :io => StringIO.new(data), :filename => "avatar.png" }
      assert_not user.save
    end

    assert_includes user.errors.details[:avatar].pluck(:error), :file_not_processable
    assert_not_predicate user.reload.avatar, :attached?
    assert_equal 0, ActiveStorage::Blob.count
  end

  def test_avatar_unsupported_attachable
    data = Vips::Image.black(10, 10).write_to_buffer(".png")
    blob = ActiveStorage::Blob.create_and_upload!(:io => StringIO.new(data), :filename => "avatar.png")
    user = create(:user)

    assert_raises(ArgumentError) { user.avatar.attach(blob) }
    assert_not_predicate user.reload.avatar, :attached?
  end

  def test_soft_destroy
    user = create(:user, :with_home_location, :description => "foo")
    user.soft_destroy
    assert_equal "user_#{user.id}", user.display_name
    assert_predicate user.description, :blank?
    assert_nil user.home_lat
    assert_nil user.home_lon
    assert_not_predicate user.avatar, :attached?
    assert_equal "deleted", user.status
    assert_not_predicate user, :visible?
    assert_not_predicate user, :active?
  end

  def test_soft_destroy_closes_issues
    user = create(:user)
    issue = create(:issue, :reportable => user)
    user.soft_destroy
    assert_equal "deleted", user.status
    assert_equal "resolved", issue.reload.status
  end

  def test_soft_destroy_closes_notes_without_visible_comments
    user = create(:user)
    other_user = create(:user)
    deleted_user = create(:user, :deleted)

    note_without_other_comments = create(:note_with_comments, :author => user)
    note_with_hidden_comment = create(:note_with_comments, :author => user)
    create(:note_comment, :note => note_with_hidden_comment, :author => other_user, :visible => false)
    note_with_deleted_comment = create(:note_with_comments, :author => user)
    create(:note_comment, :note => note_with_deleted_comment, :author => deleted_user)
    note_with_visible_comment = create(:note_with_comments, :author => user)
    create(:note_comment, :note => note_with_visible_comment, :author => other_user)
    note_with_anonymous_comment = create(:note_with_comments, :author => user)
    create(:note_comment, :note => note_with_anonymous_comment, :author => nil)

    user.soft_destroy

    assert_equal "deleted", user.status
    assert_equal "closed", note_without_other_comments.reload.status
    assert_equal "closed", note_with_hidden_comment.reload.status
    assert_equal "closed", note_with_deleted_comment.reload.status
    assert_equal "open", note_with_visible_comment.reload.status
    assert_equal "open", note_with_anonymous_comment.reload.status
  end

  def test_soft_destroy_revokes_oauth2_tokens
    user = create(:user)
    oauth_access_token = create(:oauth_access_token, :user => user)
    assert_equal 1, user.access_tokens.not_expired.count

    user.soft_destroy

    assert_equal 0, user.access_tokens.not_expired.count
    oauth_access_token.reload
    assert_predicate oauth_access_token, :revoked?
  end

  def test_deletion_allowed_when_no_changesets
    with_user_account_deletion_delay(10000) do
      user = create(:user)
      assert_predicate user, :deletion_allowed?
    end
  end

  def test_deletion_allowed_without_delay
    with_user_account_deletion_delay(nil) do
      user = create(:user)
      create(:changeset, :user => user)
      user.reload
      assert_predicate user, :deletion_allowed?
    end
  end

  def test_deletion_allowed_past_delay
    with_user_account_deletion_delay(10) do
      user = create(:user)
      create(:changeset, :user => user, :created_at => Time.now.utc - 12.hours, :closed_at => Time.now.utc - 10.hours)
      user.reload
      assert_predicate user, :deletion_allowed?
    end
  end

  def test_deletion_allowed_during_delay
    with_user_account_deletion_delay(10) do
      user = create(:user)
      create(:changeset, :user => user, :created_at => Time.now.utc - 11.hours, :closed_at => Time.now.utc - 9.hours)
      user.reload
      assert_not_predicate user, :deletion_allowed?
      assert_equal Time.now.utc + 1.hour, user.deletion_allowed_at
    end
  end

  def test_deletion_allowed_past_zero_delay
    with_user_account_deletion_delay(0) do
      user = create(:user)
      create(:changeset, :user => user, :created_at => Time.now.utc, :closed_at => Time.now.utc + 1.hour)
      travel 90.minutes do
        user.reload
        assert_predicate user, :deletion_allowed?
      end
    end
  end

  def test_deletion_allowed_during_zero_delay
    with_user_account_deletion_delay(0) do
      user = create(:user)
      create(:changeset, :user => user, :created_at => Time.now.utc, :closed_at => Time.now.utc + 1.hour)
      travel 30.minutes do
        user.reload
        assert_not_predicate user, :deletion_allowed?
        assert_equal Time.now.utc + 30.minutes, user.deletion_allowed_at
      end
    end
  end
end

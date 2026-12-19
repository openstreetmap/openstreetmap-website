# frozen_string_literal: true

module ApplicationHelper
  def rss_link_to(args = {})
    link_to tag.i(:class => "bi bi-rss-fill fs-6", :aria => { :hidden => "true" }), args
  end

  # Must be rendered before any module script or modulepreload,
  # otherwise Firefox ignores it.
  def importmap_tag
    imports = {
      "maplibre-gl" => asset_path("maplibre-gl/dist/maplibre-gl.mjs"),
      "@maplibre/maplibre-gl-leaflet" => asset_path("@maplibre/maplibre-gl-leaflet/dist/leaflet-maplibre-gl.mjs"),
      "leaflet" => javascript_path("leaflet_global"),
      "osm/maplibre" => javascript_path("maplibre/index")
    }
    tag.script(json_escape({ :imports => imports }.to_json).html_safe, :type => "importmap", :nonce => content_security_policy_nonce) # rubocop:disable Rails/OutputSafety
  end

  def dir
    if dir = params[:dir]
      dir == "rtl" ? "rtl" : "ltr"
    else
      I18n.t("html.dir")
    end
  end

  def friendly_date(date)
    tag.time(time_ago_in_words(date), :title => l(date, :format => :friendly), :datetime => date.xmlschema)
  end

  def friendly_date_ago(date)
    tag.time(time_ago_in_words(date, :scope => :"datetime.distance_in_words_ago"), :title => l(date, :format => :friendly), :datetime => date.xmlschema)
  end

  def body_class
    if content_for? :body_class
      content_for :body_class
    else
      controller_part = params[:controller].tr("/", "-")
      "#{controller_part} #{controller_part}-#{params[:action]}"
    end
  end

  def secondary_nav_items
    items = [
      [history_path, t("layouts.header.history"), { :class => ["geolink"] }],
      [export_path, t("layouts.header.export"), { :class => ["geolink"] }],
      [traces_path, t("layouts.header.gps_traces")],
      [diary_entries_path, t("layouts.header.user_diaries")],
      [communities_path, t("layouts.header.communities")],
      [copyright_path, t("layouts.header.copyright")],
      [help_path, t("layouts.header.help")],
      [Settings.donation_url, t("layouts.header.donate"), { :target => :new }],
      [about_path, t("layouts.header.about")]
    ]

    items.delete_at(2) if Settings.traces_disabled

    if Settings.status != "database_offline" && can?(:index, Issue)
      items.prepend([
                      issues_path(:status => "open"),
                      safe_join([t("layouts.header.issues"), open_issues_count], " ")
                    ])
    end

    items
  end

  def application_data
    data = {
      :locale => I18n.locale,
      :preferred_editor => preferred_editor,
      :preferred_languages => preferred_languages.expand.map(&:to_s)
    }

    if current_user
      data[:user] = current_user.id.to_json

      data[:user_home] = { :lat => current_user.home_lat, :lon => current_user.home_lon } if current_user.home_location?
    end

    data[:location] = session[:location] if session[:location]
    data[:oauth_token] = oauth_token.token if oauth_token

    data
  end

  # If the flash is a hash, then it will be a partial with a hash of locals, so we can call `render` on that
  # This allows us to render html into a flash message in a safe manner.
  def render_flash(flash)
    if flash.is_a?(Hash)
      render flash.deep_symbolize_keys
    else
      flash
    end
  rescue StandardError
    flash.inspect if Rails.env.development?
  end
end

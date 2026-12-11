# frozen_string_literal: true

require "test_helper"

class PolicyHeadersTest < ActionDispatch::IntegrationTest
  COOP_HEADER = "Cross-Origin-Opener-Policy"

  def test_cross_origin_opener_policy_on_page
    get root_path

    assert_response :success
    assert_equal "same-origin", response.headers[COOP_HEADER]
  end

  def test_cross_origin_opener_policy_on_redirect
    get "/preferences"

    assert_response :redirect
    assert_equal "same-origin", response.headers[COOP_HEADER]
  end

  def test_cross_origin_opener_policy_on_oauth2_authorization
    client = create(:oauth_application, :redirect_uri => "https://some.web.app.example.org/callback", :scopes => "read_prefs")

    session_for(create(:user))

    get oauth_authorization_path(:client_id => client.uid,
                                 :redirect_uri => client.redirect_uri,
                                 :response_type => "code",
                                 :scope => "read_prefs")

    assert_response :success
    assert_template "oauth2_authorizations/new"
    assert_equal "same-origin", response.headers[COOP_HEADER]
  end

  # A response which sets its own policy should not have it overwritten.
  def test_cross_origin_opener_policy_already_set
    app = ->(_env) { [200, { COOP_HEADER => "unsafe-none" }, []] }

    _, headers, = OpenStreetMap::Rack::PolicyHeaders.new(app).call({})

    assert_equal "unsafe-none", headers[COOP_HEADER]
  end
end

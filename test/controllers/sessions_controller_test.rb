# frozen_string_literal: true

require "test_helper"

class SessionsControllerTest < ActionDispatch::IntegrationTest
  ##
  # test all routes which lead to this controller
  def test_routes
    assert_routing(
      { :path => "/login", :method => :get },
      { :controller => "sessions", :action => "new" }
    )
    assert_routing(
      { :path => "/login", :method => :post },
      { :controller => "sessions", :action => "create" }
    )
    assert_recognizes(
      { :controller => "sessions", :action => "new", :format => "html" },
      { :path => "/login.html", :method => :get }
    )

    assert_routing(
      { :path => "/logout", :method => :get },
      { :controller => "sessions", :action => "destroy" }
    )
    assert_routing(
      { :path => "/logout", :method => :post },
      { :controller => "sessions", :action => "destroy" }
    )
    assert_recognizes(
      { :controller => "sessions", :action => "destroy", :format => "html" },
      { :path => "/logout.html", :method => :get }
    )
  end

  def test_login
    user = create(:user)

    get login_path
    assert_redirected_to login_path(:cookie_test => true)
    follow_redirect!
    assert_response :success
    assert_template "sessions/new"

    get login_path, :params => { :username => user.display_name, :password => "s3cr3t" }
    assert_response :success
    assert_template "sessions/new"

    post login_path, :params => { :username => user.display_name, :password => "s3cr3t" }
    assert_redirected_to root_path

    post login_path, :params => { :username => " #{user.display_name}", :password => "s3cr3t" }
    assert_redirected_to root_path

    post login_path, :params => { :username => "#{user.display_name} ", :password => "s3cr3t" }
    assert_redirected_to root_path
  end

  def test_login_auth_provider_labels
    get login_path
    follow_redirect!
    assert_response :success

    Auth.providers.each do |provider|
      label = I18n.t("application.auth_providers.#{provider}.title")
      assert_select "a[href=?][title=?]", auth_path(:provider => provider), label do
        assert_select "svg[aria-hidden='true']", :count => 1
        assert_select "svg title", :count => 0
      end
    end
  end

  def test_login_remembered
    user = create(:user)

    post login_path, :params => { :username => user.display_name, :password => "s3cr3t", :remember_me => "yes" }
    assert_redirected_to root_path

    assert_equal 28 * 86400, session[:_remember_for]
  end

  def test_login_not_remembered
    user = create(:user)

    post login_path, :params => { :username => user.display_name, :password => "s3cr3t", :remember_me => "0" }
    assert_redirected_to root_path

    assert_nil session[:_remember_for]
  end

  def test_login_pending_user
    user = create(:user, :pending)

    post login_path, :params => { :username => user.display_name, :password => "s3cr3t", :remember_me => "0" }
    assert_redirected_to :controller => "confirmations", :action => "confirm", :display_name => user.display_name
  end

  def test_login_suspended_user
    user = create(:user, :suspended)

    post login_path, :params => { :username => user.display_name, :password => "s3cr3t", :remember_me => "0" }
    assert_redirected_to login_path(:username => user.display_name, :remember_me => false)
    assert_equal({ :partial => "sessions/suspended_flash" }, flash[:error])
  end

  def test_login_invalid_user
    post login_path, :params => { :username => "nobody", :password => "noone", :remember_me => "0" }
    assert_redirected_to login_path(:username => "nobody", :remember_me => false)
    assert_equal(I18n.t("sessions.new.auth failure"), flash[:error])
  end

  def test_login_invalid_password
    user = create(:user)

    post login_path, :params => { :username => user.display_name, :password => "s2cr2t", :remember_me => "0" }
    assert_redirected_to login_path(:username => user.display_name, :remember_me => false)
    assert_equal(I18n.t("sessions.new.auth failure"), flash[:error])
  end

  def test_login_empty_password
    user = create(:user)

    post login_path, :params => { :username => user.display_name, :password => "", :remember_me => "0" }
    assert_redirected_to login_path(:username => user.display_name, :remember_me => false)
    assert_equal(I18n.t("sessions.new.auth failure"), flash[:error])
    assert_nil session[:user]
  end

  def test_login_missing_password
    user = create(:user)

    post login_path, :params => { :username => user.display_name, :remember_me => "0" }
    assert_redirected_to login_path(:username => user.display_name, :remember_me => false)
    assert_equal(I18n.t("sessions.new.auth failure"), flash[:error])
    assert_nil session[:user]
  end

  def test_login_empty_username
    post login_path, :params => { :username => "", :password => "s3cr3t", :remember_me => "0" }
    assert_redirected_to login_path(:username => "", :remember_me => false)
    assert_equal(I18n.t("sessions.new.auth failure"), flash[:error])
    assert_nil session[:user]
  end

  def test_login_missing_username
    post login_path, :params => { :password => "s3cr3t", :remember_me => "0" }
    assert_redirected_to login_path(:username => "", :remember_me => false)
    assert_equal(I18n.t("sessions.new.auth failure"), flash[:error])
    assert_nil session[:user]
  end

  def test_login_expired_password
    user = create(:user, :pass_crypt => "expired password")

    post login_path, :params => { :username => user.display_name, :password => "s3cr3t", :remember_me => "0" }
    assert_redirected_to user_forgot_password_path
    assert_equal(I18n.t("sessions.new.reset_to_login"), flash[:warning])
  end

  def test_logout_without_referer
    # From logged out
    post logout_path
    assert_redirected_to root_path

    # From logged in
    session_for(create(:user))
    post logout_path
    assert_redirected_to root_path
  end

  def test_logout_with_referer
    # From logged out
    post logout_path, :params => { :referer => "/test" }
    assert_redirected_to "/test"

    # From logged in
    session_for(create(:user))
    post logout_path, :params => { :referer => "/test" }
    assert_redirected_to "/test"
  end

  def test_logout_fallback_without_referer
    get logout_path
    assert_response :success
    assert_template "sessions/destroy"
    assert_select "input[name=referer]:not([value])"
  end

  def test_logout_fallback_with_referer
    get logout_path, :params => { :referer => "/test" }
    assert_response :success
    assert_template "sessions/destroy"
    assert_select "input[name=referer][value=?]", "/test"
  end
end

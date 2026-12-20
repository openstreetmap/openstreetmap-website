# frozen_string_literal: true

require "test_helper"

module Api
  class UsersControllerTest < ActionDispatch::IntegrationTest
    ##
    # test all routes which lead to this controller
    def test_routes
      assert_routing(
        { :path => "/api/0.6/user/1", :method => :get },
        { :controller => "api/users", :action => "show", :id => "1" }
      )
      assert_routing(
        { :path => "/api/0.6/user/1.json", :method => :get },
        { :controller => "api/users", :action => "show", :id => "1", :format => "json" }
      )
      assert_routing(
        { :path => "/api/0.6/user/details", :method => :get },
        { :controller => "api/users", :action => "details" }
      )
      assert_routing(
        { :path => "/api/0.6/user/details.json", :method => :get },
        { :controller => "api/users", :action => "details", :format => "json" }
      )
      assert_routing(
        { :path => "/api/0.6/users", :method => :get },
        { :controller => "api/users", :action => "index" }
      )
      assert_routing(
        { :path => "/api/0.6/users.json", :method => :get },
        { :controller => "api/users", :action => "index", :format => "json" }
      )
    end

    def test_show
      user = create(:user,
                    :description => "test",
                    :terms_agreed => Date.yesterday,
                    :home_lat => 12.1, :home_lon => 23.4,
                    :languages => ["en"]) do |user|
                      create(:social_link, :user => user, :url => "https://twitter.com/testuser")
                      create(:social_link, :user => user, :url => "https://github.com/testuser")
                    end
      trigger_changeset_comment_notification(:changeset_author => user)

      # check that a visible user is returned properly
      get api_user_path(:id => user.id)
      assert_response :success
      assert_equal "application/xml", response.media_type

      # check the data that is returned
      check_xml_details(user, false, false)

      # check that a suspended user is not returned
      get api_user_path(:id => create(:user, :suspended).id)
      assert_response :gone

      # check that a deleted user is not returned
      get api_user_path(:id => create(:user, :deleted).id)
      assert_response :gone

      # check that a non-existent user is not returned
      get api_user_path(:id => 0)
      assert_response :not_found

      # check that a visible user is returned properly in json
      get api_user_path(:id => user.id, :format => "json")
      assert_response :success
      assert_equal "application/json", response.media_type

      # parse the response
      js = ActiveSupport::JSON.decode(@response.body)
      assert_not_nil js

      # check the data that is returned
      check_json_details(js, user, false, false)
    end

    def test_show_oauth2
      user = create(:user,
                    :home_lat => 12.1, :home_lon => 23.4,
                    :languages => ["en"])
      trigger_changeset_comment_notification(:changeset_author => user)
      good_auth = bearer_authorization_header(user, :scopes => %w[read_prefs])
      bad_auth = bearer_authorization_header(user, :scopes => %w[])
      other_user = create(:user,
                          :home_lat => 12.1, :home_lon => 23.4,
                          :languages => ["en"])
      trigger_changeset_comment_notification(:changeset_author => other_user)

      # check that we can fetch our own details as XML with read_prefs
      get api_user_path(:id => user.id), :headers => good_auth
      assert_response :success
      assert_equal "application/xml", response.media_type

      # check the data that is returned
      check_xml_details(user, true, false)

      # check that we can fetch a different user's details as XML with read_prefs
      get api_user_path(:id => other_user.id), :headers => good_auth
      assert_response :success
      assert_equal "application/xml", response.media_type

      # check the data that is returned
      check_xml_details(other_user, false, false)

      # check that we can fetch our own details as XML without read_prefs
      get api_user_path(:id => user.id), :headers => bad_auth
      assert_response :success
      assert_equal "application/xml", response.media_type

      # check the data that is returned
      check_xml_details(user, false, false)

      # check that we can fetch our own details as JSON with read_prefs
      get api_user_path(:id => user.id, :format => "json"), :headers => good_auth
      assert_response :success
      assert_equal "application/json", response.media_type

      # parse the response
      js = ActiveSupport::JSON.decode(@response.body)
      assert_not_nil js

      # check the data that is returned
      check_json_details(js, user, true, false)

      # check that we can fetch a different user's details as JSON with read_prefs
      get api_user_path(:id => other_user.id, :format => "json"), :headers => good_auth
      assert_response :success
      assert_equal "application/json", response.media_type

      # parse the response
      js = ActiveSupport::JSON.decode(@response.body)
      assert_not_nil js

      # check the data that is returned
      check_json_details(js, other_user, false, false)

      # check that we can fetch our own details as JSON without read_prefs
      get api_user_path(:id => user.id, :format => "json"), :headers => bad_auth
      assert_response :success
      assert_equal "application/json", response.media_type

      # parse the response
      js = ActiveSupport::JSON.decode(@response.body)
      assert_not_nil js

      # check the data that is returned
      check_json_details(js, user, false, false)
    end

    def test_details
      user = create(:user,
                    :description => "test",
                    :terms_agreed => Date.yesterday,
                    :home_lat => 12.1, :home_lon => 23.4,
                    :languages => ["en"])
      create(:message, :read, :recipient => user)
      create(:message, :sender => user)
      trigger_changeset_comment_notification(:changeset_author => user)

      # check that nothing is returned when not logged in
      get api_user_details_path
      assert_response :unauthorized

      # check that we get a response when logged in
      auth_header = bearer_authorization_header user
      get api_user_details_path, :headers => auth_header
      assert_response :success
      assert_equal "application/xml", response.media_type

      # check the data that is returned
      check_xml_details(user, true, false)

      # check that data is returned properly in json
      auth_header = bearer_authorization_header user
      get api_user_details_path(:format => "json"), :headers => auth_header
      assert_response :success
      assert_equal "application/json", response.media_type

      # parse the response
      js = ActiveSupport::JSON.decode(@response.body)
      assert_not_nil js

      # check the data that is returned
      check_json_details(js, user, true, false)
    end

    # Check that trace counts reflect what each API client is allowed to see
    def test_show_trace_counts_by_viewer
      user = create(:user)
      other_user = create(:user)
      create(:trace, :without_validations, :visibility => "public", :user => user)
      create(:trace, :visibility => "identifiable", :user => user)
      create(:trace, :visibility => "trackable", :user => user)
      create(:trace, :without_validations, :visibility => "private", :user => user)
      create(:trace, :deleted, :without_validations, :visibility => "public", :user => user)

      # Anonymous clients only see public and identifiable traces, as XML and JSON
      get api_user_path(:id => user.id)
      assert_response :success
      assert_equal "application/xml", response.media_type
      assert_select "user[id='#{user.id}'] traces[count='2']", :count => 1

      get api_user_path(:id => user.id, :format => "json")
      assert_response :success
      assert_equal "application/json", response.media_type
      assert_equal 2, ActiveSupport::JSON.decode(response.body).dig("user", "traces", "count")

      # Another authenticated user gets the same count as an anonymous client
      get api_user_path(:id => user.id), :headers => bearer_authorization_header(other_user)
      assert_response :success
      assert_equal "application/xml", response.media_type
      assert_select "user[id='#{user.id}'] traces[count='2']", :count => 1

      # The owner sees all of their non-deleted traces, as XML and JSON
      get api_user_path(:id => user.id), :headers => bearer_authorization_header(user)
      assert_response :success
      assert_equal "application/xml", response.media_type
      assert_select "user[id='#{user.id}'] traces[count='4']", :count => 1

      get api_user_path(:id => user.id, :format => "json"), :headers => bearer_authorization_header(user)
      assert_response :success
      assert_equal "application/json", response.media_type
      assert_equal 4, ActiveSupport::JSON.decode(response.body).dig("user", "traces", "count")
    end

    # Check that the details endpoint counts the authenticated user's own traces
    def test_details_trace_count
      user = create(:user)
      create(:trace, :without_validations, :visibility => "public", :user => user)
      create(:trace, :without_validations, :visibility => "private", :user => user)
      create(:trace, :deleted, :without_validations, :visibility => "public", :user => user)

      auth_header = bearer_authorization_header user

      get api_user_details_path, :headers => auth_header
      assert_response :success
      assert_equal "application/xml", response.media_type
      assert_select "user[id='#{user.id}'] traces[count='2']", :count => 1

      get api_user_details_path(:format => "json"), :headers => auth_header
      assert_response :success
      assert_equal "application/json", response.media_type
      assert_equal 2, ActiveSupport::JSON.decode(response.body).dig("user", "traces", "count")
    end

    ##
    # an unexpected error while authenticating should be raised as it
    # is, and not hidden by an error about authorization not being checked
    def test_details_unexpected_error
      auth_header = bearer_authorization_header

      User.stub(:find, ->(*) { raise ActiveRecord::ConnectionNotEstablished, "database unavailable" }) do
        assert_raises ActiveRecord::ConnectionNotEstablished do
          get api_user_details_path, :headers => auth_header
        end
      end
    end

    def test_details_oauth2
      user = create(:user,
                    :home_lat => 12.1, :home_lon => 23.4,
                    :languages => ["en"])
      trigger_changeset_comment_notification(:changeset_author => user)
      good_auth = bearer_authorization_header(user, :scopes => %w[read_prefs])
      bad_auth = bearer_authorization_header(user, :scopes => %w[])
      email_auth = bearer_authorization_header(user, :scopes => %w[read_prefs read_email])

      # check that we can't fetch details as XML without read_prefs
      get api_user_details_path, :headers => bad_auth
      assert_response :forbidden

      # check that we can fetch details as XML without read_email
      get api_user_details_path, :headers => good_auth
      assert_response :success
      assert_equal "application/xml", response.media_type

      # check the data that is returned
      check_xml_details(user, true, false)

      # check that we can fetch details as XML with read_email
      get api_user_details_path, :headers => email_auth
      assert_response :success
      assert_equal "application/xml", response.media_type

      # check the data that is returned
      check_xml_details(user, true, true)

      # check that we can't fetch details as JSON without read_prefs
      get api_user_details_path(:format => "json"), :headers => bad_auth
      assert_response :forbidden

      # check that we can fetch details as JSON without read_email
      get api_user_details_path(:format => "json"), :headers => good_auth
      assert_response :success
      assert_equal "application/json", response.media_type

      # parse the response
      js = ActiveSupport::JSON.decode(@response.body)
      assert_not_nil js

      # check the data that is returned
      check_json_details(js, user, true, false)

      # check that we can fetch details as JSON with read_email
      get api_user_details_path(:format => "json"), :headers => email_auth
      assert_response :success
      assert_equal "application/json", response.media_type

      # parse the response
      js = ActiveSupport::JSON.decode(@response.body)
      assert_not_nil js

      # check the data that is returned
      check_json_details(js, user, true, true)
    end

    def test_index
      user1 = create(:user, :description => "test1", :terms_agreed => Date.yesterday)
      user2 = create(:user, :description => "test2", :terms_agreed => Date.yesterday)
      user3 = create(:user, :description => "test3", :terms_agreed => Date.yesterday)
      [user1, user2, user3].each do |user|
        trigger_changeset_comment_notification(:changeset_author => user)
      end

      get api_users_path, :params => { :users => user1.id }
      assert_response :success
      assert_equal "application/xml", response.media_type
      assert_select "user", :count => 1 do
        check_xml_details(user1, false, false)
        assert_select "user[id='#{user2.id}']", :count => 0
        assert_select "user[id='#{user3.id}']", :count => 0
      end

      get api_users_path, :params => { :users => user2.id }
      assert_response :success
      assert_equal "application/xml", response.media_type
      assert_select "user", :count => 1 do
        assert_select "user[id='#{user1.id}']", :count => 0
        check_xml_details(user2, false, false)
        assert_select "user[id='#{user3.id}']", :count => 0
      end

      get api_users_path, :params => { :users => "#{user1.id},#{user3.id}" }
      assert_response :success
      assert_equal "application/xml", response.media_type
      assert_select "user", :count => 2 do
        check_xml_details(user1, false, false)
        assert_select "user[id='#{user2.id}']", :count => 0
        check_xml_details(user3, false, false)
      end

      get api_users_path, :params => { :users => user1.id, :format => "json" }
      assert_response :success
      assert_equal "application/json", response.media_type
      js = ActiveSupport::JSON.decode(@response.body)
      assert_not_nil js
      assert_equal 1, js["users"].count
      check_json_details(js["users"][0], user1, false, false)

      get api_users_path, :params => { :users => user2.id, :format => "json" }
      assert_response :success
      assert_equal "application/json", response.media_type
      js = ActiveSupport::JSON.decode(@response.body)
      assert_not_nil js
      assert_equal 1, js["users"].count
      check_json_details(js["users"][0], user2, false, false)

      get api_users_path, :params => { :users => "#{user1.id},#{user3.id}", :format => "json" }
      assert_response :success
      assert_equal "application/json", response.media_type
      js = ActiveSupport::JSON.decode(@response.body)
      assert_not_nil js
      assert_equal 2, js["users"].count
      check_json_details(js["users"][0], user1, false, false)
      check_json_details(js["users"][1], user3, false, false)

      get api_users_path, :params => { :users => create(:user, :suspended).id }
      assert_response :success
      assert_equal "application/xml", response.media_type
      assert_select "user", :count => 0

      get api_users_path, :params => { :users => create(:user, :deleted).id }
      assert_response :success
      assert_equal "application/xml", response.media_type
      assert_select "user", :count => 0

      get api_users_path, :params => { :users => 0 }
      assert_response :success
      assert_equal "application/xml", response.media_type
      assert_select "user", :count => 0
    end

    def test_index_oauth2
      user1 = create(:user, :description => "test1", :terms_agreed => Date.yesterday)
      user2 = create(:user, :description => "test2", :terms_agreed => Date.yesterday)
      user3 = create(:user, :description => "test3", :terms_agreed => Date.yesterday)
      [user1, user2, user3].each do |user|
        trigger_changeset_comment_notification(:changeset_author => user)
      end
      good_auth = bearer_authorization_header(user1, :scopes => %w[read_prefs])
      bad_auth = bearer_authorization_header(user1, :scopes => %w[])

      get api_users_path, :params => { :users => user1.id }, :headers => good_auth
      assert_response :success
      assert_equal "application/xml", response.media_type
      assert_select "user", :count => 1 do
        check_xml_details(user1, true, false)
        assert_select "user[id='#{user2.id}']", :count => 0
        assert_select "user[id='#{user3.id}']", :count => 0
      end

      get api_users_path, :params => { :users => user2.id }, :headers => good_auth
      assert_response :success
      assert_equal "application/xml", response.media_type
      assert_select "user", :count => 1 do
        assert_select "user[id='#{user1.id}']", :count => 0
        check_xml_details(user2, false, false)
        assert_select "user[id='#{user3.id}']", :count => 0
      end

      get api_users_path, :params => { :users => "#{user1.id},#{user3.id}" }, :headers => good_auth
      assert_response :success
      assert_equal "application/xml", response.media_type
      assert_select "user", :count => 2 do
        check_xml_details(user1, true, false)
        assert_select "user[id='#{user2.id}']", :count => 0
        check_xml_details(user3, false, false)
      end

      get api_users_path, :params => { :users => "#{user1.id},#{user3.id}" }, :headers => bad_auth
      assert_response :success
      assert_equal "application/xml", response.media_type
      assert_select "user", :count => 2 do
        check_xml_details(user1, false, false)
        assert_select "user[id='#{user2.id}']", :count => 0
        check_xml_details(user3, false, false)
      end

      get api_users_path, :params => { :users => user1.id, :format => "json" }, :headers => good_auth
      assert_response :success
      assert_equal "application/json", response.media_type
      js = ActiveSupport::JSON.decode(@response.body)
      assert_not_nil js
      assert_equal 1, js["users"].count
      check_json_details(js["users"][0], user1, true, false)

      get api_users_path, :params => { :users => user2.id, :format => "json" }, :headers => good_auth
      assert_response :success
      assert_equal "application/json", response.media_type
      js = ActiveSupport::JSON.decode(@response.body)
      assert_not_nil js
      assert_equal 1, js["users"].count
      check_json_details(js["users"][0], user2, false, false)

      get api_users_path, :params => { :users => "#{user1.id},#{user3.id}", :format => "json" }, :headers => good_auth
      assert_response :success
      assert_equal "application/json", response.media_type
      js = ActiveSupport::JSON.decode(@response.body)
      assert_not_nil js
      assert_equal 2, js["users"].count
      check_json_details(js["users"][0], user1, true, false)
      check_json_details(js["users"][1], user3, false, false)

      get api_users_path, :params => { :users => "#{user1.id},#{user3.id}", :format => "json" }, :headers => bad_auth
      assert_response :success
      assert_equal "application/json", response.media_type
      js = ActiveSupport::JSON.decode(@response.body)
      assert_not_nil js
      assert_equal 2, js["users"].count
      check_json_details(js["users"][0], user1, false, false)
      check_json_details(js["users"][1], user3, false, false)

      get api_users_path, :params => { :users => create(:user, :suspended).id }, :headers => good_auth
      assert_response :success
      assert_equal "application/xml", response.media_type
      assert_select "user", :count => 0

      get api_users_path, :params => { :users => create(:user, :deleted).id }, :headers => good_auth
      assert_response :success
      assert_equal "application/xml", response.media_type
      assert_select "user", :count => 0

      get api_users_path, :params => { :users => 0 }, :headers => good_auth
      assert_response :success
      assert_equal "application/xml", response.media_type
      assert_select "user", :count => 0
    end

    private

    def check_xml_details(user, include_private, include_email)
      assert_select "user[id='#{user.id}']", :count => 1 do
        assert_select "description", :count => 1, :text => user.description
        assert_select "company", :count => 1, :text => user.company if user.company
        check_xml_details_social_links(user)
        check_xml_details_contributor_terms(user, include_private)
        assert_select "img", :count => 0
        check_xml_details_roles
        check_xml_details_changesets
        check_xml_details_traces
        check_xml_details_blocks
        check_xml_details_home(user, include_private)
        check_xml_details_languages(user, include_private)
        check_xml_details_messages(user, include_private)
        check_xml_details_notifications(include_private)
        check_xml_details_email(user, include_email)
      end
    end

    def check_xml_details_social_links(user)
      if user.social_links.present?
        assert_select "social-links link", :count => user.social_links.count do
          user.social_links.each do |link|
            details = link.parsed
            assert_select "link[platform='#{details[:platform]}']", :count => 1, :text => details[:url]
          end
        end
      else
        assert_select "social-links link", :count => 0
      end
    end

    def check_xml_details_contributor_terms(user, include_private)
      assert_select "contributor-terms", :count => 1 do
        if user.terms_agreed.present?
          assert_select "[agreed='true']", :count => 1
        else
          assert_select "[agreed='false']", :count => 1
        end

        if include_private
          assert_select "[pd='false']", :count => 1
        else
          assert_select "[pd]", :count => 0
        end
      end
    end

    def check_xml_details_roles
      assert_select "roles", :count => 1 do
        assert_select "role", :count => 0
      end
    end

    def check_xml_details_changesets
      assert_select "changesets", :count => 1 do
        assert_select "[count='1']", :count => 1
      end
    end

    def check_xml_details_traces
      assert_select "traces", :count => 1 do
        assert_select "[count='0']", :count => 1
      end
    end

    def check_xml_details_blocks
      assert_select "blocks", :count => 1 do
        assert_select "received", :count => 1 do
          assert_select "[count='0'][active='0']", :count => 1
        end

        assert_select "issued", :count => 0
      end
    end

    def check_xml_details_home(user, include_private)
      if include_private && user.home_lat.present? && user.home_lon.present?
        assert_select "home", :count => 1 do
          assert_select "[lat='12.1'][lon='23.4'][zoom='3']", :count => 1
        end
      else
        assert_select "home", :count => 0
      end
    end

    def check_xml_details_languages(user, include_private)
      if include_private
        assert_select "languages", :count => 1 do
          assert_select "lang", :count => user.languages.count

          user.languages.each do |language|
            assert_select "lang", :count => 1, :text => language
          end
        end
      else
        assert_select "languages", :count => 0
      end
    end

    def check_xml_details_messages(user, include_private)
      if include_private
        assert_select "messages", :count => 1 do
          assert_select "received", :count => 1 do
            assert_select "[count='#{user.messages.count}'][unread='0']", :count => 1
          end

          assert_select "sent", :count => 1 do
            assert_select "[count='#{user.sent_messages.count}']", :count => 1
          end
        end
      else
        assert_select "messages", :count => 0
      end
    end

    def check_xml_details_notifications(include_private)
      if include_private
        assert_select "notifications > @unread", "1"
      else
        assert_select "notifications", :count => 0
      end
    end

    def check_xml_details_email(user, include_email)
      if include_email
        assert_select "email", :count => 1, :text => user.email
      else
        assert_select "email", :count => 0
      end
    end

    def check_json_details(js, user, include_private, include_email)
      assert_equal user.id, js["user"]["id"]
      assert_equal user.description, js["user"]["description"]

      check_json_details_company(js, user)
      check_json_details_social_links(js, user)
      check_json_details_contributor_terms(js, include_private)

      assert_nil js["user"]["img"]
      assert_empty js["user"]["roles"]
      assert_equal 1, js["user"]["changesets"]["count"]
      assert_equal 0, js["user"]["traces"]["count"]
      assert_equal 0, js["user"]["blocks"]["received"]["count"]
      assert_equal 0, js["user"]["blocks"]["received"]["active"]
      assert_nil js["user"]["blocks"]["issued"]

      check_json_details_home(js, user, include_private)
      check_json_details_languages(js, user, include_private)
      check_json_details_messages(js, user, include_private)
      check_json_details_notifications(js, include_private)
      check_json_details_email(js, user, include_email)
    end

    def check_json_details_company(js, user)
      if user.company
        assert_equal user.company, js["user"]["company"]
      else
        assert_nil js["user"]["company"]
      end
    end

    def check_json_details_social_links(js, user)
      if user.social_links.present?
        ordered_js_links = js.dig("user", "social_links").sort_by { |link| link["url"] }
        ordered_user_links = user.social_links.sort_by(&:url).map(&:parsed)

        assert_equal ordered_user_links.count, ordered_js_links.count

        ordered_user_links.zip(ordered_js_links).each do |user_link, js_link|
          assert_equal user_link[:url], js_link["url"]
          assert_equal user_link[:platform], js_link["platform"]
        end
      else
        assert_empty js["user"]["social_links"]
      end
    end

    def check_json_details_contributor_terms(js, include_private)
      assert_operator js["user"]["contributor_terms"], :[], "agreed"

      if include_private
        assert_not js["user"]["contributor_terms"]["pd"]
      else
        assert_nil js["user"]["contributor_terms"]["pd"]
      end
    end

    def check_json_details_home(js, user, include_private)
      if include_private && user.home_lat.present? && user.home_lon.present?
        assert_in_delta 12.1, js["user"]["home"]["lat"]
        assert_in_delta 23.4, js["user"]["home"]["lon"]
        assert_equal 3, js["user"]["home"]["zoom"]
      else
        assert_nil js["user"]["home"]
      end
    end

    def check_json_details_languages(js, user, include_private)
      if include_private && user.languages.present?
        assert_equal user.languages, js["user"]["languages"]
      else
        assert_nil js["user"]["languages"]
      end
    end

    def check_json_details_messages(js, user, include_private)
      if include_private
        assert_equal user.messages.count, js["user"]["messages"]["received"]["count"]
        assert_equal 0, js["user"]["messages"]["received"]["unread"]
        assert_equal user.sent_messages.count, js["user"]["messages"]["sent"]["count"]
      else
        assert_nil js["user"]["messages"]
      end
    end

    def check_json_details_notifications(js, include_private)
      if include_private
        assert_equal 1, js["user"]["notifications"]["unread"]
      else
        assert_nil js["user"]["notifications"]
      end
    end

    def check_json_details_email(js, user, include_email)
      if include_email
        assert_equal user.email, js["user"]["email"]
      else
        assert_nil js["user"]["email"]
      end
    end
  end
end

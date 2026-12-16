# frozen_string_literal: true

require "test_helper"

class NodesControllerTest < ActionDispatch::IntegrationTest
  ##
  # test all routes which lead to this controller
  def test_routes
    assert_routing(
      { :path => "/node/1", :method => :get },
      { :controller => "nodes", :action => "show", :id => "1" }
    )
  end

  def test_show
    node = create(:node)
    sidebar_browse_check :node_path, node.id, "elements/show"
    assert_dom "a .changeset_num_comments", :count => 0
  end

  def test_show_links_the_changeset_comment_count
    node = create(:node)
    create(:changeset_comment, :changeset => node.changeset)

    get node_path(node)

    assert_dom "a[href='#{changeset_path(node.changeset)}'] .changeset_num_comments", :text => "1"
  end

  def test_show_timeout
    node = create(:node)
    with_settings(:web_timeout => -1) do
      get node_path(node)
    end
    assert_response :error
    assert_template :layout => "map"
    assert_dom "h2", "Timeout Error"
    assert_dom "p", /#{Regexp.quote("the node with the id #{node.id}")}/
  end
end

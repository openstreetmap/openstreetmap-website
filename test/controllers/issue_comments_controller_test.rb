# frozen_string_literal: true

require "test_helper"

class IssueCommentsControllerTest < ActionDispatch::IntegrationTest
  def test_comment_by_normal_user
    issue = create(:issue)

    # Login as normal user
    session_for(create(:user))

    post issue_comments_path(:issue_id => issue)
    assert_response :forbidden
    assert_equal 0, issue.comments.length
  end

  def test_comment
    issue = create(:issue)

    # Login as administrator
    session_for(create(:administrator_user))

    post issue_comments_path(:issue_id => issue, :issue_comment => { :body => "test comment" })
    assert_redirected_to issue
    assert_equal 1, issue.comments.length
  end

  def test_comment_and_reassign_administrator_issue_as_moderator
    issue = create(:issue, :assigned_role => "administrator")

    # Login as moderator
    session_for(create(:moderator_user))

    post issue_comments_path(:issue_id => issue, :issue_comment => { :body => "test comment" }, :reassign => "1")
    assert_response :not_found
    assert_equal "administrator", issue.reload.assigned_role
    assert_equal 0, issue.comments.length
  end

  def test_comment_and_reassign_moderator_issue_as_administrator
    issue = create(:issue, :assigned_role => "moderator")

    # Login as administrator
    session_for(create(:administrator_user))

    post issue_comments_path(:issue_id => issue, :issue_comment => { :body => "test comment" }, :reassign => "1")
    assert_response :not_found
    assert_equal "moderator", issue.reload.assigned_role
    assert_equal 0, issue.comments.length
  end
end

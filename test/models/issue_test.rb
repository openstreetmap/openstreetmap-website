# frozen_string_literal: true

require "test_helper"

class IssueTest < ActiveSupport::TestCase
  def test_assigned_role
    issue = create(:issue)

    assert_predicate issue, :valid?
    issue.assigned_role = "bogus"
    assert_not_predicate issue, :valid?
  end

  def test_reported_user
    user = create(:user)
    note = create(:note, :author => create(:user))
    anonymous_note = create(:note, :author => nil)
    diary_entry = create(:diary_entry)
    diary_comment = create(:diary_comment, :diary_entry => diary_entry)

    issue = build(:issue, :reportable => user, :assigned_role => "administrator")
    issue.save!
    assert_equal issue.reported_user, user

    issue = build(:issue, :reportable => note, :assigned_role => "administrator")
    issue.save!
    assert_equal issue.reported_user, note.author

    issue = build(:issue, :reportable => anonymous_note, :assigned_role => "administrator")
    issue.save!
    assert_nil issue.reported_user

    issue = build(:issue, :reportable => diary_entry, :assigned_role => "administrator")
    issue.save!
    assert_equal issue.reported_user, diary_entry.user

    issue = build(:issue, :reportable => diary_comment, :assigned_role => "administrator")
    issue.save!
    assert_equal issue.reported_user, diary_comment.user
  end

  def test_reports_are_read_after_ignoring
    user = create(:user)
    issue = create(:issue, :reportable => user)
    old_report = create(:report, :issue => issue, :updated_at => 1.day.ago)

    issue.ignore
    issue.save!
    new_report = create(:report, :issue => issue)
    issue.reopen
    issue.save!

    assert_equal [old_report], issue.read_reports
    assert_equal [new_report], issue.unread_reports
    assert_equal 1, user.active_reports
  end
end

# frozen_string_literal: true

require "test_helper"

class EmailMethodsTest < ActiveSupport::TestCase
  include EmailMethods

  test "#canonical_email removes any +segment from the local part" do
    assert_equal "jdoe@example.com", canonical_email("jdoe+alternative@example.com")
    assert_equal "jdoe@example.com", canonical_email("jdoe+@example.com")
    assert_equal "jdoe@example.com", canonical_email("jdoe@example.com")
  end

  test "#canonical_email removes any dots from the local part of known dot-ignorers" do
    assert_equal "j.doe@example.com", canonical_email("j.doe@example.com")
    assert_equal "jdoe.@example.com", canonical_email("jdoe.@example.com")

    assert_equal "jdoe@gmail.com", canonical_email("j.doe@gmail.com")
    assert_equal "jdoe@gmail.com", canonical_email("j.d.o.e@gmail.com")
    assert_equal "jdoe@gmail.com", canonical_email("jdoe.@gmail.com")

    assert_equal "jdoe@googlemail.com", canonical_email("j.doe@googlemail.com")
    assert_equal "jdoe@googlemail.com", canonical_email("j.d.o.e@googlemail.com")
    assert_equal "jdoe@googlemail.com", canonical_email("jdoe.@googlemail.com")
  end
end

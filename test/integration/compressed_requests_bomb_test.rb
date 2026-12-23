# frozen_string_literal: true

require "test_helper"

# Regression tests for the decompressed-body size limit in
# OpenStreetMap::CompressedRequests. A small compressed request must not be
# able to make us buffer an unbounded amount of data in memory.
class CompressedRequestsBombTest < ActionDispatch::IntegrationTest
  def test_gzip_bomb_is_rejected_before_it_is_fully_buffered
    # A few hundred KB on the wire that expands past the limit once inflated.
    compressed = gzip("0" * (OpenStreetMap::CompressedRequests::MAX_DECOMPRESSED_SIZE + 1))
    assert_operator compressed.bytesize, :<, 1.megabyte

    # No credentials: the middleware runs before authentication, so an
    # anonymous request must already be refused here.
    post "/api/0.6/changeset/create",
         :params => compressed,
         :headers => { "Content-Type" => "application/xml",
                       "Content-Encoding" => "gzip" }

    assert_response :content_too_large
  end

  def test_normal_gzip_request_still_works
    user = create(:user)
    changeset = create(:changeset, :user => user)
    node = create(:node)
    create(:node_tag, :node => node)

    diff = "<osmChange><modify>" \
           "<node id='#{node.id}' lon='0' lat='0' changeset='#{changeset.id}' version='1'/>" \
           "</modify></osmChange>"

    post "/api/0.6/changeset/#{changeset.id}/upload",
         :params => gzip(diff),
         :headers => bearer_authorization_header(user).merge(
           "Content-Type" => "application/xml",
           "Content-Encoding" => "gzip"
         )

    assert_response :success
    assert_equal 0, Node.find(node.id).tags.size
  end

  private

  def gzip(string)
    io = StringIO.new
    writer = Zlib::GzipWriter.new(io)
    writer.write(string)
    writer.close
    io.string
  end
end

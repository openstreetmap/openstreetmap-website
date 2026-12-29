# frozen_string_literal: true

exit(0) if Node.exists?(:latitude => 0, :longitude => 0)

changeset_xml = <<~XML
  <osm>
    <changeset>
      <tag k="comment" v="Add Null Island"/>
    </changeset>
  </osm>
XML

changeset = Changeset.from_xml(changeset_xml, :create => true)
user = User.find_or_create_by!(:email => "localdev@example.org") do |u|
  u.display_name = "localdev"
  u.pass_crypt = SecureRandom.base58(16)
end
changeset.user = user
changeset.save_with_tags!

diff_xml = <<~XML
  <osmChange>
    <create>
      <node id="-1" changeset="#{changeset.id}" version="0" lat="0" lon="0">
        <tag k="name" v="Null Island"/>
      </node>
    </create>
  </osmChange>
XML

result = DiffReader.new(diff_xml, changeset).commit
node_match = result.match(/<node .*new_id="(\d+)"/)
node_id = node_match[1]

puts "Created Null Island as node #{node_id}, in changeset #{changeset.id}"

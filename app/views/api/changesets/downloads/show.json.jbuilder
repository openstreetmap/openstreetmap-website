# frozen_string_literal: true

json.partial! "api/root_attributes"

json.osmChange(
  @elements.map { |elt| JSON.parse(render(:partial => "api/#{elt.to_partial_path}", :object => elt)) }
)

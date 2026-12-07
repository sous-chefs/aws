# frozen_string_literal: true

provides :aws_lambda_alias
unified_mode true

use '_partial/_aws_common'

include AwsCookbook::Ec2

property :alias_name, String, name_property: true
property :function_name, String, required: true
property :function_version, String, required: [:create], regex: /\A[1-9][0-9]*\z/

action :create do
  current = current_alias
  if current.nil?
    converge_by("create Lambda alias #{new_resource.alias_name}") do
      lambda_client.create_alias(**alias_options, function_version: new_resource.function_version)
    end
  elsif current.function_version != new_resource.function_version || !current.routing_config&.additional_version_weights.to_h.empty?
    converge_by("update Lambda alias #{new_resource.alias_name}") do
      routing = { additional_version_weights: {} }
      lambda_client.update_alias(**alias_options, function_version: new_resource.function_version, revision_id: current.revision_id, routing_config: routing)
    end
  end
end

action :delete do
  if current_alias
    converge_by("delete Lambda alias #{new_resource.alias_name}") do
      lambda_client.delete_alias(**alias_options)
    end
  end
end

action_class do
  include AwsCookbook::Lambda

  def alias_options
    { function_name: new_resource.function_name, name: new_resource.alias_name }
  end

  def current_alias
    lambda_client.get_alias(**alias_options)
  rescue Aws::Lambda::Errors::ResourceNotFoundException
    nil
  end
end

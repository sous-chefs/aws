# frozen_string_literal: true

provides :aws_lambda_layer
unified_mode true

use '_partial/_aws_common'

include AwsCookbook::Ec2

property :layer_name, String, name_property: true
property :zip_path, String, required: [:publish]
property :compatible_runtimes, Array, default: []
property :version_number, Integer, required: [:delete]
property :return_key, String

default_action :publish

action :publish do
  bytes, digest = lambda_zip
  options = { layer_name: new_resource.layer_name }
  current = lambda_client.list_layer_versions(**options).lazy.flat_map(&:layer_versions).find do |version|
    next false unless Array(version.compatible_runtimes).sort == new_resource.compatible_runtimes.sort

    lambda_client.get_layer_version(**options, version_number: version.version).content.code_sha_256 == digest
  end

  unless current
    converge_by("publish Lambda layer #{new_resource.layer_name}") do
      current = lambda_client.publish_layer_version(**options, content: { zip_file: bytes }, compatible_runtimes: new_resource.compatible_runtimes)
    end
  end
  node.run_state[new_resource.return_key] = current.layer_version_arn if new_resource.return_key && current
end

action :delete do
  options = { layer_name: new_resource.layer_name, version_number: new_resource.version_number }
  if layer_version_exists?(options)
    converge_by("delete Lambda layer #{new_resource.layer_name} version #{new_resource.version_number}") do
      lambda_client.delete_layer_version(**options)
    end
  end
end

action_class do
  include AwsCookbook::Lambda

  def layer_version_exists?(options)
    lambda_client.get_layer_version(**options)
  rescue Aws::Lambda::Errors::ResourceNotFoundException
    nil
  end
end

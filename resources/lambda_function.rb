# frozen_string_literal: true

provides :aws_lambda_function
unified_mode true

use '_partial/_aws_common'

include AwsCookbook::Ec2

property :function_name, String, name_property: true
property :zip_path, String, required: [:create]
property :runtime, String, required: [:create]
property :handler, String, required: [:create]
property :role_arn, String, required: [:create]
property :memory_size, Integer
property :timeout, Integer
property :layers, Array
property :return_key, String

action :create do
  bytes, digest = lambda_zip
  current = ready_function_configuration
  desired = {
    runtime: new_resource.runtime, handler: new_resource.handler, role: new_resource.role_arn,
    memory_size: new_resource.memory_size, timeout: new_resource.timeout, layers: new_resource.layers
  }.compact
  if current
    if current.code_sha_256 != digest
      converge_by("update code for Lambda function #{new_resource.function_name}") do
        lambda_client.update_function_code(function_name: new_resource.function_name, zip_file: bytes, revision_id: current.revision_id)
        wait_until_updated
        current = function_configuration
      end
    end
    changes = desired.reject do |key, value|
      key == :layers ? Array(current.layers).map(&:arn) == value : current[key] == value
    end
    unless changes.empty?
      converge_by("update configuration for Lambda function #{new_resource.function_name}") do
        lambda_client.update_function_configuration(function_name: new_resource.function_name, revision_id: current.revision_id, **changes)
        wait_until_updated
      end
    end
  else
    converge_by("create Lambda function #{new_resource.function_name}") do
      lambda_client.create_function(function_name: new_resource.function_name, code: { zip_file: bytes }, **desired)
      lambda_client.wait_until(:function_active, function_name: new_resource.function_name)
    end
  end
end

action :publish do
  config = ready_function_configuration
  raise "Lambda function #{new_resource.function_name} does not exist" unless config

  current = lambda_client.list_versions_by_function(function_name: new_resource.function_name).lazy.flat_map(&:versions)
                         .find { |version| version.version != '$LATEST' && release_signature(version) == release_signature(config) }
  unless current
    converge_by("publish a version of Lambda function #{new_resource.function_name}") do
      current = lambda_client.publish_version(function_name: new_resource.function_name, code_sha_256: config.code_sha_256, revision_id: config.revision_id)
    end
  end
  node.run_state[new_resource.return_key] = current.version if current && new_resource.return_key
end

action :delete do
  if function_configuration
    converge_by("delete Lambda function #{new_resource.function_name}") do
      begin
        lambda_client.delete_function(function_name: new_resource.function_name)
      rescue Aws::Lambda::Errors::ResourceNotFoundException
        raise if function_configuration
      end
    end
  end
end

action_class do
  include AwsCookbook::Lambda

  def function_configuration
    lambda_client.get_function_configuration(function_name: new_resource.function_name)
  rescue Aws::Lambda::Errors::ResourceNotFoundException
    nil
  end

  def ready_function_configuration
    current = function_configuration
    return unless current

    if current.state == 'Pending'
      lambda_client.wait_until(:function_active, function_name: new_resource.function_name)
      current = function_configuration
    end
    if current&.last_update_status == 'InProgress'
      wait_until_updated
      current = function_configuration
    end
    current
  end

  def wait_until_updated
    lambda_client.wait_until(:function_updated, function_name: new_resource.function_name)
  end

  def release_signature(configuration)
    keys = %i(code_sha_256 runtime handler role memory_size timeout description architectures ephemeral_storage vpc_config
              dead_letter_config tracing_config environment file_system_configs image_config_response kms_key_arn logging_config)
    settings = configuration.to_h
    settings.slice(*keys).merge(layers: Array(configuration.layers).map(&:arn), snap_start: settings.dig(:snap_start, :apply_on))
  end
end

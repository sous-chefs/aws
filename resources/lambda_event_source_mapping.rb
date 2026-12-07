# frozen_string_literal: true

require 'timeout'

provides :aws_lambda_event_source_mapping
unified_mode true

use '_partial/_aws_common'

include AwsCookbook::Ec2

property :function_name, String, required: true
property :queue_arn, String, required: true, regex: /\Aarn:[^:]+:sqs:[^:]+:[0-9]{12}:[^:]+\z/
property :batch_size, Integer, callbacks: { 'must be between 1 and 10' => ->(value) { (1..10).cover?(value) } }
property :enabled, [true, false], default: true

action :create do
  mapping = current_mapping
  if mapping&.state == 'Deleting'
    wait_for_mapping_deletion(mapping.uuid)
    mapping = nil
  end
  if mapping
    mapping = wait_for_mapping(mapping)
    desired_state = new_resource.enabled ? 'Enabled' : 'Disabled'
    changes = {}
    changes[:batch_size] = new_resource.batch_size if new_resource.batch_size && mapping.batch_size != new_resource.batch_size
    changes[:enabled] = new_resource.enabled unless mapping.state == desired_state
    unless changes.empty?
      converge_by("update Lambda SQS mapping #{new_resource.name}") do
        wait_for_mapping(lambda_client.update_event_source_mapping(uuid: mapping.uuid, **changes))
      end
    end
  else
    converge_by("create Lambda SQS mapping #{new_resource.name}") do
      options = { function_name: new_resource.function_name, event_source_arn: new_resource.queue_arn,
                  enabled: new_resource.enabled, batch_size: new_resource.batch_size }.compact
      wait_for_mapping(lambda_client.create_event_source_mapping(**options))
    end
  end
end

action :delete do
  mapping = current_mapping
  if mapping
    if mapping.state == 'Deleting'
      wait_for_mapping_deletion(mapping.uuid)
    else
      mapping = wait_for_mapping(mapping)
      converge_by("delete Lambda SQS mapping #{new_resource.name}") do
        lambda_client.delete_event_source_mapping(uuid: mapping.uuid)
        wait_for_mapping_deletion(mapping.uuid)
      end
    end
  end
end

action_class do
  include AwsCookbook::Lambda

  def current_mapping
    results = lambda_client.list_event_source_mappings(function_name: new_resource.function_name, event_source_arn: new_resource.queue_arn)
                           .flat_map(&:event_source_mappings)
    raise "More than one Lambda mapping matches #{new_resource.name}" if results.length > 1

    results.first
  rescue Aws::Lambda::Errors::ResourceNotFoundException
    nil
  end

  def wait_for_mapping(mapping)
    Timeout.timeout(90) do
      until %w(Enabled Disabled).include?(mapping.state)
        raise "Lambda mapping #{mapping.uuid} entered #{mapping.state}" unless %w(Creating Updating Enabling Disabling).include?(mapping.state)

        sleep 2
        mapping = lambda_client.get_event_source_mapping(uuid: mapping.uuid)
      end
    end
    mapping
  rescue Timeout::Error
    raise "Timed out waiting for Lambda mapping #{mapping.uuid}"
  end

  def wait_for_mapping_deletion(uuid)
    Timeout.timeout(90) do
      loop do
        lambda_client.get_event_source_mapping(uuid: uuid)
        sleep 2
      end
    end
  rescue Aws::Lambda::Errors::ResourceNotFoundException
    nil
  rescue Timeout::Error
    raise "Timed out waiting for deletion of Lambda mapping #{uuid}"
  end
end

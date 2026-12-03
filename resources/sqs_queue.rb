# frozen_string_literal: true

provides :aws_sqs_queue
unified_mode true

use '_partial/_aws_common'

include AwsCookbook::Ec2

property :queue_name, String, name_property: true, regex: /\A(?=.{1,80}\z)[A-Za-z0-9_-]+(?:\.fifo)?\z/
property :visibility_timeout, Integer
property :delay_seconds, Integer
property :message_retention_period, Integer
property :maximum_message_size, Integer
property :receive_message_wait_time_seconds, Integer
property :content_based_deduplication, [true, false]
property :deduplication_scope, String, equal_to: %w(queue messageGroup)
property :fifo_throughput_limit, String, equal_to: %w(perQueue perMessageGroupId)

action :create do
  attributes = desired_attributes
  url = queue_url
  if url
    current = sqs.get_queue_attributes(queue_url: url, attribute_names: ['All']).attributes
    changes = attributes.reject { |name, value| current[name] == value }
    unless changes.empty?
      converge_by("update SQS queue #{new_resource.queue_name}") do
        sqs.set_queue_attributes(queue_url: url, attributes: changes)
      end
    end
  else
    attributes['FifoQueue'] = 'true' if fifo_queue?
    converge_by("create SQS queue #{new_resource.queue_name}") do
      sqs.create_queue(queue_name: new_resource.queue_name, attributes: attributes)
    end
  end
end

action :delete do
  url = queue_url
  if url
    converge_by("delete SQS queue #{new_resource.queue_name}") do
      sqs.delete_queue(queue_url: url)
    rescue Aws::SQS::Errors::QueueDoesNotExist, Aws::SQS::Errors::NonExistentQueue
      # The queue disappeared after lookup.
    end
  end
end

action_class do
  include AwsCookbook::Ec2

  def sqs
    require 'aws-sdk-sqs'
    @sqs ||= create_aws_interface(::Aws::SQS::Client, region: new_resource.region)
  end

  def queue_url
    sqs.get_queue_url(queue_name: new_resource.queue_name).queue_url
  rescue Aws::SQS::Errors::QueueDoesNotExist, Aws::SQS::Errors::NonExistentQueue
    nil
  end

  def fifo_queue?
    new_resource.queue_name.end_with?('.fifo')
  end

  def desired_attributes
    fifo = {
      'ContentBasedDeduplication' => new_resource.content_based_deduplication,
      'DeduplicationScope' => new_resource.deduplication_scope,
      'FifoThroughputLimit' => new_resource.fifo_throughput_limit,
    }.compact
    raise ArgumentError, 'FIFO queue settings require a queue name ending in .fifo' if !fifo_queue? && !fifo.empty?

    {
      'VisibilityTimeout' => new_resource.visibility_timeout,
      'DelaySeconds' => new_resource.delay_seconds,
      'MessageRetentionPeriod' => new_resource.message_retention_period,
      'MaximumMessageSize' => new_resource.maximum_message_size,
      'ReceiveMessageWaitTimeSeconds' => new_resource.receive_message_wait_time_seconds,
    }.compact.merge(fifo).transform_values(&:to_s)
  end
end

# frozen_string_literal: true

require 'json'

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

property :policy, [Hash, String, Symbol], callbacks: {
  'must be a policy hash, JSON string, or :none' => ->(value) { !value.is_a?(Symbol) || value == :none },
}
property :tags, Hash
property :encryption, Symbol, equal_to: %i(sqs kms none)
property :kms_master_key_id, String, callbacks: {
  'must contain a KMS key identifier' => ->(value) { !value.strip.empty? },
}
property :kms_data_key_reuse_period_seconds, Integer, callbacks: {
  'must be between 60 and 86400 seconds' => ->(value) { (60..86_400).cover?(value) },
}
property :redrive_policy, [Hash, Symbol], callbacks: {
  'must be a redrive policy hash or :none' => ->(value) { value.is_a?(Hash) || value == :none },
}
property :redrive_allow_policy, [Hash, Symbol], callbacks: {
  'must be a redrive allow policy hash or :none' => ->(value) { value.is_a?(Hash) || value == :none },
}

action :create do
  tags = desired_tags
  attributes = desired_attributes
  url = queue_url
  if url
    current = sqs.get_queue_attributes(queue_url: url, attribute_names: ['All']).attributes
    changes = attributes.reject { |name, value| attribute_matches?(name, current[name], value) }
    unless changes.empty?
      converge_by("update SQS queue #{new_resource.queue_name}") do
        sqs.set_queue_attributes(queue_url: url, attributes: changes)
      end
    end
    reconcile_tags(url, tags) if tags
  else
    attributes['FifoQueue'] = 'true' if fifo_queue?
    converge_by("create SQS queue #{new_resource.queue_name}") do
      %w(Policy RedrivePolicy KmsMasterKeyId).each do |key|
        attributes.delete(key) if attributes[key] == ''
      end
      options = { queue_name: new_resource.queue_name, attributes: attributes }
      options[:tags] = tags if tags
      sqs.create_queue(**options)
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

    attributes = {
      'VisibilityTimeout' => new_resource.visibility_timeout,
      'DelaySeconds' => new_resource.delay_seconds,
      'MessageRetentionPeriod' => new_resource.message_retention_period,
      'MaximumMessageSize' => new_resource.maximum_message_size,
      'ReceiveMessageWaitTimeSeconds' => new_resource.receive_message_wait_time_seconds,
    }.compact.merge(fifo).transform_values(&:to_s)
    attributes['Policy'] = policy_value if new_resource.policy
    attributes['RedrivePolicy'] = redrive_policy_value if new_resource.redrive_policy
    attributes['RedriveAllowPolicy'] = redrive_allow_policy_value if new_resource.redrive_allow_policy
    attributes.merge(encryption_attributes)
  end

  def encryption_attributes
    mode = new_resource.encryption
    key = new_resource.kms_master_key_id
    reuse = new_resource.kms_data_key_reuse_period_seconds
    raise ArgumentError, 'KMS settings require encryption :kms' if mode != :kms && (key || reuse)
    return {} unless mode

    attributes = { 'SqsManagedSseEnabled' => (mode == :sqs).to_s, 'KmsMasterKeyId' => '' }
    if mode == :kms
      attributes['KmsMasterKeyId'] = key || 'alias/aws/sqs'
      attributes['KmsDataKeyReusePeriodSeconds'] = reuse.to_s if reuse
    end
    attributes
  end

  def redrive_policy_value
    return '' if new_resource.redrive_policy == :none

    policy = new_resource.redrive_policy.transform_keys(&:to_s)
    arn = policy['deadLetterTargetArn']
    count = policy['maxReceiveCount']
    unless arn.is_a?(String) && !arn.empty? && count.is_a?(Integer) && count.positive?
      raise ArgumentError, 'redrive_policy requires deadLetterTargetArn and a positive integer maxReceiveCount'
    end

    JSON.generate(deadLetterTargetArn: arn, maxReceiveCount: count)
  end

  def redrive_allow_policy_value
    return JSON.generate(redrivePermission: 'allowAll') if new_resource.redrive_allow_policy == :none

    policy = new_resource.redrive_allow_policy.transform_keys(&:to_s)
    permission = policy['redrivePermission']
    sources = policy['sourceQueueArns']
    if permission == 'byQueue'
      unless sources.is_a?(Array) && (1..10).cover?(sources.length) && sources.all? { |arn| arn.is_a?(String) && !arn.empty? }
        raise ArgumentError, 'byQueue requires between one and ten sourceQueueArns'
      end

      JSON.generate(redrivePermission: permission, sourceQueueArns: sources.uniq.sort)
    elsif %w(allowAll denyAll).include?(permission) && !sources
      JSON.generate(redrivePermission: permission)
    else
      raise ArgumentError, 'redrivePermission must be allowAll, denyAll, or byQueue; only byQueue accepts sourceQueueArns'
    end
  end

  def policy_value
    return '' if new_resource.policy == :none

    policy = new_resource.policy
    policy = JSON.parse(policy) if policy.is_a?(String)
    raise ArgumentError, 'SQS queue policy must be a JSON object' unless policy.is_a?(Hash)

    JSON.generate(policy)
  rescue JSON::ParserError
    raise ArgumentError, 'SQS queue policy must be valid JSON'
  end

  def attribute_matches?(name, current, desired)
    case name
    when 'KmsMasterKeyId'
      current.to_s == desired
    when 'SqsManagedSseEnabled'
      (current || 'false') == desired
    when 'Policy', 'RedrivePolicy', 'RedriveAllowPolicy'
      comparable_document(name, current) == comparable_document(name, desired)
    else
      current == desired
    end
  end

  def comparable_document(name, value)
    if value.to_s.empty?
      return { 'redrivePermission' => 'allowAll' } if name == 'RedriveAllowPolicy'

      return
    end

    document = JSON.parse(value)
    if name == 'RedrivePolicy'
      document['maxReceiveCount'] = document['maxReceiveCount'].to_i
    elsif name == 'RedriveAllowPolicy' && document['sourceQueueArns']
      document['sourceQueueArns'] = document['sourceQueueArns'].uniq.sort
    end
    document
  end

  def desired_tags
    return unless new_resource.tags

    tags = new_resource.tags.transform_keys(&:to_s)
    unless tags.all? { |key, value| !key.empty? && valid_tag_text?(key, 128) && valid_tag_text?(value, 256) }
      raise ArgumentError, 'SQS queue tags require valid keys and string values without the reserved aws: prefix'
    end

    tags
  end

  def valid_tag_text?(text, maximum_length)
    text.is_a?(String) && text.length <= maximum_length && !reserved_tag_text?(text) &&
      text.match?(%r{\A[\p{Alnum}\p{Space}_.:/=+@-]*\z})
  end

  def reserved_tag_text?(text)
    text.to_s.downcase.start_with?('aws:')
  end

  def reconcile_tags(url, desired)
    current = sqs.list_queue_tags(queue_url: url).tags || {}
    protected_tags = current.select { |key, value| reserved_tag_text?(key) || reserved_tag_text?(value) }
    removals = current.keys - desired.keys - protected_tags.keys
    updates = desired.reject { |key, value| current[key] == value || protected_tags.key?(key) }
    unless removals.empty?
      converge_by("remove tags from SQS queue #{new_resource.queue_name}") do
        sqs.untag_queue(queue_url: url, tag_keys: removals)
      end
    end
    unless updates.empty?
      converge_by("set tags on SQS queue #{new_resource.queue_name}") do
        sqs.tag_queue(queue_url: url, tags: updates)
      end
    end
  end
end

# frozen_string_literal: true

provides :aws_cloudwatch_log_group
unified_mode true

use '_partial/_aws_common'

include AwsCookbook::Ec2 # Used by the common region property.

property :log_group_name, String, name_property: true
property :retention, [Integer, Symbol], callbacks: {
  'must be an AWS retention period in days or :never_expire' => lambda do |value|
    value == :never_expire || [1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653].include?(value)
  end,
}
property :tags, Hash

action :create do
  group = current_group
  if group.nil?
    converge_by("create CloudWatch log group #{new_resource.log_group_name}") do
      logs.create_log_group(**group_key, **(new_resource.tags ? { tags: new_resource.tags } : {}))
    end
  elsif new_resource.tags
    reconcile_tags
  end

  retention = new_resource.retention
  days = retention == :never_expire ? nil : retention
  if retention && group&.retention_in_days != days
    converge_by("update retention for CloudWatch log group #{new_resource.log_group_name}") do
      if days
        logs.put_retention_policy(**group_key, retention_in_days: days)
      else
        logs.delete_retention_policy(**group_key)
      end
    end
  end
end

action :delete do
  if current_group
    converge_by("delete CloudWatch log group #{new_resource.log_group_name}") do
      logs.delete_log_group(**group_key)
    rescue Aws::CloudWatchLogs::Errors::ResourceNotFoundException
      # The group was deleted after discovery.
    end
  end
end

action_class do
  include AwsCookbook::Ec2

  def logs
    require 'aws-sdk-cloudwatchlogs'
    @logs ||= create_aws_interface(::Aws::CloudWatchLogs::Client, region: new_resource.region)
  end

  def group_key
    { log_group_name: new_resource.log_group_name }
  end

  def current_group
    logs.describe_log_groups(log_group_name_prefix: new_resource.log_group_name).lazy
        .flat_map(&:log_groups).find { |group| group.log_group_name == new_resource.log_group_name }
  end

  def reconcile_tags
    current = logs.list_tags_log_group(**group_key).tags || {}
    desired = new_resource.tags.transform_keys(&:to_s)
    updates = desired.reject { |key, value| current[key] == value }
    removals = current.keys - desired.keys

    unless removals.empty?
      converge_by("remove tags from CloudWatch log group #{new_resource.log_group_name}") do
        logs.untag_log_group(**group_key, tags: removals)
      end
    end
    unless updates.empty?
      converge_by("set tags on CloudWatch log group #{new_resource.log_group_name}") do
        logs.tag_log_group(**group_key, tags: updates)
      end
    end
  end
end

# frozen_string_literal: true

provides :aws_cloudwatch_log_metric_filter
unified_mode true

use '_partial/_aws_common'

include AwsCookbook::Ec2 # Used by the common region property.

property :filter_name, String, name_property: true
property :log_group_name, String, required: true
property :filter_pattern, String, required: [:create]
property :metric_name, String, required: [:create]
property :metric_namespace, String, required: [:create]
property :metric_value, String, default: '1'

action :create do
  filter = current_filter
  transformation = {
    metric_name: new_resource.metric_name,
    metric_namespace: new_resource.metric_namespace,
    metric_value: new_resource.metric_value,
  }
  if filter.nil? || filter.filter_pattern != new_resource.filter_pattern ||
     filter.metric_transformations.map { |item| item.to_h.compact } != [transformation]
    converge_by("create/update CloudWatch Logs metric filter #{new_resource.filter_name}") do
      logs.put_metric_filter(**filter_key, filter_pattern: new_resource.filter_pattern, metric_transformations: [transformation])
    end
  end
end

action :delete do
  if current_filter
    converge_by("delete CloudWatch Logs metric filter #{new_resource.filter_name}") do
      logs.delete_metric_filter(**filter_key)
    rescue Aws::CloudWatchLogs::Errors::ResourceNotFoundException
      # The filter or its group was deleted after discovery.
    end
  end
end

action_class do
  include AwsCookbook::Ec2

  def logs
    require 'aws-sdk-cloudwatchlogs'
    @logs ||= create_aws_interface(::Aws::CloudWatchLogs::Client, region: new_resource.region)
  end

  def filter_key
    { log_group_name: new_resource.log_group_name, filter_name: new_resource.filter_name }
  end

  def current_filter
    logs.describe_metric_filters(log_group_name: new_resource.log_group_name, filter_name_prefix: new_resource.filter_name).lazy
        .flat_map(&:metric_filters).find { |filter| filter.filter_name == new_resource.filter_name }
  rescue Aws::CloudWatchLogs::Errors::ResourceNotFoundException
    nil
  end
end

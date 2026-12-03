# frozen_string_literal: true

provides :aws_cloudwatch
unified_mode true

use '_partial/_aws_common'

property :alarm_name, String, name_property: true
property :alarm_description, String
property :actions_enabled, [true, false]
property :ok_actions, Array, default: []
property :alarm_actions, Array, default: []
property :insufficient_data_actions, Array, default: []
property :metric_name, String
property :namespace, String
property :statistic, String, equal_to: %w(SampleCount Average Sum Minimum Maximum)
property :extended_statistic, String
property :dimensions, Array, default: []
property :period, Integer
property :unit, String
property :evaluation_periods, Integer
property :datapoints_to_alarm, Integer, callbacks: { 'must be greater than zero' => :positive?.to_proc }
property :threshold, [Float, Integer]
property :comparison_operator, String, equal_to: %w(GreaterThanOrEqualToThreshold GreaterThanThreshold LessThanThreshold LessThanOrEqualToThreshold)
property :treat_missing_data, String, default: 'missing', equal_to: %w(breaching notBreaching ignore missing)

include AwsCookbook::Ec2 # needed for aws_region helper

action :create do
  options = build_cwh_options
  alarm = current_alarm
  if alarm.nil? || options.any? { |key, value| comparable(alarm[key], value) != comparable(value, value) }
    converge_by("create/update metric alarm #{new_resource.alarm_name}") do
      %i(actions_enabled ok_actions alarm_actions insufficient_data_actions).each do |property|
        options[property] = alarm[property] if alarm && !options.key?(property) && !alarm[property].nil?
      end
      cwh.put_metric_alarm(options)
    end
  end
end

action :delete do
  if current_alarm
    converge_by("delete metric alarm #{new_resource.alarm_name}") do
      cwh.delete_alarms(alarm_names: [new_resource.alarm_name])
    end
  end
end

action :disable_action do
  if current_alarm&.actions_enabled
    converge_by("disable actions for metric alarm #{new_resource.alarm_name}") do
      cwh.disable_alarm_actions(alarm_names: [new_resource.alarm_name])
    end
  end
end

action :enable_action do
  if current_alarm&.actions_enabled == false
    converge_by("enable actions for metric alarm #{new_resource.alarm_name}") do
      cwh.enable_alarm_actions(alarm_names: [new_resource.alarm_name])
    end
  end
end

action_class do
  include AwsCookbook::Ec2

  def cwh
    require 'aws-sdk-cloudwatch'
    Chef::Log.debug('Initializing the CloudWatch Client')
    @cwh ||= create_aws_interface(::Aws::CloudWatch::Client, region: new_resource.region)
  end

  # Make options for cloudwatch API
  def build_cwh_options
    options = {
      alarm_name: new_resource.alarm_name,
      period: new_resource.period,
      evaluation_periods: new_resource.evaluation_periods,
      threshold: new_resource.threshold.to_f,
      comparison_operator: new_resource.comparison_operator,
      metric_name: new_resource.metric_name,
      namespace: new_resource.namespace,
    }
    options[:alarm_description] = new_resource.alarm_description if new_resource.alarm_description
    options[:actions_enabled] = new_resource.actions_enabled unless new_resource.actions_enabled.nil?
    %i(ok_actions alarm_actions insufficient_data_actions).each do |property|
      options[property] = new_resource.public_send(property) if new_resource.property_is_set?(property)
    end
    options[:datapoints_to_alarm] = new_resource.datapoints_to_alarm if new_resource.datapoints_to_alarm
    options[:statistic] = new_resource.statistic if new_resource.statistic
    options[:dimensions] = new_resource.dimensions if new_resource.dimensions
    options[:extended_statistic] = new_resource.extended_statistic if new_resource.extended_statistic
    options[:unit] = new_resource.unit if new_resource.unit
    options[:treat_missing_data] = new_resource.treat_missing_data if new_resource.treat_missing_data
    options
  end

  def current_alarm
    cwh.describe_alarms(alarm_names: [new_resource.alarm_name]).metric_alarms.first
  end

  def comparable(value, desired)
    return value unless desired.is_a?(Array)

    Array(value).map { |item| item.respond_to?(:to_h) ? item.to_h.sort : item }.sort
  end
end

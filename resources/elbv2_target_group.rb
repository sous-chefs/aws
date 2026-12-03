# frozen_string_literal: true

provides :aws_elbv2_target_group
unified_mode true

use '_partial/_aws_common'

include AwsCookbook::Ec2

property :target_group_name, String, name_property: true
property :protocol, String, equal_to: %w(HTTP HTTPS TCP TLS UDP TCP_UDP), required: [:create]
property :port, Integer, required: [:create]
property :vpc_id, String, required: [:create]
property :target_type, String, equal_to: %w(instance ip), default: 'instance'
property :health_check, Hash
property :targets, Array
property :tags, Hash

action :create do
  settings = {
    protocol: new_resource.protocol,
    port: new_resource.port,
    vpc_id: new_resource.vpc_id,
    target_type: new_resource.target_type,
  }
  health = health_check_options
  targets = configured_targets
  group = find_target_group(new_resource.target_group_name)
  if group
    if settings.any? { |property, value| group[property] != value }
      raise ArgumentError, "Cannot change the protocol, port, VPC or target type of #{new_resource.target_group_name}"
    end
    arn = group.target_group_arn
    changes = health.reject do |property, value|
      current = group[property]
      current = current.to_h.compact if value.is_a?(Hash) && current.respond_to?(:to_h)
      current == value
    end
    unless changes.empty?
      converge_by("update health checks on #{new_resource.target_group_name}") do
        elbv2.modify_target_group(target_group_arn: arn, **changes)
      end
    end
    update_elbv2_tags(arn)
    reconcile_targets(group, targets) if targets
  else
    converge_by("create target group #{new_resource.target_group_name}") do
      options = settings.merge(health).merge(name: new_resource.target_group_name, tags: elbv2_tags).compact
      group = elbv2.create_target_group(options).target_groups.first
      elbv2.register_targets(target_group_arn: group.target_group_arn, targets: targets) unless Array(targets).empty?
    end
  end
end

action :delete do
  group = find_target_group(new_resource.target_group_name)
  if group
    converge_by("delete target group #{new_resource.target_group_name}") do
      elbv2.delete_target_group(target_group_arn: group.target_group_arn)
    end
  end
end

action_class do
  include AwsCookbook::Elbv2

  def health_check_options
    return {} unless new_resource.health_check

    options = new_resource.health_check.transform_keys(&:to_sym)
    allowed = %i(health_check_protocol health_check_port health_check_enabled health_check_path
                 health_check_interval_seconds health_check_timeout_seconds healthy_threshold_count
                 unhealthy_threshold_count matcher)
    raise ArgumentError, 'Unknown target group health check option' unless (options.keys - allowed).empty?

    options[:matcher] = options[:matcher].transform_keys(&:to_sym) if options[:matcher].is_a?(Hash)
    options
  end

  def configured_targets
    return unless new_resource.targets

    new_resource.targets.map do |target|
      unless target.is_a?(Hash) && (target[:id] || target['id']).is_a?(String)
        raise ArgumentError, 'Each target requires an id'
      end

      { port: new_resource.port }.merge(target.transform_keys(&:to_sym))
    end.uniq
  end

  def reconcile_targets(group, desired)
    arn = group.target_group_arn
    current = elbv2.describe_target_health(target_group_arn: arn).target_health_descriptions
                   .reject { |entry| entry.target_health.state == 'draining' }.map { |entry| entry.target.to_h.compact }
    additions = desired.reject { |target| current.any? { |existing| target_matches?(target, existing) } }
    removals = current.reject { |existing| desired.any? { |target| target_matches?(target, existing) } }
    unless additions.empty?
      converge_by("register targets on #{new_resource.target_group_name}") do
        elbv2.register_targets(target_group_arn: arn, targets: additions)
      end
    end
    unless removals.empty?
      converge_by("deregister targets from #{new_resource.target_group_name}") do
        elbv2.deregister_targets(target_group_arn: arn, targets: removals)
      end
    end
  end

  def target_matches?(desired, current)
    desired.all? { |key, value| current[key] == value }
  end
end

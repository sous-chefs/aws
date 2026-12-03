# frozen_string_literal: true

provides :aws_elbv2_listener
unified_mode true

use '_partial/_aws_common'

include AwsCookbook::Ec2

property :load_balancer_name, String, required: true
property :port, Integer, required: true
property :protocol, String, equal_to: %w(HTTP HTTPS TCP TLS UDP TCP_UDP), required: [:create]
property :target_group_name, String, required: [:create]
property :certificate_arn, String
property :ssl_policy, String

action :create do
  lb = find_load_balancer(new_resource.load_balancer_name)
  group = find_target_group(new_resource.target_group_name)
  raise ArgumentError, "ELBv2 load balancer #{new_resource.load_balancer_name} was not found" unless lb
  raise ArgumentError, "ELBv2 target group #{new_resource.target_group_name} was not found" unless group

  current = find_listener(lb)
  validate_tls_options(current)
  target_arn = group.target_group_arn
  options = {
    protocol: new_resource.protocol,
    ssl_policy: new_resource.ssl_policy,
    certificates: new_resource.certificate_arn ? [{ certificate_arn: new_resource.certificate_arn }] : nil,
    default_actions: [{ type: 'forward', target_group_arn: target_arn }],
  }.compact

  if current
    if current.protocol != new_resource.protocol ||
       (new_resource.ssl_policy && current.ssl_policy != new_resource.ssl_policy) ||
       (new_resource.certificate_arn && current.certificates&.first&.certificate_arn != new_resource.certificate_arn) ||
       !forwards_to?(current, target_arn)
      converge_by("update listener #{new_resource.name}") do
        elbv2.modify_listener(listener_arn: current.listener_arn, **options)
      end
    end
  else
    converge_by("create listener #{new_resource.name}") do
      elbv2.create_listener(load_balancer_arn: lb.load_balancer_arn, port: new_resource.port, **options)
    end
  end
end

action :delete do
  lb = find_load_balancer(new_resource.load_balancer_name)
  current = find_listener(lb) if lb
  if current
    converge_by("delete listener #{new_resource.name}") do
      elbv2.delete_listener(listener_arn: current.listener_arn)
    end
  end
end

action_class do
  include AwsCookbook::Elbv2

  def validate_tls_options(current)
    secure_protocols = %w(HTTPS TLS)
    secure = secure_protocols.include?(new_resource.protocol)
    if secure && !secure_protocols.include?(current&.protocol)
      raise ArgumentError, 'New HTTPS and TLS listeners require certificate_arn' unless new_resource.certificate_arn
      raise ArgumentError, 'Upgrading a listener to HTTPS or TLS requires ssl_policy' if current && !new_resource.ssl_policy
    elsif !secure && (new_resource.certificate_arn || new_resource.ssl_policy)
      raise ArgumentError, 'Certificates and SSL policies require HTTPS or TLS'
    end
  end

  def find_listener(lb)
    elbv2.describe_listeners(load_balancer_arn: lb.load_balancer_arn).lazy
         .flat_map(&:listeners).find { |listener| listener.port == new_resource.port }
  end

  def forwards_to?(listener, arn)
    actions = listener.default_actions
    return false unless actions.length == 1 && actions.first.type == 'forward'

    action = actions.first
    config = action.forward_config
    return action.target_group_arn == arn unless config

    config.target_groups.map(&:target_group_arn) == [arn] && !config.target_group_stickiness_config&.enabled
  end
end

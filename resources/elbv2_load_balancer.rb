# frozen_string_literal: true

provides :aws_elbv2_load_balancer
unified_mode true

use '_partial/_aws_common'

include AwsCookbook::Ec2

property :load_balancer_name, String, name_property: true
property :type, String, equal_to: %w(application network), default: 'application'
property :scheme, String, equal_to: %w(internal internet-facing)
property :subnets, Array, required: [:create]
property :security_groups, Array
property :ip_address_type, String, equal_to: %w(ipv4 dualstack)
property :tags, Hash

action :create do
  current = find_load_balancer(new_resource.load_balancer_name)
  if current
    arn = current.load_balancer_arn
    if current.type != new_resource.type || (new_resource.scheme && current.scheme != new_resource.scheme)
      raise ArgumentError, "Cannot change the type or scheme of ELBv2 load balancer #{new_resource.load_balancer_name}"
    end
    if current.availability_zones.map(&:subnet_id).sort != new_resource.subnets.sort
      converge_by("set subnets on #{new_resource.load_balancer_name}") do
        elbv2.set_subnets(load_balancer_arn: arn, subnets: new_resource.subnets)
      end
    end
    if new_resource.security_groups && Array(current.security_groups).sort != new_resource.security_groups.sort
      converge_by("set security groups on #{new_resource.load_balancer_name}") do
        elbv2.set_security_groups(load_balancer_arn: arn, security_groups: new_resource.security_groups)
      end
    end
    if new_resource.ip_address_type && current.ip_address_type != new_resource.ip_address_type
      converge_by("set IP address type on #{new_resource.load_balancer_name}") do
        elbv2.set_ip_address_type(load_balancer_arn: arn, ip_address_type: new_resource.ip_address_type)
      end
    end
    update_elbv2_tags(arn)
  else
    converge_by("create #{new_resource.type} load balancer #{new_resource.load_balancer_name}") do
      elbv2.create_load_balancer(
        {
          name: new_resource.load_balancer_name,
          type: new_resource.type,
          scheme: new_resource.scheme,
          subnets: new_resource.subnets,
          security_groups: new_resource.security_groups,
          ip_address_type: new_resource.ip_address_type,
          tags: elbv2_tags,
        }.compact
      )
    end
  end
end

action :delete do
  current = find_load_balancer(new_resource.load_balancer_name)
  if current
    converge_by("delete load balancer #{new_resource.load_balancer_name}") do
      elbv2.delete_load_balancer(load_balancer_arn: current.load_balancer_arn)
    end
  end
end

action_class do
  include AwsCookbook::Elbv2
end

# frozen_string_literal: true

provides :aws_elastic_lb
unified_mode true

use '_partial/_aws_common'

property :listeners,             Array
property :security_groups,       Array
property :subnets,               Array # for VPC networking
property :availability_zones,    Array # for classic networking
property :tags,                  Array
property :scheme,                [String, Array]
property :target_instance_id,    String

include AwsCookbook::Ec2 # needed for aws_region helper

action :register do
  target_lb = find_elb
  raise "Load balancer #{new_resource.name} not found in #{new_resource.region}" unless target_lb

  if target_lb.instances.any? { |instance| instance.instance_id == registration_instance_id }
    Chef::Log.debug("Node is already present in ELB #{registration_instance_id}, no action required.")
  else
    converge_by("add node to ELB #{new_resource.name}") do
      elb.register_instances_with_load_balancer(load_balancer_name: new_resource.name, instances: [{ instance_id: registration_instance_id }])
    end
  end
end

action :create do
  unless find_elb
    converge_by "create ELB #{new_resource.name}" do
      create_elb
    end
  end
end

action :delete do
  if find_elb
    converge_by "delete ELB #{new_resource.name}" do
      elb.delete_load_balancer(load_balancer_name: new_resource.name)
    end
  else
    Chef::Log.debug("Did not find ELB #{new_resource.name} to delete")
  end
end

action :deregister do
  target_lb = find_elb
  if target_lb&.instances&.any? { |instance| instance.instance_id == registration_instance_id }
    converge_by("remove node from ELB #{new_resource.name}") do
      elb.deregister_instances_from_load_balancer(load_balancer_name: new_resource.name, instances: [{ instance_id: registration_instance_id }])
    end
  else
    Chef::Log.debug("No registration to remove from ELB #{new_resource.name}")
  end
end

action_class do
  include AwsCookbook::Ec2

  def elb
    require 'aws-sdk-elasticloadbalancing'
    Chef::Log.debug('Initializing the ElasticLoadBalancing Client')
    @elb ||= create_aws_interface(::Aws::ElasticLoadBalancing::Client, region: new_resource.region)
  end

  def find_elb
    elb.describe_load_balancers(load_balancer_names: [new_resource.name]).load_balancer_descriptions.first
  rescue Aws::ElasticLoadBalancing::Errors::LoadBalancerNotFound
    nil
  end

  def registration_instance_id
    new_resource.target_instance_id || instance_id
  end

  def create_elb
    scheme = Array(new_resource.scheme).first
    options = {
      listeners: new_resource.listeners,
      load_balancer_name: new_resource.name,
      security_groups: new_resource.security_groups,
      subnets: new_resource.subnets,
      tags: new_resource.tags,
      availability_zones: new_resource.availability_zones,
      scheme: scheme == 'internet-facing' ? nil : scheme,
    }
    elb.create_load_balancer(options.compact)
  end
end

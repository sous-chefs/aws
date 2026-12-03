# frozen_string_literal: true

module AwsCookbook
  module Elbv2
    include AwsCookbook::Ec2

    def elbv2
      require 'aws-sdk-elasticloadbalancingv2'
      @elbv2 ||= create_aws_interface(::Aws::ElasticLoadBalancingV2::Client, region: new_resource.region)
    end

    def find_load_balancer(name)
      elbv2.describe_load_balancers(names: [name]).load_balancers.first
    rescue Aws::ElasticLoadBalancingV2::Errors::LoadBalancerNotFound
      nil
    end

    def find_target_group(name)
      elbv2.describe_target_groups(names: [name]).target_groups.first
    rescue Aws::ElasticLoadBalancingV2::Errors::TargetGroupNotFound
      nil
    end

    def update_elbv2_tags(arn)
      desired = new_resource.tags
      return unless desired

      desired = desired.transform_keys(&:to_s)
      current = elbv2.describe_tags(resource_arns: [arn]).tag_descriptions.first.tags.to_h { |tag| [tag.key, tag.value] }
      updates = desired.reject { |key, value| current[key] == value }.map { |key, value| { key: key, value: value } }
      unless updates.empty?
        converge_by("set tags on #{arn}") { elbv2.add_tags(resource_arns: [arn], tags: updates) }
      end
    end

    def elbv2_tags
      new_resource.tags&.map { |key, value| { key: key.to_s, value: value } }
    end
  end
end

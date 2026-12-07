# frozen_string_literal: true

require 'digest'

provides :aws_cloudfront_distribution
unified_mode true

use '_partial/_aws_common'
include AwsCookbook::Ec2

property :region, String, default: 'us-east-1'
property :distribution_id, String
property :distribution_config, Hash, required: [:create], sensitive: true
property :return_key, String

action :create do
  desired = new_resource.distribution_config
  if desired.key?(:caller_reference) || desired.key?('caller_reference')
    raise Chef::Exceptions::ValidationFailed, 'CloudFront caller_reference is managed by the resource'
  end

  id, response = find_distribution
  if response
    current = response.distribution_config.to_h
    changes = desired.reject { |key, value| configured_value?(current[key], value) }
    unless changes.empty?
      converge_by("update CloudFront distribution #{id}") do
        cloudfront.update_distribution(id: id, if_match: response.etag, distribution_config: current.merge(changes))
      end
    end
  elsif new_resource.distribution_id
    raise "CloudFront distribution #{new_resource.distribution_id} does not exist"
  else
    converge_by("create CloudFront distribution #{new_resource.name}") do
      response = cloudfront.create_distribution(distribution_config: desired.merge(caller_reference: caller_reference))
      id = response.distribution.id
    end
  end
  node.run_state[new_resource.return_key] = id if id && new_resource.return_key
end

action :delete do
  id, response = find_distribution
  if response
    converge_by("delete CloudFront distribution #{id}") do
      delete_distribution(id, response)
    end
  end
end

action_class do
  include AwsCookbook::Ec2

  def cloudfront
    require 'aws-sdk-cloudfront'
    @cloudfront ||= create_aws_interface(::Aws::CloudFront::Client, region: new_resource.region)
  end

  def caller_reference
    "chef-#{Digest::SHA256.hexdigest(new_resource.name)}"
  end

  def find_distribution
    requested = new_resource.distribution_id
    return [requested, distribution_config(requested)] if requested

    expected_reference = caller_reference
    cloudfront.list_distributions.each_page do |page|
      Array(page.distribution_list.items).each do |summary|
        config = distribution_config(summary.id)
        return [summary.id, config] if config&.distribution_config&.caller_reference == expected_reference
      end
    end
    nil
  end

  def distribution_config(id)
    cloudfront.get_distribution_config(id: id)
  rescue Aws::CloudFront::Errors::NoSuchDistribution
    nil
  end

  # CloudFront fills in nested defaults. Compare the fields the recipe supplies.
  def configured_value?(actual, desired)
    case desired
    when Hash
      actual.is_a?(Hash) && desired.all? { |key, value| configured_value?(actual[key], value) }
    when Array
      actual.is_a?(Array) && actual.size == desired.size && actual.zip(desired).all? { |pair| configured_value?(*pair) }
    else
      actual == desired
    end
  end

  def delete_distribution(id, response)
    if response.distribution_config.enabled
      config = response.distribution_config.to_h.merge(enabled: false)
      cloudfront.update_distribution(id: id, if_match: response.etag, distribution_config: config)
    end
    cloudfront.wait_until(:distribution_deployed, id: id)
    response = distribution_config(id)
    cloudfront.delete_distribution(id: id, if_match: response.etag) if response
  rescue Aws::CloudFront::Errors::NoSuchDistribution
    nil
  rescue Aws::Waiters::Errors::UnexpectedError => e
    raise unless e.error.is_a?(Aws::CloudFront::Errors::NoSuchDistribution)
  end
end

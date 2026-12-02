# frozen_string_literal: true

provides :aws_s3_bucket_policy
unified_mode true

use '_partial/_aws_common'
include AwsCookbook::Ec2

property :bucket, String, name_property: true
property :policy, [Hash, String], sensitive: true

action :configure do
  desired = parse_policy(new_resource.policy)
  unless current_policy == desired
    converge_by("configure policy for S3 bucket #{new_resource.bucket}") do
      s3.put_bucket_policy(bucket: new_resource.bucket, policy: JSON.generate(desired))
    end
  end
end

action :delete do
  if current_policy
    converge_by("delete policy for S3 bucket #{new_resource.bucket}") do
      s3.delete_bucket_policy(bucket: new_resource.bucket)
    end
  end
end

action_class do
  include AwsCookbook::Ec2

  def s3
    require 'aws-sdk-s3'
    @s3 ||= create_aws_interface(::Aws::S3::Client, region: new_resource.region)
  end

  def parse_policy(document)
    require 'json'
    parsed = JSON.parse(document.is_a?(String) ? document : JSON.generate(document))
    return parsed if parsed.is_a?(Hash)

    raise Chef::Exceptions::ValidationFailed, 'S3 bucket policy must be a JSON object'
  rescue JSON::ParserError, JSON::GeneratorError
    raise Chef::Exceptions::ValidationFailed, 'S3 bucket policy must be valid JSON'
  end

  def current_policy
    document = s3.get_bucket_policy(bucket: new_resource.bucket).policy
    parse_policy(document.respond_to?(:read) ? document.read : document)
  rescue ::Aws::S3::Errors::NoSuchBucketPolicy
    nil
  end
end

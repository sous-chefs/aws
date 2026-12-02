# frozen_string_literal: true

provides :aws_s3_bucket_encryption
unified_mode true

use '_partial/_aws_common'
include AwsCookbook::Ec2

property :bucket, String, name_property: true
property :algorithm, String, equal_to: %w(AES256 aws:kms), required: true
property :kms_key_arn, String, regex: %r{\Aarn:[^:]+:kms:[^:]+:\d{12}:key/[^/]+\z}
property :bucket_key_enabled, [true, false], default: false

action :configure do
  if new_resource.algorithm == 'AES256' && (new_resource.kms_key_arn || new_resource.bucket_key_enabled)
    raise Chef::Exceptions::ValidationFailed, 'KMS keys and S3 Bucket Keys require the aws:kms algorithm'
  end

  defaults = { sse_algorithm: new_resource.algorithm }
  defaults[:kms_master_key_id] = new_resource.kms_key_arn if new_resource.kms_key_arn
  desired = { apply_server_side_encryption_by_default: defaults }
  desired[:bucket_key_enabled] = new_resource.bucket_key_enabled if new_resource.algorithm == 'aws:kms'

  unless encryption_matches?(desired)
    converge_by("configure default encryption for S3 bucket #{new_resource.bucket}") do
      s3.put_bucket_encryption(bucket: new_resource.bucket, server_side_encryption_configuration: { rules: [desired] })
    end
  end
end

action_class do
  include AwsCookbook::Ec2

  def s3
    require 'aws-sdk-s3'
    @s3 ||= create_aws_interface(::Aws::S3::Client, region: new_resource.region)
  end

  def encryption_matches?(desired)
    response = s3.get_bucket_encryption(bucket: new_resource.bucket)
    rules = response.server_side_encryption_configuration&.rules
    return false unless rules&.length == 1

    rule = rules.first
    current = rule.apply_server_side_encryption_by_default
    defaults = desired[:apply_server_side_encryption_by_default]
    current&.sse_algorithm == defaults[:sse_algorithm] &&
      current.kms_master_key_id == defaults[:kms_master_key_id] &&
      (rule.bucket_key_enabled == true) == desired.fetch(:bucket_key_enabled, false)
  rescue ::Aws::S3::Errors::ServerSideEncryptionConfigurationNotFoundError
    false
  end
end

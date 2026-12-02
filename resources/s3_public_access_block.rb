# frozen_string_literal: true

provides :aws_s3_public_access_block
unified_mode true

use '_partial/_aws_common'
include AwsCookbook::Ec2

property :bucket, String, name_property: true
property :block_public_acls, [true, false], default: true
property :ignore_public_acls, [true, false], default: true
property :block_public_policy, [true, false], default: true
property :restrict_public_buckets, [true, false], default: true

action :configure do
  desired = {
    block_public_acls: new_resource.block_public_acls,
    ignore_public_acls: new_resource.ignore_public_acls,
    block_public_policy: new_resource.block_public_policy,
    restrict_public_buckets: new_resource.restrict_public_buckets,
  }

  unless current_settings == desired
    converge_by("configure Block Public Access for S3 bucket #{new_resource.bucket}") do
      s3.put_public_access_block(bucket: new_resource.bucket, public_access_block_configuration: desired)
    end
  end
end

action_class do
  include AwsCookbook::Ec2

  def s3
    require 'aws-sdk-s3'
    @s3 ||= create_aws_interface(::Aws::S3::Client, region: new_resource.region)
  end

  def current_settings
    s3.get_public_access_block(bucket: new_resource.bucket).public_access_block_configuration&.to_h
  rescue ::Aws::S3::Errors::NoSuchPublicAccessBlockConfiguration
    nil
  end
end

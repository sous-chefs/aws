# frozen_string_literal: true

provides :aws_s3_bucket_website
unified_mode true

use '_partial/_aws_common'
include AwsCookbook::Ec2

property :bucket, String, name_property: true
property :website_configuration, Hash, required: [:configure]

action :configure do
  desired = new_resource.website_configuration
  unless current_website == desired
    converge_by("configure website for S3 bucket #{new_resource.bucket}") do
      s3.put_bucket_website(bucket: new_resource.bucket, website_configuration: desired)
    end
  end
end

action :delete do
  if current_website
    converge_by("delete website configuration for S3 bucket #{new_resource.bucket}") do
      s3.delete_bucket_website(bucket: new_resource.bucket)
    end
  end
end

action_class do
  include AwsCookbook::Ec2

  def s3
    require 'aws-sdk-s3'
    @s3 ||= create_aws_interface(::Aws::S3::Client, region: new_resource.region)
  end

  def current_website
    s3.get_bucket_website(bucket: new_resource.bucket).to_h
  rescue Aws::S3::Errors::NoSuchBucket, Aws::S3::Errors::NoSuchWebsiteConfiguration
    nil
  end
end

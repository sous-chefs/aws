# frozen_string_literal: true

provides :aws_s3_object
unified_mode true

use '_partial/_aws_common'
include AwsCookbook::Ec2

property :key, String, name_property: true
property :bucket, String, required: true
property :source, String
property :version_id, String
property :kms_key_arn, String, regex: %r{\Aarn:[^:]+:kms:[^:]+:\d{12}:key/[^/]+\z}

action :put do
  if new_resource.version_id
    raise Chef::Exceptions::ValidationFailed, 'version_id is only valid for :delete'
  end

  unless new_resource.source && ::File.file?(new_resource.source)
    raise Chef::Exceptions::ValidationFailed, "S3 upload source must be a regular file: #{new_resource.source}"
  end

  ::File.open(new_resource.source, 'rb') do |file|
    sha256, content_md5 = upload_checksums(file)
    destination = { bucket: new_resource.bucket, key: new_resource.key }
    current = head_object(destination)
    next if current&.metadata&.fetch('sous-chefs-sha256', nil) == sha256 && encryption_matches?(current)

    request = destination.merge(body: file, content_md5: content_md5, metadata: { 'sous-chefs-sha256' => sha256 })
    if new_resource.kms_key_arn
      request[:server_side_encryption] = 'aws:kms'
      request[:ssekms_key_id] = new_resource.kms_key_arn
    end

    converge_by("upload #{new_resource.source} to s3://#{new_resource.bucket}/#{new_resource.key}") do
      s3.put_object(request)
    end
  end
end

action :delete do
  destination = { bucket: new_resource.bucket, key: new_resource.key }
  if new_resource.version_id
    destination[:version_id] = new_resource.version_id
    present = object_version_exists?(destination)
  else
    present = head_object(destination)
  end

  if present
    converge_by("delete S3 object #{destination}") do
      s3.delete_object(destination)
    end
  end
end

action_class do
  include AwsCookbook::Ec2

  def s3
    require 'aws-sdk-s3'
    @s3 ||= create_aws_interface(::Aws::S3::Client, region: new_resource.region)
  end

  def head_object(destination)
    s3.head_object(destination)
  rescue ::Aws::S3::Errors::NotFound
    nil
  end

  def object_version_exists?(destination)
    bucket, key, version_id = destination.values_at(:bucket, :key, :version_id)
    s3.list_object_versions(bucket: bucket, prefix: key).each_page.any? do |page|
      (page.versions + page.delete_markers).any? { |entry| entry.key == key && entry.version_id == version_id }
    end
  end

  def encryption_matches?(current)
    return true unless new_resource.kms_key_arn

    current.server_side_encryption == 'aws:kms' && current.ssekms_key_id == new_resource.kms_key_arn
  end

  def upload_checksums(file)
    require 'digest'

    sha256 = ::Digest::SHA256.new
    md5 = ::Digest::MD5.new
    while (chunk = file.read(1024 * 1024))
      sha256.update(chunk)
      md5.update(chunk)
    end
    file.rewind
    [sha256.hexdigest, md5.base64digest]
  end
end

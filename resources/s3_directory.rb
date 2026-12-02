# frozen_string_literal: true

provides :aws_s3_directory
unified_mode true

use '_partial/_aws_common'
include AwsCookbook::Ec2

property :path, String, name_property: true
property :bucket, String, required: true
property :prefix, String, required: true
property :owner, [String, Integer]
property :group, [String, Integer]
property :file_mode, String, default: '0600'
property :directory_mode, String, default: '0700'

action :download do
  root = ::File.expand_path(new_resource.path)
  if platform_family?('windows') || !new_resource.path.start_with?('/') || root == '/'
    raise Chef::Exceptions::ValidationFailed, 'S3 directory downloads require a dedicated absolute directory on a POSIX host'
  end

  prefix = new_resource.prefix
  prefix += '/' unless prefix.empty? || prefix.end_with?('/')
  objects, directories = download_paths(root, prefix)

  directories.each_key do |directory_path|
    directory directory_path do
      recursive directory_path == root
      owner new_resource.owner if new_resource.owner
      group new_resource.group if new_resource.group
      mode new_resource.directory_mode
    end
  end

  objects.each do |file_path, object|
    download_object(file_path, object)
  end
end

action_class do
  include AwsCookbook::Ec2

  def s3
    require 'aws-sdk-s3'
    @s3 ||= create_aws_interface(::Aws::S3::Client, region: new_resource.region)
  end

  def download_paths(root, prefix)
    objects = {}
    directories = { root => true }
    mapped_paths = {}
    require 'pathname'
    ::Pathname.new(root).ascend.reverse_each { |ancestor| validate_destination(ancestor.to_s, :directory?) }

    s3.list_objects_v2(bucket: new_resource.bucket, prefix: prefix).each_page do |page|
      page.contents.each do |object|
        size_in_bytes = object.size
        next if object.key.end_with?('/') && size_in_bytes == 0

        parts = object.key.delete_prefix(prefix).split('/', -1)
        if !object.key.start_with?(prefix) || parts.empty? || parts.any? { |part| part.empty? || %w(. ..).include?(part) || part.match?(/[[:cntrl:]\\]/) }
          raise Chef::Exceptions::ValidationFailed, "Unsafe S3 object key: #{object.key.inspect}"
        end

        parent = root
        parts[0...-1].each do |component|
          parent = ::File.join(parent, component)
          next if directories.key?(parent)

          reject_collision(parent) if objects.key?(parent)
          check_path_spelling(parent, mapped_paths)
          validate_destination(parent, :directory?)
          directories[parent] = true
        end
        path = ::File.join(parent, parts.last)
        reject_collision(path) if directories.key?(path) || objects.key?(path)
        check_path_spelling(path, mapped_paths)
        validate_destination(path, :file?)
        objects[path] = object
      end
    end
    [objects, directories]
  end

  def reject_collision(path)
    raise Chef::Exceptions::ValidationFailed, "Conflicting S3 objects map to #{path}"
  end

  def check_path_spelling(path, mapped_paths)
    folded = path.unicode_normalize.downcase(:fold)
    reject_collision(path) if mapped_paths.key?(folded)
    mapped_paths[folded] = path
  end

  def validate_destination(path, expected_type)
    return if ::File.lstat(path).public_send(expected_type)

    raise Chef::Exceptions::ValidationFailed, "Incompatible S3 download destination: #{path}"
  rescue Errno::ENOENT
    nil
  end

  def download_object(path, object)
    require 'tempfile'
    require 'uri'

    Tempfile.create('aws-s3-directory') do |file|
      options = { bucket: new_resource.bucket, key: object.key, response_target: file.path }
      options[:if_match] = object.etag if object.etag
      s3.get_object(options)
      uri_path = URI::DEFAULT_PARSER.escape(file.path, %r{[^A-Za-z0-9._~/-]})

      remote_file path do
        source "file://#{uri_path}"
        owner new_resource.owner if new_resource.owner
        group new_resource.group if new_resource.group
        mode new_resource.file_mode
        atomic_update true
        backup false
        sensitive true
      end
    end
  end
end

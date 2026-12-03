# frozen_string_literal: true

provides :aws_s3_file
unified_mode true

use '_partial/_aws_common'

property :path, String, name_property: true
property :remote_path, String
property :bucket, String
property :version_id, String
property :requester_pays, [true, false], default: false
property :owner, [String, Integer], regex: Chef::Config[:user_valid_regex]
property :group, [String, Integer], regex: Chef::Config[:group_valid_regex]
property :mode, [String, nil]
property :checksum, [String, nil]
property :backup, [Integer, false], default: 5
property :headers, Hash
property :use_etag, [true, false], default: true
property :use_last_modified, [true, false], default: true
property :atomic_update, [true, false], default: true
property :force_unlink, [true, false], default: false
property :manage_symlink_source, [true, false]
property :virtual_host, [true, false], default: false
property :s3_url, String
property :use_fips_endpoint, [true, false], default: false
# Intentionally not using platform_family?('windows') due to a bug/issue
# where this method is not abvailable in the context of gating properties
# TODO: update when this is fixed
if platform_family?('windows')
  property :inherits, [true, false], default: true
  property :rights, Hash
end

include AwsCookbook::Ec2 # needed for aws_region helper

# allow use of the old aws_access_key_id property
alias_method :aws_access_key_id, :aws_access_key

action :create do
  do_s3_file(:create)
end

action :create_if_missing do
  do_s3_file(:create_if_missing)
end

action :delete do
  do_s3_file(:delete)
end

action :touch do
  do_s3_file(:touch)
end

action_class do
  include AwsCookbook::Ec2

  def s3
    require 'aws-sdk-s3'

    Chef::Log.debug('Initializing the S3 Client')
    @s3 ||= create_aws_interface(::Aws::S3::Client, region: new_resource.region, use_fips_endpoint: new_resource.use_fips_endpoint)
  end

  def s3_obj
    require 'aws-sdk-s3'
    remote_path = new_resource.remote_path.dup
    remote_path.sub!(%r{^/*}, '')

    Chef::Log.debug("Initializing the S3 Object for bucket: #{new_resource.bucket} path: #{remote_path}")
    @s3_obj ||= ::Aws::S3::Object.new(bucket_name: new_resource.bucket, key: remote_path, client: s3)
  end

  def s3_url
    utc_offset = Time.new.utc_offset
    s3_url_params = { expires_in: 300 + utc_offset.abs }
    s3_url_params[:version_id] = new_resource.version_id if new_resource.version_id
    s3_url_params[:request_payer] = 'requester' if new_resource.requester_pays
    s3_url_params[:virtual_host] = true if new_resource.virtual_host
    s3url = s3_obj.presigned_url(:get, s3_url_params).gsub(%r{https://([\w\.\-]*)\.\{1\}s3.amazonaws.com:443}, 'https://s3.amazonaws.com:443/\1') # Fix for ssl cert issue
    @s3_url ||= s3url
  end

  def do_s3_file(resource_action)
    cache_path, identity, cached_checksum = download_cache(resource_action)
    desired_checksum = new_resource.checksum || cached_checksum
    remote_file new_resource.name do
      path new_resource.path
      source s3_url
      owner new_resource.owner if new_resource.owner
      group new_resource.group if new_resource.group
      mode new_resource.mode if new_resource.mode
      checksum desired_checksum if desired_checksum
      backup new_resource.backup
      headers new_resource.headers if new_resource.headers
      use_etag new_resource.use_etag
      use_last_modified new_resource.use_last_modified
      atomic_update new_resource.atomic_update
      force_unlink new_resource.force_unlink
      manage_symlink_source new_resource.manage_symlink_source
      sensitive true
      retries new_resource.retries
      retry_delay new_resource.retry_delay
      if platform_family?('windows')
        inherits new_resource.inherits
        rights new_resource.rights
      end
      action resource_action
    end
    return unless identity && !cached_checksum && ::File.file?(new_resource.path) && !Chef::Config[:why_run]
    return unless remote_identity == identity

    digest = ::Digest::SHA256.file(new_resource.path).hexdigest
    file cache_path do
      content JSON.generate('identity' => identity, 'sha256' => digest)
      mode '0600'
      backup false
      sensitive true
    end
  end

  def download_cache(resource_action)
    return unless resource_action == :create && new_resource.use_etag && !new_resource.checksum && !new_resource.headers

    require 'digest'
    require 'json'
    require 'time'
    key = JSON.generate([new_resource.region, new_resource.bucket, s3_obj.key, new_resource.version_id, ::File.expand_path(new_resource.path)])
    path = ::File.join(Chef::Config[:file_cache_path], "aws-s3-file-#{::Digest::SHA256.hexdigest(key)}.json")
    identity = remote_identity
    entry = read_cache_entry(path)
    if identity && entry.is_a?(Hash) && entry['identity'] == identity && entry['sha256'].to_s.match?(/\A[0-9a-f]{64}\z/) &&
       ::File.file?(new_resource.path) && ::Digest::SHA256.file(new_resource.path).hexdigest == entry['sha256']
      [path, identity, entry['sha256']]
    else
      [path, identity, nil]
    end
  end

  def read_cache_entry(path)
    JSON.parse(::File.read(path))
  rescue Errno::ENOENT, JSON::ParserError
    nil
  end

  def remote_identity
    request = { bucket: new_resource.bucket, key: s3_obj.key }
    request[:version_id] = new_resource.version_id if new_resource.version_id
    request[:request_payer] = 'requester' if new_resource.requester_pays
    object = s3.head_object(request)
    [object.etag, object.version_id, object.content_length, object.last_modified&.iso8601] if object.etag
  end
end

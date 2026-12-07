# frozen_string_literal: true

require 'aws-sdk-s3'
require_relative '../aws_emulator/harness'
require 'securerandom'
require 'tmpdir'

class S3Contract
  OBJECT_KEY = 'fixtures/object.txt'

  def initialize(mode, workspace)
    @live = mode == 'live'
    @workspace = File.realpath(workspace)
    @bucket = "sous-chefs-s3-contract-#{SecureRandom.hex(12)}"
    @region = ENV.fetch('S3_CONTRACT_REGION', 'us-west-2')
    @env = {
      'AWS_COOKBOOK_STUB_RESPONSES' => nil,
      'S3_CONTRACT_ROOT' => @workspace,
      'S3_CONTRACT_BUCKET' => @bucket,
      'S3_CONTRACT_REGION' => @region,
      'CHEF_LICENSE' => 'accept-no-persist',
    }
    @client_options = { region: @region }
    if @live
      configure_live
    else
      @client_options.merge!(AwsIntegration.emulator_options, force_path_style: true)
      @env['AWS_S3_TEST_KMS_KEY_ARN'] = nil
    end
    @env['S3_CONTRACT_LIVE'] = @live ? '1' : '0'
    @harness = AwsIntegration::Harness.new(
      __dir__, @workspace,
      recipe: 'aws_test::s3_contract', emulator: !@live, service: 's3',
      sdk_options: { force_path_style: true }, chef_config: File.join(__dir__, 'chef_config.rb')
    )
    @s3 = Aws::S3::Client.new(@client_options)
  end

  def run
    @started = true
    converge('bucket')
    unless @live
      @s3.put_bucket_encryption(bucket: @bucket, server_side_encryption_configuration: {
                                  rules: [{ apply_server_side_encryption_by_default: { sse_algorithm: 'aws:kms' } }],
                                })
      @harness.verify('initial-encryption', @env)
    end
    converge('setup')
    @harness.verify('bucket-settings', @env)
    converge('setup', unchanged: true)
    verify_website unless @live
    wait_for_live_versioning

    previous = upload('first version')
    current = upload('second version')
    @env.merge!('S3_CONTRACT_VERSION' => previous, 'S3_CONTRACT_CURRENT_VERSION' => current)
    @harness.verify('object-versions', @env)
    converge('put', unchanged: true)

    converge('download')
    @harness.verify('downloaded-file', @env)
    converge('download', unchanged: true)

    converge('directory')
    @harness.verify('downloaded-prefix', @env)
    converge('directory', unchanged: true)

    converge('delete')
    converge('delete', unchanged: true)
    @harness.verify('deleted-current-object', @env)
    if @live
      @s3.put_object(bucket: @bucket, key: 'fixtures/denied.txt', body: 'policy probe')
      @harness.verify('bucket-policy-enforcement', @env)
    end
  ensure
    cleanup if @started
  end

  private

  def verify_website
    %w(website website-update website-delete).each do |phase|
      converge(phase)
      converge(phase, unchanged: true)
      @harness.verify(phase, @env)
    end
  end

  def configure_live
    require 'aws-sdk-core'
    @account = ENV.fetch('AWS_S3_TEST_ACCOUNT_ID')
    @kms_key = ENV.fetch('AWS_S3_TEST_KMS_KEY_ARN')
    assert(@account.match?(/\A\d{12}\z/), 'Expected a dedicated AWS account ID')
    assert(@kms_key.start_with?("arn:aws:kms:#{@region}:#{@account}:key/"), 'Expected a KMS key in the dedicated account and region')
    assert(ENV.keys.none? { |key| key.start_with?('AWS_ENDPOINT_URL') }, 'Live mode requires standard AWS endpoints')
    caller = Aws::STS::Client.new(region: @region).get_caller_identity
    assert(caller.account == @account, 'AWS credentials belong to the dedicated test account')
  end

  def converge(phase, unchanged: false)
    env = @env.merge('S3_CONTRACT_PHASE' => phase)
    env['S3_CONTRACT_FORBID_DOWNLOAD'] = '1' if phase == 'download' && unchanged
    @harness.converge(env, unchanged: unchanged)
  end

  def wait_for_live_versioning
    return unless @live

    puts 'Waiting 15 minutes for first-time S3 versioning propagation'
    sleep 900
  end

  def upload(contents)
    File.write(File.join(@workspace, 'upload.txt'), contents)
    converge('put')
    @s3.head_object(bucket: @bucket, key: OBJECT_KEY).version_id
  end

  def cleanup
    owner = @live ? { expected_bucket_owner: @account } : {}
    @s3.head_bucket(bucket: @bucket, **owner)
    @s3.list_object_versions(bucket: @bucket, **owner).each_page do |page|
      entries = page.versions + page.delete_markers
      entries.each do |entry|
        @s3.delete_object(bucket: @bucket, key: entry.key, version_id: entry.version_id, **owner)
      end
    end
    @s3.delete_bucket(bucket: @bucket, **owner)
    @s3.wait_until(:bucket_not_exists, bucket: @bucket, **owner)
    puts "Removed disposable bucket #{@bucket}"
  rescue Aws::S3::Errors::NotFound, Aws::S3::Errors::NoSuchBucket
    nil
  end

  def assert(condition, message)
    raise message unless condition
  end
end

mode = ARGV.fetch(0)
abort 'Usage: run.rb emulator|live' unless %w(emulator live).include?(mode)
abort 'Live mode requires AWS_S3_TEST_LIVE=1' if mode == 'live' && ENV['AWS_S3_TEST_LIVE'] != '1'

Dir.mktmpdir('s3-contract-') { |workspace| S3Contract.new(mode, workspace).run }

# frozen_string_literal: true

require 'aws-sdk-s3'
require 'fileutils'
require 'json'
require 'open3'
require 'securerandom'
require 'tmpdir'
require 'uri'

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
    @live ? configure_live : configure_emulator
    @s3 = Aws::S3::Client.new(@client_options)
  end

  def run
    prepare_chef
    @started = true
    converge('setup')
    verify_bucket
    converge('setup', unchanged: true)
    wait_for_live_versioning

    previous = upload('first version')
    current = upload('second version')
    assert(previous && current && previous != current, 'S3 returned distinct version IDs')
    converge('put', unchanged: true)
    verify_object_encryption if @live

    @env['S3_CONTRACT_VERSION'] = previous
    converge('download')
    assert(File.read(File.join(@workspace, 'version.txt')) == 'first version', 'Chef downloaded the requested older version')
    converge('download', unchanged: true)

    converge('delete')
    converge('delete', unchanged: true)
    verify_deleted(previous)
    verify_policy_enforcement if @live
  ensure
    cleanup if @live && @started
  end

  private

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

  def configure_emulator
    endpoint = URI.parse(ENV.fetch('S3_EMULATOR_ENDPOINT'))
    assert(endpoint.scheme == 'https' && endpoint.host == '127.0.0.1', 'Emulator requires an HTTPS loopback endpoint')
    credentials_path = ENV.fetch('S3_EMULATOR_CREDENTIALS')
    ca = ENV.fetch('S3_EMULATOR_CA')
    credentials = Aws::SharedCredentials.new(path: credentials_path).credentials
    assert(credentials.set?, 'Emulator credentials are available')
    @client_options.merge!(endpoint: endpoint.to_s, force_path_style: true, ssl_ca_bundle: ca, credentials: credentials)
    @env.merge!(
      'AWS_ACCESS_KEY_ID' => credentials.access_key_id,
      'AWS_SECRET_ACCESS_KEY' => credentials.secret_access_key,
      'AWS_SESSION_TOKEN' => nil,
      'AWS_S3_TEST_KMS_KEY_ARN' => nil,
      'SSL_CERT_FILE' => ca
    )
  end

  def prepare_chef
    repository = File.expand_path('../../..', __dir__)
    cookbooks = File.join(@workspace, 'cookbooks')
    aws_cookbook = File.join(cookbooks, 'aws')
    fixture = File.join(cookbooks, 's3_contract')
    FileUtils.mkdir_p([aws_cookbook, File.join(fixture, 'recipes')])
    %w(resources libraries).each { |entry| FileUtils.cp_r(File.join(repository, entry), aws_cookbook) }
    metadata = File.readlines(File.join(repository, 'metadata.rb')).reject { |line| line.start_with?('gem ') }.join
    File.write(File.join(aws_cookbook, 'metadata.rb'), metadata)
    File.write(File.join(fixture, 'metadata.rb'), "name 's3_contract'\nversion '0.1.0'\ndepends 'aws'\n")
    FileUtils.cp(File.join(__dir__, 'recipe.rb'), File.join(fixture, 'recipes', 'default.rb'))
    @config = File.join(@workspace, 'client.rb')
    config = <<~CHEF
      require 'aws-sdk-s3'
      cookbook_path [#{cookbooks.inspect}]
      file_cache_path #{File.join(@workspace, 'cache').inspect}
      file_backup_path #{File.join(@workspace, 'backup').inspect}
      no_proxy '127.0.0.1,localhost'
    CHEF
    config << <<~'CHEF'
      if ENV['S3_CONTRACT_FORBID_DOWNLOAD'] == '1'
        require 'chef/http'

        module RejectRepeatedS3Download
          def streaming_request(path, ...)
            reject_presigned_download(path)
            super
          end

          def streaming_request_with_progress(path, ...)
            reject_presigned_download(path)
            super
          end

          private

          def reject_presigned_download(path)
            raise 'Repeat converge attempted a presigned object GET' if path.to_s.include?('X-Amz-Signature=')
          end
        end

        Chef::HTTP.prepend(RejectRepeatedS3Download)
      end
    CHEF
    if @client_options[:endpoint]
      options = @client_options.slice(:endpoint, :force_path_style, :ssl_ca_bundle)
      config << "Aws.config[:s3] = #{options.inspect}\n"
    end
    File.write(@config, config)
  end

  def converge(phase, unchanged: false)
    env = @env.merge('S3_CONTRACT_PHASE' => phase)
    env['S3_CONTRACT_FORBID_DOWNLOAD'] = '1' if phase == 'download' && unchanged
    output, status = Open3.capture2e(env, ENV.fetch('S3_CONTRACT_CHEF_CLIENT', 'chef-client'),
                                   '-z', '--no-listen', '-c', @config, '-o', 'recipe[s3_contract]')
    puts output.gsub(%r{(https?://[^\s?]+)\?[^\s]+}, '\1?[redacted]') unless status.success?
    assert(status.success?, "Chef phase #{phase} converged")
    if unchanged
      assert(output.match?(%r{\b0/\d+ resources updated}), "Chef phase #{phase} made zero updates on repeat")
    end
    puts "Chef phase #{phase} passed#{' without updates' if unchanged}"
  end

  def verify_bucket
    assert(@s3.get_bucket_versioning(bucket: @bucket).status == 'Enabled', 'Versioning enabled on the first converge')
    public_access = @s3.get_public_access_block(bucket: @bucket).public_access_block_configuration
    assert(public_access.to_h.values.count(true) == 4, 'All four public access protections are enabled')
    policy = @s3.get_bucket_policy(bucket: @bucket).policy
    policy = policy.read if policy.respond_to?(:read)
    assert(JSON.parse(policy).fetch('Statement').first.fetch('Sid') == 'DenyContractProbe', 'Bucket policy was stored')
    rule = @s3.get_bucket_encryption(bucket: @bucket).server_side_encryption_configuration.rules.first
    assert(rule.apply_server_side_encryption_by_default.sse_algorithm == (@live ? 'aws:kms' : 'AES256'), 'Default encryption matches')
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

  def verify_deleted(previous)
    begin
      @s3.head_object(bucket: @bucket, key: OBJECT_KEY)
      raise 'Current key was still visible after deletion'
    rescue Aws::S3::Errors::NotFound
      result = @s3.get_object(bucket: @bucket, key: OBJECT_KEY, version_id: previous)
      assert(result.body.read == 'first version', 'The older object version survived deletion')
    end
  end

  def verify_object_encryption
    object = @s3.head_object(bucket: @bucket, key: OBJECT_KEY)
    assert(object.server_side_encryption == 'aws:kms' && object.ssekms_key_id == @kms_key && object.bucket_key_enabled,
           'Object inherited SSE-KMS, the configured key and S3 Bucket Keys')
  end

  def verify_policy_enforcement
    key = 'fixtures/denied.txt'
    @s3.put_object(bucket: @bucket, key: key, body: 'policy probe')
    @s3.get_object(bucket: @bucket, key: key)
    raise 'Bucket policy did not deny the test read'
  rescue Aws::S3::Errors::AccessDenied => e
    raise unless e.context.operation_name == :get_object

    puts 'Bucket policy denied the test read'
  end

  def cleanup
    @s3.head_bucket(bucket: @bucket, expected_bucket_owner: @account)
    @s3.list_object_versions(bucket: @bucket).each_page do |page|
      entries = page.versions + page.delete_markers
      entries.each do |entry|
        @s3.delete_object(bucket: @bucket, key: entry.key, version_id: entry.version_id, expected_bucket_owner: @account)
      end
    end
    @s3.delete_bucket(bucket: @bucket, expected_bucket_owner: @account)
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

# frozen_string_literal: true

require 'spec_helper'
require 'aws-sdk-s3'

describe 'aws_s3_bucket_encryption' do
  platform 'ubuntu', '24.04'
  step_into :aws_s3_bucket_encryption

  let(:client) { Aws::S3::Client.new(region: 'eu-west-2', stub_responses: true) }
  let(:operations) { client.api_requests.map { |request| request[:operation_name] } }

  before do
    stubbed_client = client
    allow(Aws::S3::Client).to receive(:new).and_return(stubbed_client)
  end

  let(:algorithm) { 'aws:kms' }
  let(:key_arn) { 'arn:aws:kms:eu-west-2:123456789012:key/12345678-1234-1234-1234-123456789012' }
  let(:bucket_keys) { true }
  let(:kms_rule) do
    { apply_server_side_encryption_by_default: { sse_algorithm: 'aws:kms', kms_master_key_id: key_arn }, bucket_key_enabled: true }
  end

  def converge_encryption
    requested_algorithm = algorithm
    key = key_arn
    use_bucket_keys = bucket_keys
    chef_runner_instance.converge_block do
      aws_s3_bucket_encryption 'app-config' do
        region 'eu-west-2'
        algorithm requested_algorithm
        kms_key_arn key if key
        bucket_key_enabled use_bucket_keys
      end
    end
  end

  it 'configures SSE-KMS and Bucket Keys and skips a matching second converge' do
    existing = { server_side_encryption_configuration: { rules: [kms_rule.merge(bucket_key_enabled: false)] } }
    matching = { server_side_encryption_configuration: { rules: [kms_rule] } }
    client.stub_responses(:get_bucket_encryption, [existing, matching])

    converge_encryption
    converge_encryption

    expect(operations).to eq(%i(get_bucket_encryption put_bucket_encryption get_bucket_encryption))
    expect(client.api_requests[1][:params]).to include(bucket: 'app-config', server_side_encryption_configuration: { rules: [kms_rule] })
  end

  it 'sets encryption when no configuration exists' do
    client.stub_responses(:get_bucket_encryption, 'ServerSideEncryptionConfigurationNotFoundError')

    converge_encryption

    expect(operations).to eq(%i(get_bucket_encryption put_bucket_encryption))
  end

  it 'propagates access denial without changing encryption' do
    client.stub_responses(:get_bucket_encryption, 'AccessDenied')

    expect { converge_encryption }.to raise_error(Aws::S3::Errors::AccessDenied)
    expect(operations).to eq([:get_bucket_encryption])
  end

  context 'with the AWS-managed S3 key' do
    let(:key_arn) { nil }

    it 'omits the key ID and skips a write when the default encryption already matches' do
      rule = { apply_server_side_encryption_by_default: { sse_algorithm: 'aws:kms' }, bucket_key_enabled: true }
      configuration = { rules: [rule] }
      client.stub_responses(:get_bucket_encryption, [
                              'ServerSideEncryptionConfigurationNotFoundError',
                              { server_side_encryption_configuration: configuration },
                            ])

      converge_encryption
      converge_encryption

      expect(operations).to eq(%i(get_bucket_encryption put_bucket_encryption get_bucket_encryption))
      expect(client.api_requests[1][:params][:server_side_encryption_configuration]).to eq(configuration)
    end
  end

  context 'with SSE-S3' do
    let(:algorithm) { 'AES256' }
    let(:key_arn) { nil }
    let(:bucket_keys) { false }

    it 'treats omitted Bucket Key settings as disabled' do
      client.stub_responses(:get_bucket_encryption, server_side_encryption_configuration: {
                              rules: [{ apply_server_side_encryption_by_default: { sse_algorithm: 'AES256' } }],
                            })

      converge_encryption

      expect(operations).to eq([:get_bucket_encryption])
    end

    context 'with Bucket Keys enabled' do
      let(:bucket_keys) { true }

      it 'rejects the incompatible combination before contacting S3' do
        expect { converge_encryption }.to raise_error(Chef::Exceptions::ValidationFailed, /require the aws:kms/)
        expect(operations).to be_empty
      end
    end
  end
end

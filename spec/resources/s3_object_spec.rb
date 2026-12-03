# frozen_string_literal: true

require 'spec_helper'
require 'aws-sdk-s3'
require 'tempfile'

describe 'aws_s3_object' do
  platform 'ubuntu', '24.04'
  step_into :aws_s3_object

  let(:client) { Aws::S3::Client.new(region: 'eu-west-2', stub_responses: true) }
  let(:source_file) { Tempfile.new('aws-s3-object') }
  let(:source_path) { source_file.path }
  let(:kms_key) { nil }
  let(:key_arn) { 'arn:aws:kms:eu-west-2:123456789012:key/12345678-1234-1234-1234-123456789012' }
  let(:checksum) { Digest::SHA256.hexdigest('configuration') }
  let(:requests) { client.api_requests.map { |request| request.values_at(:operation_name, :params) } }

  before do
    stubbed_client = client
    allow(Aws::S3::Client).to receive(:new).and_return(stubbed_client)
    File.binwrite(source_file.path, 'configuration')
  end

  after { source_file.close! }

  def converge_upload
    path = source_path
    encryption_key = kms_key
    chef_runner_instance.converge_block do
      aws_s3_object 'nodes/config.json' do
        bucket 'app-config'
        source path
        region 'eu-west-2'
        kms_key_arn encryption_key if encryption_key
        action :put
      end
    end
  end

  it 'uploads a missing object and skips the second converge with the stored checksum' do
    client.stub_responses(:head_object, ['NotFound', { metadata: { 'sous-chefs-sha256' => checksum } }])
    client.stub_responses(:put_object, lambda do |context|
      expect(context.params[:body].read).to eq('configuration')
      {}
    end)

    converge_upload
    converge_upload

    expect(requests.map(&:first)).to eq(%i(head_object put_object head_object))
    expect(requests[1].last).to include(bucket: 'app-config', key: 'nodes/config.json',
                                        content_md5: Digest::MD5.base64digest('configuration'),
                                        metadata: { 'sous-chefs-sha256' => checksum })
    expect(requests[1].last).not_to have_key(:server_side_encryption)
  end

  it 'uploads when the local file changes' do
    old_checksum = checksum
    File.binwrite(source_file.path, 'updated value')
    client.stub_responses(:head_object, metadata: { 'sous-chefs-sha256' => old_checksum })

    converge_upload

    expect(requests.last.first).to eq(:put_object)
    expect(requests.last.last[:metadata]).to eq('sous-chefs-sha256' => Digest::SHA256.hexdigest('updated value'))
  end

  it 'surfaces access denial without attempting a write' do
    client.stub_responses(:head_object, 'Forbidden')

    expect { converge_upload }.to raise_error(Aws::S3::Errors::Forbidden)
    expect(requests.map(&:first)).to eq([:head_object])
  end

  it 'does not write in why-run mode' do
    allow(Chef::Config).to receive(:[]).and_call_original
    allow(Chef::Config).to receive(:[]).with(:why_run).and_return(true)
    client.stub_responses(:head_object, 'NotFound')

    converge_upload

    expect(requests.map(&:first)).to eq([:head_object])
  end

  context 'with a KMS key' do
    let(:kms_key) { key_arn }

    it 'uploads when encryption differs and skips once the requested key matches' do
      metadata = { 'sous-chefs-sha256' => checksum }
      client.stub_responses(:head_object, [
                              { metadata: metadata, server_side_encryption: 'AES256' },
                              { metadata: metadata, server_side_encryption: 'aws:kms', ssekms_key_id: key_arn },
                            ])

      converge_upload
      converge_upload

      expect(requests.map(&:first)).to eq(%i(head_object put_object head_object))
      expect(requests[1].last).to include(server_side_encryption: 'aws:kms', ssekms_key_id: key_arn)
    end
  end

  context 'with :delete' do
    let(:version) { nil }

    def converge_delete
      target_version = version
      chef_runner_instance.converge_block do
        aws_s3_object 'nodes/config.json' do
          bucket 'app-config'
          region 'eu-west-2'
          version_id target_version if target_version
          action :delete
        end
      end
    end

    it 'deletes the current key and skips a repeat delete when absent' do
      client.stub_responses(:head_object, [{}, 'NotFound'])
      converge_delete
      converge_delete
      expect(requests.map(&:first)).to eq(%i(head_object delete_object head_object))
      expect(requests[1].last).to eq(bucket: 'app-config', key: 'nodes/config.json')
    end

    it 'propagates access denial without deleting' do
      client.stub_responses(:head_object, 'Forbidden')
      expect { converge_delete }.to raise_error(Aws::S3::Errors::Forbidden)
      expect(requests.map(&:first)).to eq([:head_object])
    end

    context 'with an explicit version' do
      let(:version) { 'old-release' }

      it 'finds an exact version on a later page, including a delete marker' do
        client.stub_responses(:list_object_versions, [
                                { versions: [{ key: 'nodes/config.json.other', version_id: version }], is_truncated: true, next_key_marker: 'next' },
                                { delete_markers: [{ key: 'nodes/config.json', version_id: version }], is_truncated: false },
                              ])
        converge_delete
        expect(requests.map(&:first)).to eq(%i(list_object_versions list_object_versions delete_object))
        expect(requests[2].last).to eq(bucket: 'app-config', key: 'nodes/config.json', version_id: version)
      end

      it 'skips deletion when the exact version is absent' do
        client.stub_responses(:list_object_versions, versions: [{ key: 'nodes/config.json.other', version_id: version }])
        converge_delete
        expect(requests.map(&:first)).to eq([:list_object_versions])
      end
    end
  end
end

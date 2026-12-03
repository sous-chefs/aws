# frozen_string_literal: true

require 'spec_helper'
require 'aws-sdk-s3'
require 'tempfile'

describe 'aws_s3_file' do
  step_into :aws_s3_file
  platform 'ubuntu', '24.04'

  let(:client) { Aws::S3::Client.new(region: 'us-east-1', stub_responses: true) }
  let(:local_file) { Tempfile.new('aws-s3-file') }
  let(:requested_version) { nil }

  before do
    stubbed_client = client
    allow(Aws::S3::Client).to receive(:new).and_return(stubbed_client)
    File.write(local_file.path, 'unchanged')
  end

  after { local_file.close! }

  def converge_file
    local_path = local_file.path
    version = requested_version
    chef_runner.converge_block do
      aws_s3_file local_path do
        bucket 'example-bucket'
        remote_path 'app.conf'
        region 'us-east-1'
        mode '0600'
        owner 'root'
        version_id version if version
      end
    end
  end

  it 'delegates content and metadata convergence to remote_file' do
    expect(converge_file).to create_remote_file(local_file.path).with(mode: '0600', owner: 'root', sensitive: true)
    expect(client.api_requests.map { |request| request[:operation_name] }).to eq(%i(head_object get_object head_object))
  end

  it 'does not write the signed URL to the cookbook debug log' do
    allow(Chef::Log).to receive(:debug).and_call_original
    converge_file
    expect(Chef::Log).not_to have_received(:debug).with(/X-Amz-Signature/i)
  end

  context 'with an explicit version' do
    let(:requested_version) { 'release+one/=' }

    it 'includes the exact version in the signed download request' do
      url = converge_file.find_resource(:remote_file, local_file.path).source.first
      expect(URI.decode_www_form(URI.parse(url).query).to_h).to include('versionId' => requested_version)
    end

    it 'reuses the local checksum only when the exact remote version and local content match' do
      Dir.mktmpdir do |cache_root|
        allow(Chef::Config).to receive(:[]).and_call_original
        allow(Chef::Config).to receive(:[]).with(:file_cache_path).and_return(cache_root)
        key = JSON.generate(['us-east-1', 'example-bucket', 'app.conf', requested_version, local_file.path])
        record = { identity: ['"opaque"', requested_version, 9, nil], sha256: Digest::SHA256.hexdigest('unchanged') }
        File.write(File.join(cache_root, "aws-s3-file-#{Digest::SHA256.hexdigest(key)}.json"), JSON.generate(record))
        client.stub_responses(:head_object, etag: '"opaque"', version_id: requested_version, content_length: 9)

        expect(converge_file).to create_remote_file(local_file.path).with(checksum: record[:sha256], mode: '0600', owner: 'root')
        expect(client.api_requests.first[:params]).to include(version_id: requested_version)
      end
    end
  end
end

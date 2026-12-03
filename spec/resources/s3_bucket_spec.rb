# frozen_string_literal: true

require 'spec_helper'
require 'aws-sdk-s3'

describe 'aws_s3_bucket' do
  step_into :aws_s3_bucket
  platform 'ubuntu', '24.04'

  let(:client) { Aws::S3::Client.new(region: 'us-east-1', stub_responses: true) }
  let(:versioning_setting) { nil }
  let(:requests) { client.api_requests.map { |request| request.values_at(:operation_name, :params) } }

  before do
    stubbed_client = client
    allow(Aws::S3::Client).to receive(:new).and_return(stubbed_client)
  end

  def converge_bucket
    setting = versioning_setting
    chef_runner_instance.converge_block do
      aws_s3_bucket 'example-bucket' do
        region 'us-east-1'
        versioning setting unless setting.nil?
      end
    end
  end

  it 'leaves existing versioning alone when omitted' do
    converge_bucket
    expect(requests.map(&:first)).to eq([:head_bucket])
  end

  context 'when enabling versioning' do
    let(:versioning_setting) { true }

    it 'enables versioning during bucket creation and skips the write on repeat converge' do
      client.stub_responses(:head_bucket, [{ status_code: 404, headers: {}, body: '' }, {}, {}])
      client.stub_responses(:get_bucket_versioning, status: 'Enabled')
      converge_bucket
      converge_bucket

      expect(requests.map(&:first)).to eq(%i(head_bucket create_bucket head_bucket put_bucket_versioning head_bucket get_bucket_versioning))
      expect(requests[3].last[:versioning_configuration]).to eq(status: 'Enabled')
    end
  end

  context 'when turning versioning off' do
    let(:versioning_setting) { false }

    it 'suspends versioning and skips the write when already suspended' do
      client.stub_responses(:get_bucket_versioning, [{ status: 'Enabled' }, { status: 'Suspended' }])
      converge_bucket
      converge_bucket

      writes = requests.select { |operation, _| operation == :put_bucket_versioning }
      expect(writes.length).to eq(1)
      expect(writes.first.last).to include(bucket: 'example-bucket', versioning_configuration: { status: 'Suspended' })
    end

    it 'leaves a never-versioned bucket alone' do
      client.stub_responses(:get_bucket_versioning, {})
      converge_bucket
      expect(requests.map(&:first)).to eq(%i(head_bucket get_bucket_versioning))
    end
  end
end

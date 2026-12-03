# frozen_string_literal: true

require 'spec_helper'
require 'aws-sdk-s3'

describe 'aws_s3_public_access_block' do
  platform 'ubuntu', '24.04'
  step_into :aws_s3_public_access_block

  let(:client) { Aws::S3::Client.new(region: 'eu-west-2', stub_responses: true) }
  let(:operations) { client.api_requests.map { |request| request[:operation_name] } }
  let(:settings) do
    { block_public_acls: true, ignore_public_acls: true, block_public_policy: true, restrict_public_buckets: true }
  end

  before do
    stubbed_client = client
    allow(Aws::S3::Client).to receive(:new).and_return(stubbed_client)
  end

  recipe do
    aws_s3_public_access_block 'app-config' do
      region 'eu-west-2'
    end
  end

  it 'sets all four protections when none are configured' do
    client.stub_responses(:get_public_access_block, 'NoSuchPublicAccessBlockConfiguration')

    chef_run

    expect(operations).to eq(%i(get_public_access_block put_public_access_block))
    expect(client.api_requests.last[:params]).to include(bucket: 'app-config', public_access_block_configuration: settings)
  end

  it 'updates existing settings that differ' do
    client.stub_responses(:get_public_access_block, public_access_block_configuration: settings.merge(ignore_public_acls: false))

    chef_run

    expect(operations.last).to eq(:put_public_access_block)
  end

  it 'skips the write when all settings match' do
    client.stub_responses(:get_public_access_block, public_access_block_configuration: settings)

    chef_run

    expect(operations).to eq([:get_public_access_block])
  end

  it 'propagates access denial without writing' do
    client.stub_responses(:get_public_access_block, 'AccessDenied')

    expect { chef_run }.to raise_error(Aws::S3::Errors::AccessDenied)
    expect(operations).to eq([:get_public_access_block])
  end
end

# frozen_string_literal: true

require 'spec_helper'
require 'aws-sdk-ec2'

describe 'aws_resource_tag' do
  step_into :aws_resource_tag
  platform 'ubuntu', '24.04'

  let(:client) { Aws::EC2::Client.new(region: 'us-west-2', stub_responses: true) }
  let(:ids) { %w(vol-1234abcd i-123456789abcdef01) }
  let(:writes) { client.api_requests.reject { |r| r[:operation_name] == :describe_tags }.map { |r| r.values_at(:operation_name, :params) } }

  before do
    allow(Aws::EC2::Client).to receive(:new).and_return(client)
    client.stub_responses(:describe_tags,
                          { tags: [{ resource_id: ids.first, key: 'Owner', value: 'ops' }], next_token: 'more' },
                          { tags: [{ resource_id: ids.last, key: 'Env', value: 'dev' }] })
  end

  def apply_tags(mode, targets = ids, desired = { 'Env' => 'dev', 'aws:system' => 'ignore' })
    chef_runner_instance.converge_block do
      aws_resource_tag 'fleet' do
        region 'us-west-2'
        resource_id targets
        tags desired
        action mode
      end
    end
  end

  it 'updates only changed keys per unique target across pages' do
    apply_tags(:update, ids + ids)
    expect(client.api_requests.first[:params][:filters].first[:values]).to eq(ids)
    expect(writes).to eq([[:create_tags, { resources: [ids.first], tags: [{ key: 'Env', value: 'dev' }] }]])
  end

  it 'adds missing tags without replacing an existing value' do
    apply_tags(:add, ids, 'Env' => 'prod')
    expect(writes).to eq([[:create_tags, { resources: [ids.first], tags: [{ key: 'Env', value: 'prod' }] }]])
  end

  it 'deletes only matching values' do
    apply_tags(:remove, ids, 'Owner' => 'other', 'Env' => 'dev')
    expect(writes).to eq([[:delete_tags, { resources: [ids.last], tags: [{ key: 'Env', value: 'dev' }] }]])
  end

  it 'force removes existing keys regardless of value' do
    apply_tags(:force_remove, ids, 'Owner' => 'other')
    expect(writes).to eq([[:delete_tags, { resources: [ids.first], tags: [{ key: 'Owner' }] }]])
  end

  it 'skips reserved keys and unchanged single targets' do
    apply_tags(:update, ids.last)
    expect(writes).to be_empty
  end

  it 'rejects a malformed target before any request' do
    expect { apply_tags(:update, ids + ['vol-1234abcd-extra']) }.to raise_error(/must contain/)
    expect(client.api_requests).to be_empty
  end
end

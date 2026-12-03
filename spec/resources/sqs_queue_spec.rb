# frozen_string_literal: true

require 'spec_helper'
require 'aws-sdk-sqs'

describe 'aws_sqs_queue' do
  platform 'ubuntu', '24.04'
  step_into :aws_sqs_queue

  let(:client) { Aws::SQS::Client.new(region: 'us-west-2', stub_responses: true) }
  let(:url) { 'https://sqs.us-west-2.amazonaws.com/123456789012/orders.fifo' }
  let(:requests) { client.api_requests.map { |request| request.values_at(:operation_name, :params) } }

  before do
    stubbed_client = client
    allow(Aws::SQS::Client).to receive(:new).and_return(stubbed_client)
  end

  def converge_queue(name = 'orders.fifo', **properties)
    chef_runner_instance.converge_block do
      aws_sqs_queue name do
        region 'us-west-2'
        properties.each { |property, value| public_send(property, value) }
      end
    end
  end

  it 'creates a FIFO queue with the explicitly supplied settings' do
    client.stub_responses(:get_queue_url, 'QueueDoesNotExist')

    converge_queue(visibility_timeout: 60, content_based_deduplication: false)

    expect(requests.last).to eq([:create_queue, {
                                  queue_name: 'orders.fifo',
                                  attributes: { 'FifoQueue' => 'true', 'VisibilityTimeout' => '60', 'ContentBasedDeduplication' => 'false' },
                                }])
  end

  it 'updates only changed settings on an existing queue' do
    client.stub_responses(:get_queue_url, queue_url: url)
    client.stub_responses(:get_queue_attributes, attributes: { 'VisibilityTimeout' => '30', 'DelaySeconds' => '10' })

    converge_queue(visibility_timeout: 60)

    expect(requests.last).to eq([:set_queue_attributes, { queue_url: url, attributes: { 'VisibilityTimeout' => '60' } }])
  end

  it 'rejects FIFO-only settings on a standard queue' do
    expect { converge_queue('orders', content_based_deduplication: false) }.to raise_error(ArgumentError, /FIFO queue settings/)
    expect(requests).to be_empty
  end

  it 'skips deletion when the queue is absent' do
    client.stub_responses(:get_queue_url, 'NonExistentQueue')

    converge_queue(action: :delete)

    expect(requests.map(&:first)).to eq([:get_queue_url])
  end

  it 'surfaces access errors without attempting to create a replacement' do
    client.stub_responses(:get_queue_url, 'AccessDenied')

    expect { converge_queue }.to raise_error(Aws::SQS::Errors::AccessDenied)
    expect(requests.map(&:first)).to eq([:get_queue_url])
  end

  it 'skips policy writes when the JSON documents match' do
    client.stub_responses(:get_queue_url, queue_url: url)
    client.stub_responses(:get_queue_attributes, attributes: { 'Policy' => '{"Statement":[],"Version":"2012-10-17"}' })

    converge_queue(policy: { Version: '2012-10-17', Statement: [] })

    expect(requests.map(&:first)).to eq(%i(get_queue_url get_queue_attributes))
  end

  it 'clears the policy and removes obsolete tags before writing replacements' do
    client.stub_responses(:get_queue_url, queue_url: url)
    client.stub_responses(:get_queue_attributes, attributes: { 'Policy' => '{"Statement":[]}' })
    client.stub_responses(:list_queue_tags, tags: { 'Previous' => 'tag', 'aws:managed' => 'system' })

    converge_queue(policy: :none, tags: { 'Replacement' => 'tag' })

    expect(requests.last(4)).to eq([
                                     [:set_queue_attributes, { queue_url: url, attributes: { 'Policy' => '' } }],
                                     [:list_queue_tags, { queue_url: url }],
                                     [:untag_queue, { queue_url: url, tag_keys: ['Previous'] }],
                                     [:tag_queue, { queue_url: url, tags: { 'Replacement' => 'tag' } }],
                                   ])
  end

  it 'validates replacement tags before making any AWS calls' do
    [{ 'Replacement' => 123 }, { 'aws:replacement' => 'tag' }, { 'Replacement' => 'aws:tag' }].each do |tags|
      expect { converge_queue(tags: tags, policy: :none) }.to raise_error(ArgumentError, /SQS queue tags/)
    end
    expect(requests).to be_empty
  end

  it 'clears a KMS key when switching to SQS-managed encryption' do
    client.stub_responses(:get_queue_url, queue_url: url)
    client.stub_responses(:get_queue_attributes, attributes: { 'KmsMasterKeyId' => 'alias/aws/sqs', 'SqsManagedSseEnabled' => 'false' })

    converge_queue(encryption: :sqs)

    expect(requests.last).to eq([:set_queue_attributes, {
                                  queue_url: url,
                                  attributes: { 'SqsManagedSseEnabled' => 'true', 'KmsMasterKeyId' => '' },
                                }])
  end

  it 'rejects KMS settings without KMS encryption' do
    expect { converge_queue(encryption: :sqs, kms_master_key_id: 'alias/aws/sqs') }.to raise_error(ArgumentError, /KMS settings/)
    expect(requests).to be_empty
  end

  it 'accepts equivalent redrive settings returned with a string receive count' do
    attributes = {
      'RedrivePolicy' => '{"maxReceiveCount":"5","deadLetterTargetArn":"arn:aws:sqs:us-west-2:123456789012:orders-dlq.fifo"}',
    }
    client.stub_responses(:get_queue_url, queue_url: url)
    client.stub_responses(:get_queue_attributes, attributes: attributes)

    converge_queue(redrive_policy: { deadLetterTargetArn: 'arn:aws:sqs:us-west-2:123456789012:orders-dlq.fifo', maxReceiveCount: 5 })

    expect(requests.map(&:first)).to eq(%i(get_queue_url get_queue_attributes))
  end

  it 'rejects a blank key instead of disabling encryption' do
    expect { converge_queue(encryption: :kms, kms_master_key_id: '') }.to raise_error(ArgumentError, /KMS key identifier/)
    expect(requests).to be_empty
  end
end

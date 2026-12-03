# frozen_string_literal: true

require 'aws-sdk-sqs'
require ENV.fetch('AWS_INTEGRATION_HARNESS')

prefix = ENV.fetch('SQS_CONTRACT_PREFIX')
phase = ENV.fetch('SQS_CONTRACT_PHASE')
sqs = Aws::SQS::Client.new(region: 'us-west-2', **AwsIntegration.emulator_options)

control 'sqs-lifecycle' do
  [prefix, "#{prefix}.fifo"].each do |name|
    if phase == 'delete'
      describe name do
        it 'is absent' do
          expect do
            sqs.get_queue_url(queue_name: name)
          rescue Aws::SQS::Errors::QueueDoesNotExist, Aws::SQS::Errors::NonExistentQueue
            nil
          end.to be_nil
        end
      end
    else
      queue_url = sqs.get_queue_url(queue_name: name).queue_url
      describe name do
        subject { sqs.get_queue_attributes(queue_url: queue_url, attribute_names: ['All']).attributes }
        its(['VisibilityTimeout']) { should eq(phase == 'create' ? '45' : '90') }
        its(['DelaySeconds']) { should eq '1' }
        its(['MessageRetentionPeriod']) { should eq '86400' }
        its(['MaximumMessageSize']) { should eq '32768' }
        its(['ReceiveMessageWaitTimeSeconds']) { should eq '5' }
        if name.end_with?('.fifo')
          its(['FifoQueue']) { should eq 'true' }
          its(['ContentBasedDeduplication']) { should eq(phase == 'create' ? 'true' : 'false') }
          its(['DeduplicationScope']) { should eq(phase == 'create' ? 'queue' : 'messageGroup') }
          its(['FifoThroughputLimit']) { should eq(phase == 'create' ? 'perQueue' : 'perMessageGroupId') }
        end
      end
    end
  end
end

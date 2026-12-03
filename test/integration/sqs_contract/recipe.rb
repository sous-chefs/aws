# frozen_string_literal: true

prefix = ENV.fetch('SQS_CONTRACT_PREFIX')
phase = ENV.fetch('SQS_CONTRACT_PHASE')

[prefix, "#{prefix}.fifo"].each do |name|
  aws_sqs_queue name do
    region 'us-west-2'
    visibility_timeout phase == 'create' ? 45 : 90 unless phase == 'preserve'
    delay_seconds 1 if phase == 'create'
    message_retention_period 86_400 if phase == 'create'
    maximum_message_size 32_768 if phase == 'create'
    receive_message_wait_time_seconds 5 if phase == 'create'
    if name.end_with?('.fifo') && phase != 'preserve'
      content_based_deduplication phase == 'create'
      deduplication_scope phase == 'create' ? 'queue' : 'messageGroup'
      fifo_throughput_limit phase == 'create' ? 'perQueue' : 'perMessageGroupId'
    end
    action(phase == 'delete' ? :delete : :create)
  end
end

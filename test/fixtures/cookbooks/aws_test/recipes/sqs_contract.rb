# frozen_string_literal: true

prefix = ENV.fetch('SQS_CONTRACT_PREFIX')
phase = ENV.fetch('SQS_CONTRACT_PHASE')
account = Aws::STS::Client.new(region: 'us-west-2').get_caller_identity.account

[prefix, "#{prefix}.fifo"].each do |name|
  dead_letter = name.sub(/(?:\.fifo)?\z/) { |suffix| "-dlq#{suffix}" }
  arn_prefix = "arn:aws:sqs:us-west-2:#{account}"

  unless phase == 'delete'
    aws_sqs_queue dead_letter do
      region 'us-west-2'
      redrive_allow_policy({ redrivePermission: 'byQueue', sourceQueueArns: ["#{arn_prefix}:#{name}"] }) if phase == 'update'
      redrive_allow_policy :none if phase == 'reset'
    end
  end

  aws_sqs_queue name do
    region 'us-west-2'
    visibility_timeout phase == 'create' ? 45 : 90 if %w(create update).include?(phase)
    delay_seconds 1 if phase == 'create'
    message_retention_period 86_400 if phase == 'create'
    maximum_message_size 32_768 if phase == 'create'
    receive_message_wait_time_seconds 5 if phase == 'create'
    if name.end_with?('.fifo') && %w(create update).include?(phase)
      content_based_deduplication phase == 'create'
      deduplication_scope phase == 'create' ? 'queue' : 'messageGroup'
      fifo_throughput_limit phase == 'create' ? 'perQueue' : 'perMessageGroupId'
    end
    if %w(create update).include?(phase)
      policy({
               Version: '2012-10-17',
               Statement: [{
                 Effect: 'Allow',
                 Principal: { AWS: "arn:aws:iam::#{account}:root" },
                 Action: phase == 'create' ? 'sqs:SendMessage' : 'sqs:GetQueueAttributes',
                 Resource: "arn:aws:sqs:us-west-2:#{account}:#{name}",
               }],
             })
      tags(phase == 'create' ? { 'Suite' => 'sqs', 'Initial' => 'yes' } : { 'Suite' => 'updated' })
    elsif phase == 'reset'
      policy :none
      tags({})
    end
    case phase
    when 'create'
      encryption :sqs
      redrive_policy({ deadLetterTargetArn: "#{arn_prefix}:#{dead_letter}", maxReceiveCount: 4 })
    when 'update'
      encryption :kms
      kms_master_key_id 'alias/aws/sqs'
      kms_data_key_reuse_period_seconds 180
      redrive_policy({ deadLetterTargetArn: "#{arn_prefix}:#{dead_letter}", maxReceiveCount: 6 })
    when 'reencrypt'
      encryption :sqs
    when 'reset'
      encryption :none
      redrive_policy :none
    end
    action(phase == 'delete' ? :delete : :create)
  end

  next unless phase == 'delete'
  aws_sqs_queue dead_letter do
    region 'us-west-2'
    action :delete
  end
end

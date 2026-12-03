# aws_sqs_queue

Use `:create` to create or update a queue and `:delete` to delete it.
A queue name ending in `.fifo` creates a FIFO queue. Other names create
standard queues. Deleting a queue also deletes the messages it contains.

Set `visibility_timeout`, `delay_seconds`, `message_retention_period`,
`maximum_message_size` (bytes), and `receive_message_wait_time_seconds` to
manage queue settings. Time values are in seconds. For FIFO queues, you can
also set `content_based_deduplication`, `deduplication_scope`, and
`fifo_throughput_limit`. Omitted values preserve settings on existing queues
and use AWS defaults on creation.

```ruby
aws_sqs_queue 'orders.fifo' do
  region 'us-west-2'
  visibility_timeout 60
  content_based_deduplication true
end
```

## Policy and tags

Set `policy` to the complete access policy as a Ruby hash or a JSON string.
Use `:none` to remove the policy. Set `tags` to the complete desired tag map
or `{}` to remove all tags. Omit either property to preserve it.

## Encryption

Set `encryption` to `:sqs` for SQS-managed keys, `:kms` for KMS, or `:none`
to disable encryption for new messages. KMS mode defaults to `alias/aws/sqs`
and accepts `kms_master_key_id` and `kms_data_key_reuse_period_seconds`.
Omit encryption to preserve it on an existing queue or use the AWS default
when creating one.

## Dead-letter queues

Create the dead-letter queue before setting the source queue's
`redrive_policy`. Both queues must use the same type. Configure the
dead-letter queue's `redrive_allow_policy` once the source queue exists.
Specify `allowAll`, `denyAll`, or `byQueue` with up to ten source queue ARNs.
Use `:none` to detach a dead-letter queue from its source or to reset the
dead-letter queue's allow policy to `allowAll`. Omit either setting to
preserve it.

```ruby
account = '123456789012'
region = 'us-west-2'
queue_arn = "arn:aws:sqs:#{region}:#{account}:orders"

aws_sqs_queue 'orders-dlq' do
  region region
end

aws_sqs_queue 'orders' do
  region region
  redrive_policy({
    deadLetterTargetArn: "#{queue_arn}-dlq",
    maxReceiveCount: 5,
  })
end

aws_sqs_queue 'restrict-orders-dlq' do
  queue_name 'orders-dlq'
  region region
  redrive_allow_policy({
    redrivePermission: 'byQueue',
    sourceQueueArns: [queue_arn],
  })
end
```

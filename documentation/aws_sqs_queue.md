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

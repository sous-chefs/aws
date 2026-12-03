# frozen_string_literal: true

require 'English'
require 'securerandom'

abort 'Live mode requires AWS_SQS_TEST_LIVE=1' unless ENV['AWS_SQS_TEST_LIVE'] == '1'

gem 'aws-sdk-core', '~> 3.126.2'
gem 'aws-sdk-sqs', '~> 1.47.0'
require 'aws-sdk-sqs'

region = 'us-west-2'
account = ENV.fetch('AWS_SQS_TEST_ACCOUNT')
abort 'Unexpected AWS account' unless Aws::STS::Client.new(region: region).get_caller_identity.account == account

client = Aws::SQS::Client.new(region: region)
name = "sous-chefs-sqs-live-#{SecureRandom.hex(12)}"
url = client.create_queue(queue_name: name, tags: { 'Suite' => 'legacy', 'Initial' => 'yes' }).queue_url
begin
  sleep 1 # SQS requires a delay after creating a queue.
  client.untag_queue(queue_url: url, tag_keys: ['Initial'])
  client.tag_queue(queue_url: url, tags: { 'Suite' => 'updated' })

  deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 60
  until client.list_queue_tags(queue_url: url).tags == { 'Suite' => 'updated' }
    raise 'Updated SQS tags did not propagate' if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline

    sleep 2
  end
  puts 'Legacy SDK created, removed and updated queue tags'
ensure
  original_error = $ERROR_INFO
  begin
    client.delete_queue(queue_url: url)
  rescue StandardError => e
    raise unless original_error

    warn "Could not delete #{name}: #{e.message}"
  end
end

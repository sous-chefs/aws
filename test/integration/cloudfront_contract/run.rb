# frozen_string_literal: true

require 'securerandom'
require 'tmpdir'
require_relative '../aws_emulator/harness'

abort 'Usage: run.rb emulator' unless ARGV == ['emulator']

Dir.mktmpdir('cloudfront-contract-') do |workspace|
  env = { 'CLOUDFRONT_CONTRACT_NAME' => "sous-chefs-cloudfront-#{SecureRandom.hex(6)}" }
  harness = AwsIntegration::Harness.new(__dir__, File.realpath(workspace), recipe: 'aws_test::cloudfront_contract', emulator: true, service: 'cloudfront')
  removed = env.merge('CLOUDFRONT_CONTRACT_PHASE' => 'delete')
  begin
    %w(create update).each do |phase|
      current = env.merge('CLOUDFRONT_CONTRACT_PHASE' => phase)
      harness.converge(current)
      harness.converge(current, unchanged: true)
      harness.verify('distribution-configured', current)
    end
  ensure
    harness.converge(removed)
  end
  harness.converge(removed, unchanged: true)
  harness.verify('distribution-deleted', removed)
end

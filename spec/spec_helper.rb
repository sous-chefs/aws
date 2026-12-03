# frozen_string_literal: true

require 'chefspec'
require 'fileutils'
require 'tmpdir'

RSpec.configure do |config|
  # Both cookbooks are local; specs must not resolve dependencies over the network.
  cookbook_path = Dir.mktmpdir('aws-chefspec-cookbooks-')
  source = File.expand_path('..', __dir__)
  cookbook = File.join(cookbook_path, 'aws')
  FileUtils.mkdir_p(cookbook)
  %w(libraries resources).each { |entry| FileUtils.cp_r(File.join(source, entry), cookbook) }
  # ChefSpec uses the SDK selected by the test runtime, independently of the cookbook's runtime pins.
  metadata = File.readlines(File.join(source, 'metadata.rb')).reject { |line| line.start_with?('gem ') }.join
  File.write(File.join(cookbook, 'metadata.rb'), metadata)
  File.symlink(File.expand_path('../test/fixtures/cookbooks/aws_test', __dir__), File.join(cookbook_path, 'aws_test'))
  config.cookbook_path = cookbook_path
  config.after(:suite) { FileUtils.remove_entry(cookbook_path) }
  config.color = true               # Use color in STDOUT
  config.formatter = :documentation # Use the specified formatter
  config.log_level = :error         # Avoid deprecation notice SPAM
end

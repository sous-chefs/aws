# frozen_string_literal: true

require 'aws-sdk-core'
require 'fileutils'
require 'open3'
require 'uri'

module AwsIntegration
  def self.emulator_options
    endpoint = URI.parse(ENV.fetch('AWS_EMULATOR_ENDPOINT'))
    unless endpoint.scheme == 'https' && endpoint.host == '127.0.0.1'
      raise 'AWS Emulator requires an HTTPS loopback endpoint'
    end

    {
      endpoint: endpoint.to_s,
      ssl_ca_bundle: ENV.fetch('AWS_EMULATOR_CA'),
      credentials: Aws::SharedCredentials.new(path: ENV.fetch('AWS_EMULATOR_CREDENTIALS'), profile_name: 'default').credentials,
    }
  end

  class Harness
    def initialize(suite, workspace, emulator:, service:, sdk_options: {})
      @suite = suite
      @emulator = emulator
      @services = service.is_a?(Hash) ? service : { service => service.to_sym }
      @sdk_options = sdk_options
      @workspace = workspace
      @env = {
        'AWS_COOKBOOK_STUB_RESPONSES' => nil,
        'CHEF_LICENSE' => 'accept-no-persist',
        'AWS_INTEGRATION_HARNESS' => File.expand_path(__FILE__),
      }
      if emulator
        credentials = AwsIntegration.emulator_options.fetch(:credentials)
        raise 'Missing emulator credentials' unless credentials.set?

        @env.merge!(
          'AWS_ACCESS_KEY_ID' => credentials.access_key_id,
          'AWS_SECRET_ACCESS_KEY' => credentials.secret_access_key,
          'AWS_SESSION_TOKEN' => nil,
          'SSL_CERT_FILE' => ENV.fetch('AWS_EMULATOR_CA')
        )
      end
      prepare_chef
    end

    def converge(env, unchanged: false)
      output, status = Open3.capture2e(@env.merge(env), ENV.fetch('AWS_INTEGRATION_CHEF_CLIENT', 'chef-client'),
                                     '-z', '--no-listen', '-c', @config, '-o', 'recipe[aws_integration]')
      puts output.gsub(%r{(https?://[^\s?]+)\?[^\s]+}, '\1?[redacted]') unless status.success?
      raise 'Chef converge failed' unless status.success?
      raise 'Repeat converge made updates' if unchanged && !output.match?(%r{\b0/\d+ resources updated})

      puts "Chef converge passed#{' without updates' if unchanged}"
    end

    def verify(control, env)
      command = ENV.fetch('AWS_INTEGRATION_INSPEC', 'inspec')
      output, status = Open3.capture2e(@env.merge(env), command, 'exec', @suite, '--controls', control,
                                       '--chef-license', 'accept-no-persist', '--no-create-lockfile', '--reporter', 'cli')
      unless status.success?
        warn output.gsub(%r{(https?://[^\s?]+)\?[^\s]+}, '\1?[redacted]')
        raise "InSpec control failed: #{control}"
      end

      puts "InSpec: #{control}"
      puts output.lines.grep(/^(Profile|Test) Summary:/).map { |line| line.gsub(/\e\[[0-9;]*m/, '').strip }
    end

    private

    def prepare_chef
      repository = File.expand_path('../../..', __dir__)
      cookbooks = File.join(@workspace, 'cookbooks')
      aws_cookbook = File.join(cookbooks, 'aws')
      fixture = File.join(cookbooks, 'aws_integration')
      FileUtils.mkdir_p([aws_cookbook, File.join(fixture, 'recipes')])
      %w(resources libraries).each { |entry| FileUtils.cp_r(File.join(repository, entry), aws_cookbook) }
      # Exercise Workstation's SDK without reinstalling the cookbook's pinned gems.
      metadata = File.readlines(File.join(repository, 'metadata.rb')).reject { |line| line.start_with?('gem ') }.join
      File.write(File.join(aws_cookbook, 'metadata.rb'), metadata)
      File.write(File.join(fixture, 'metadata.rb'), "name 'aws_integration'\nversion '0.1.0'\ndepends 'aws'\n")
      FileUtils.cp(File.join(@suite, 'recipe.rb'), File.join(fixture, 'recipes', 'default.rb'))
      @config = File.join(@workspace, 'client.rb')
      config = <<~CHEF
        cookbook_path [#{cookbooks.inspect}]
        file_cache_path #{File.join(@workspace, 'cache').inspect}
        file_backup_path #{File.join(@workspace, 'backup').inspect}
        no_proxy '127.0.0.1,localhost'
      CHEF
      @services.each_key { |gem_name| config << "require #{"aws-sdk-#{gem_name}".inspect}\n" }
      if @emulator
        options = AwsIntegration.emulator_options.slice(:endpoint, :ssl_ca_bundle).merge(@sdk_options)
        @services.each_value { |service_name| config << "Aws.config[#{service_name.inspect}] = #{options.inspect}\n" }
      end
      extra_config = File.join(@suite, 'chef_config.rb')
      config << File.read(extra_config) if File.file?(extra_config)
      File.write(@config, config)
    end
  end
end

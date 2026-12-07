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
    def initialize(suite, workspace, recipe:, emulator:, service:, sdk_options: {}, chef_config: nil)
      @suite = suite
      @recipe = recipe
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
      prepare_chef(chef_config)
    end

    def converge(env, unchanged: false, hidden_values: [])
      output, status = Open3.capture2e(@env.merge(env), ENV.fetch('AWS_INTEGRATION_CHEF_CLIENT', 'chef-client'),
                                     '-z', '--no-listen', '-c', @config, '-o', "recipe[#{@recipe}]")
      raise 'Chef output exposed a fixture secret' if hidden_values.any? { |value| output.include?(value) }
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

    def prepare_chef(chef_config)
      repository = File.expand_path('../../..', __dir__)
      cookbooks = File.join(@workspace, 'cookbooks')
      fixture = File.join(repository, 'test', 'fixtures', 'cookbooks', 'aws_test')
      FileUtils.mkdir_p(cookbooks)
      File.symlink(repository, File.join(cookbooks, 'aws'))
      File.symlink(fixture, File.join(cookbooks, 'aws_test'))
      @config = File.join(@workspace, 'client.rb')
      config = <<~CHEF
        chef_repo_path #{@workspace.inspect}
        cookbook_path [#{cookbooks.inspect}]
        skip_gem_metadata_installation true
        file_cache_path #{File.join(@workspace, 'cache').inspect}
        file_backup_path #{File.join(@workspace, 'backup').inspect}
        no_proxy '127.0.0.1,localhost'
      CHEF
      @services.each_key { |gem_name| config << "require #{"aws-sdk-#{gem_name}".inspect}\n" }
      if @emulator
        options = AwsIntegration.emulator_options.slice(:endpoint, :ssl_ca_bundle).merge(@sdk_options)
        @services.each_value { |service_name| config << "Aws.config[#{service_name.inspect}] = #{options.inspect}\n" }
      end
      config << "require #{chef_config.inspect}\n" if chef_config
      File.write(@config, config)
    end
  end
end

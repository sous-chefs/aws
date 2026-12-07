# frozen_string_literal: true

provides :aws_secretsmanager_secret
unified_mode true

use '_partial/_aws_common'

include AwsCookbook::Ec2

property :secret_name, String, name_property: true
property :secret_string, String, required: [:create], sensitive: true
property :sensitive, [true, false], default: true

property :recovery_window_in_days, Integer, default: 30, callbacks: {
  'must be between 7 and 30 days' => ->(days) { (7..30).cover?(days) },
}

action :create do
  metadata = secret_metadata
  if metadata.nil?
    converge_by("create Secrets Manager secret #{new_resource.secret_name}") do
      secrets_manager.create_secret(name: new_resource.secret_name, secret_string: new_resource.secret_string)
    end
  else
    raise "Secret #{new_resource.secret_name} is scheduled for deletion. Restore it before updating." if metadata.deleted_date

    unless current_secret_string(metadata.arn) == new_resource.secret_string
      converge_by("update Secrets Manager secret #{new_resource.secret_name}") do
        secrets_manager.put_secret_value(secret_id: metadata.arn, secret_string: new_resource.secret_string)
      end
    end
  end
end

action :delete do
  metadata = secret_metadata
  if metadata && !metadata.deleted_date
    converge_by("schedule deletion of Secrets Manager secret #{new_resource.secret_name}") do
      secrets_manager.delete_secret(secret_id: metadata.arn, recovery_window_in_days: new_resource.recovery_window_in_days)
    end
  end
end

action_class do
  include AwsCookbook::Ec2

  def secrets_manager
    require 'aws-sdk-secretsmanager'
    @secrets_manager ||= create_aws_interface(::Aws::SecretsManager::Client, region: new_resource.region)
  end

  def secret_metadata
    client = secrets_manager
    begin
      client.describe_secret(secret_id: new_resource.secret_name)
    rescue Aws::SecretsManager::Errors::ResourceNotFoundException
      nil
    end
  end

  def current_secret_string(arn)
    secrets_manager.get_secret_value(secret_id: arn, version_stage: 'AWSCURRENT').secret_string
  rescue Aws::SecretsManager::Errors::ResourceNotFoundException
    nil
  end
end

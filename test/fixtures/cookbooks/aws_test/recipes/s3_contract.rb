# frozen_string_literal: true

bucket_name = ENV.fetch('S3_CONTRACT_BUCKET')
aws_region = ENV.fetch('S3_CONTRACT_REGION')
workspace = ENV.fetch('S3_CONTRACT_ROOT')
kms_key = ENV['AWS_S3_TEST_KMS_KEY_ARN']
object_key = 'fixtures/object.txt'
policy = {
  Version: '2012-10-17',
  Statement: [{
    Sid: 'DenyContractProbe',
    Effect: 'Deny',
    Principal: '*',
    Action: 's3:GetObject',
    Resource: "arn:aws:s3:::#{bucket_name}/fixtures/denied.txt",
  }],
}

case ENV.fetch('S3_CONTRACT_PHASE')
when 'bucket'
  aws_s3_bucket bucket_name do
    region aws_region
    versioning true
  end

when 'setup'
  aws_s3_public_access_block bucket_name do
    region aws_region
  end

  aws_s3_bucket_policy bucket_name do
    region aws_region
    policy policy
  end

  aws_s3_bucket_encryption bucket_name do
    region aws_region
    algorithm(kms_key ? 'aws:kms' : 'AES256')
    kms_key_arn kms_key if kms_key
    bucket_key_enabled !kms_key.nil?
  end
when 'website', 'website-update'
  error_page = ENV.fetch('S3_CONTRACT_PHASE') == 'website' ? '404.html' : 'errors/not-found.html'
  website = { index_document: { suffix: 'index.html' }, error_document: { key: error_page } }
  aws_s3_bucket_website bucket_name do
    region aws_region
    website_configuration website
  end
when 'website-delete'
  aws_s3_bucket_website bucket_name do
    region aws_region
    action :delete
  end
when 'put'
  aws_s3_object object_key do
    region aws_region
    bucket bucket_name
    source File.join(workspace, 'upload.txt')
  end
when 'download'
  aws_s3_file File.join(workspace, 'version.txt') do
    region aws_region
    bucket bucket_name
    remote_path object_key
    version_id ENV.fetch('S3_CONTRACT_VERSION')
    mode '0600'
  end
when 'directory'
  aws_s3_directory File.join(workspace, 'prefix') do
    region aws_region
    bucket bucket_name
    prefix 'fixtures/'
  end
when 'delete'
  aws_s3_object object_key do
    region aws_region
    bucket bucket_name
    action :delete
  end
else
  raise 'Unknown S3 contract phase'
end

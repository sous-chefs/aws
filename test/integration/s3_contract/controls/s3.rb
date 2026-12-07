# frozen_string_literal: true

require 'aws-sdk-s3'
require 'json'
require ENV.fetch('AWS_INTEGRATION_HARNESS')

bucket = ENV.fetch('S3_CONTRACT_BUCKET')
key = 'fixtures/object.txt'
live = ENV.fetch('S3_CONTRACT_LIVE') == '1'
options = { region: ENV.fetch('S3_CONTRACT_REGION') }
options.merge!(AwsIntegration.emulator_options, force_path_style: true) unless live
s3 = Aws::S3::Client.new(options)
encryption = lambda do
  s3.get_bucket_encryption(bucket: bucket).server_side_encryption_configuration.rules.first.apply_server_side_encryption_by_default.sse_algorithm
end

control 'initial-encryption' do
  describe 'the seeded encryption algorithm' do
    subject { encryption.call }
    it { should eq 'aws:kms' }
  end
end

control 'bucket-settings' do
  describe 'bucket versioning' do
    subject { s3.get_bucket_versioning(bucket: bucket).status }
    it { should eq 'Enabled' }
  end

  describe 'bucket Block Public Access' do
    subject { s3.get_public_access_block(bucket: bucket).public_access_block_configuration.to_h.values }
    it { should eq [true, true, true, true] }
  end

  describe 'the stored bucket policy' do
    subject do
      policy = s3.get_bucket_policy(bucket: bucket).policy
      raw = policy.respond_to?(:read) ? policy.read : policy
      JSON.parse(raw).fetch('Statement').first.fetch('Sid')
    end
    it { should eq 'DenyContractProbe' }
  end

  describe 'the configured encryption algorithm' do
    subject { encryption.call }
    it { should eq(live ? 'aws:kms' : 'AES256') }
  end
end

control 'object-versions' do
  describe 'the uploaded object versions' do
    subject { [ENV.fetch('S3_CONTRACT_VERSION'), ENV.fetch('S3_CONTRACT_CURRENT_VERSION')] }
    it { should all(match(/\S/)) }
    its('uniq.length') { should eq 2 }
  end

  if live
    describe 'the current object encryption' do
      subject { s3.head_object(bucket: bucket, key: key) }
      its('server_side_encryption') { should eq 'aws:kms' }
      its('ssekms_key_id') { should eq ENV.fetch('AWS_S3_TEST_KMS_KEY_ARN') }
      its('bucket_key_enabled') { should eq true }
    end
  end
end

control 'downloaded-file' do
  describe file(File.join(ENV.fetch('S3_CONTRACT_ROOT'), 'version.txt')) do
    its('content') { should eq 'first version' }
    its('mode') { should cmp '0600' }
  end
end

control 'deleted-current-object' do
  describe 'a read of the deleted current key' do
    it 'returns not found' do
      expect { s3.head_object(bucket: bucket, key: key) }.to raise_error(Aws::S3::Errors::NotFound)
    end
  end

  describe 'a read of the older version' do
    subject { s3.get_object(bucket: bucket, key: key, version_id: ENV.fetch('S3_CONTRACT_VERSION')).body.read }
    it { should eq 'first version' }
  end
end

control 'downloaded-prefix' do
  describe file(File.join(ENV.fetch('S3_CONTRACT_ROOT'), 'prefix', 'object.txt')) do
    its('content') { should eq 'second version' }
    its('mode') { should cmp '0600' }
  end
end

control 'bucket-policy-enforcement' do
  describe 'a read denied by the bucket policy' do
    it 'returns access denied' do
      expect { s3.get_object(bucket: bucket, key: 'fixtures/denied.txt') }.to raise_error(Aws::S3::Errors::AccessDenied)
    end
  end
end

{ 'website' => '404.html', 'website-update' => 'errors/not-found.html' }.each do |phase, error_key|
  control phase do
    describe 'the stored website configuration' do
      subject { s3.get_bucket_website(bucket: bucket).to_h }
      it { should eq(index_document: { suffix: 'index.html' }, error_document: { key: error_key }) }
    end
  end
end

control 'website-delete' do
  describe 'the website configuration lookup' do
    it 'reports that the configuration no longer exists' do
      expect { s3.get_bucket_website(bucket: bucket) }.to raise_error(Aws::S3::Errors::NoSuchWebsiteConfiguration)
    end
  end
end

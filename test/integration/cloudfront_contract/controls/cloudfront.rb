# frozen_string_literal: true

require 'aws-sdk-cloudfront'
require ENV.fetch('AWS_INTEGRATION_HARNESS')

name = ENV.fetch('CLOUDFRONT_CONTRACT_NAME')
phase = ENV.fetch('CLOUDFRONT_CONTRACT_PHASE')
cloudfront = Aws::CloudFront::Client.new(region: 'us-east-1', **AwsIntegration.emulator_options)
distributions = cloudfront.list_distributions.flat_map { |page| Array(page.distribution_list.items) }.select { |item| item.comment == name }

control 'distribution-configured' do
  describe 'the matching CloudFront distribution' do
    subject { distributions.size }
    it { should eq 1 }
  end

  describe 'the deployed distribution configuration' do
    subject do
      item = distributions.first
      cloudfront.get_distribution_config(id: item.id).distribution_config if item
    end
    its('default_root_object') { should eq(phase == 'create' ? 'index.html' : 'home.html') }
    its('enabled') { should eq true }
    its('origins.items.first.domain_name') { should eq "#{name}.s3-website-us-west-2.amazonaws.com" }
    its('custom_error_responses.items.first.response_page_path') { should eq '/404.html' }
  end
end

control 'distribution-deleted' do
  describe distributions do
    it { should be_empty }
  end
end

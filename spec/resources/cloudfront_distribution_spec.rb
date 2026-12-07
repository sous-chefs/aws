# frozen_string_literal: true

require 'spec_helper'
require 'aws-sdk-cloudfront'

describe 'aws_cloudfront_distribution' do
  platform 'ubuntu', '24.04'
  step_into :aws_cloudfront_distribution

  let(:client) { Aws::CloudFront::Client.new(region: 'us-east-1', stub_responses: true) }
  let(:action) { :create }
  let(:configuration) do
    {
      default_root_object: 'home.html',
      aliases: { quantity: 1, items: ['www.example.com'] },
      viewer_certificate: {
        acm_certificate_arn: 'arn:aws:acm:us-east-1:123456789012:certificate/abcdef',
        ssl_support_method: 'sni-only',
        minimum_protocol_version: 'TLSv1.2_2021',
      },
    }
  end

  before do
    stubbed_client = client
    allow(Aws::CloudFront::Client).to receive(:new).and_return(stubbed_client)
  end

  def converge_distribution
    requested_action = action
    desired = configuration
    chef_runner_instance.converge_block do
      aws_cloudfront_distribution 'fixture-site' do
        distribution_id 'TESTID'
        distribution_config desired if requested_action == :create
        action requested_action
      end
    end
  end

  it 'uses the fetched ETag and preserves omitted fields on update' do
    client.stub_responses(:get_distribution_config, etag: 'revision', distribution_config: {
                            caller_reference: 'original', comment: 'keep this', enabled: false, default_root_object: 'index.html',
                            origins: { quantity: 1, items: [{ id: 'test', domain_name: 'example.com', s3_origin_config: { origin_access_identity: '' } }] },
                            default_cache_behavior: {
                              target_origin_id: 'test',
                              viewer_protocol_policy: 'redirect-to-https',
                              forwarded_values: { query_string: false, cookies: { forward: 'none' } },
                              min_ttl: 0,
                            }
                          })
    client.stub_responses(:update_distribution, status_code: 200, headers: {}, body: '<Distribution/>')

    converge_distribution

    request = client.api_requests.last
    expect(request[:operation_name]).to eq(:update_distribution)
    expect(request[:params]).to include(id: 'TESTID', if_match: 'revision')
    expect(request[:params][:distribution_config]).to include(
      caller_reference: 'original', comment: 'keep this', enabled: false, **configuration
    )
  end

  context 'when deleting' do
    let(:action) { :delete }

    it 'accepts a distribution removed by another actor during the deployment wait' do
      body = '<DistributionConfig><Enabled>false</Enabled></DistributionConfig>'
      client.stub_responses(:get_distribution_config, status_code: 200, headers: { 'etag' => 'revision' }, body: body)
      client.stub_responses(:get_distribution, 'NoSuchDistribution')

      converge_distribution

      expect(client.api_requests.map { |request| request[:operation_name] }).to eq(%i(get_distribution_config get_distribution))
    end

    it 'converges without updates when the distribution is absent' do
      client.stub_responses(:get_distribution_config, 'NoSuchDistribution')

      expect(converge_distribution).to delete_aws_cloudfront_distribution('fixture-site')
      expect(client.api_requests.map { |request| request[:operation_name] }).to eq([:get_distribution_config])
    end
  end
end

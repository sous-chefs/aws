# frozen_string_literal: true

require 'spec_helper'
require 'aws-sdk-ec2'

describe 'aws_ebs_volume' do
  step_into :aws_ebs_volume
  platform 'ubuntu', '24.04'

  let(:client) { Aws::EC2::Client.new(region: 'us-west-2', stub_responses: true) }
  let(:requests) { client.api_requests.map { |request| request[:operation_name] } }

  before do
    stubbed_client = client
    allow(Aws::EC2::Client).to receive(:new).and_return(stubbed_client)
  end

  def converge_volume(operation, **properties)
    chef_runner_instance.converge_block do
      aws_ebs_volume 'example-volume' do
        region 'us-west-2'
        properties.each { |property, value| public_send(property, value) }
        action operation
      end
    end
  end

  it 'deletes by ID without a device and skips a repeat delete' do
    client.stub_responses(:describe_volumes, [{ volumes: [{ volume_id: 'vol-example', state: 'available', attachments: [] }] },
                                              'InvalidVolume.NotFound', 'InvalidVolume.NotFound'])

    converge_volume(:delete, volume_id: 'vol-example')
    converge_volume(:delete, volume_id: 'vol-example')

    expect(requests).to eq(%i(describe_volumes delete_volume describe_volumes describe_volumes))
  end

  it 'refuses to delete an attached volume' do
    client.stub_responses(:describe_volumes, volumes: [{ volume_id: 'vol-example', attachments: [{ instance_id: 'i-example' }] }])

    expect { converge_volume(:delete, volume_id: 'vol-example') }.to raise_error(RuntimeError, /Cannot delete attached volume/)
    expect(requests).to eq([:describe_volumes])
  end

  it 'propagates access errors' do
    client.stub_responses(:describe_volumes, 'UnauthorizedOperation')

    expect { converge_volume(:delete, volume_id: 'vol-example') }.to raise_error(Aws::EC2::Errors::UnauthorizedOperation)
    expect(requests).to eq([:describe_volumes])
  end
end

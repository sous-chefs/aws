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

  def converge_volume(operation, ec2_instance: nil, **properties)
    chef_runner_instance.converge_block do
      node.override['ec2'] = { 'instance_id' => ec2_instance } if ec2_instance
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

  it 'remembers an existing attachment without attaching it again' do
    client.stub_responses(:describe_volumes, volumes: [{
                            volume_id: 'vol-example', state: 'in-use',
                            attachments: [{ instance_id: 'i-example', device: '/dev/sdf', state: 'attached' }]
                          }])

    run = converge_volume(:attach, ec2_instance: 'i-example', volume_id: 'vol-example', device: '/dev/sdf')

    expect(run.node.run_state.dig('aws_cookbook', 'ebs_volume_ids', 'example-volume')).to eq('vol-example')
    expect(requests).to eq([:describe_volumes])
  end

  it 'uses existing attachment state to reconcile deletion on termination' do
    attachment = { instance_id: 'i-example', device: '/dev/sdf', state: 'attached', delete_on_termination: false }
    volume = { volume_id: 'vol-example', state: 'in-use', attachments: [attachment] }
    client.stub_responses(:describe_volumes, volumes: [volume])

    converge_volume(:attach, ec2_instance: 'i-example', volume_id: 'vol-example', device: '/dev/sdf', delete_on_termination: true)

    expect(requests).to eq(%i(describe_volumes modify_instance_attribute))
  end

  it 'skips detaching an available volume without instance metadata' do
    client.stub_responses(:describe_volumes, volumes: [{ volume_id: 'vol-example', state: 'available', attachments: [] }])

    converge_volume(:detach, volume_id: 'vol-example')

    expect(requests).to eq([:describe_volumes])
  end

  it 'waits for a KMS-encrypted volume that is temporarily absent while preserving the create options' do
    key = 'arn:aws:kms:us-west-2:123456789012:key/example'
    client.stub_responses(:create_volume, volume_id: 'vol-example')
    client.stub_responses(:describe_volumes, ['InvalidVolume.NotFound', { volumes: [{ volume_id: 'vol-example', state: 'available' }] }])

    converge_volume(:create, availability_zone: 'us-west-2a', size: 2, encrypted: true, kms_key_id: key, tags: { 'Owner' => 'storage' })

    params = client.api_requests.find { |request| request[:operation_name] == :create_volume }[:params]
    expect(params).to include(encrypted: true, kms_key_id: key, tag_specifications: [{ resource_type: 'volume', tags: [{ key: 'Owner', value: 'storage' }] }])
    expect(requests).to eq(%i(create_volume describe_volumes describe_volumes))
  end

  it 'reports KMS guidance if an encrypted volume never becomes visible' do
    client.stub_responses(:create_volume, volume_id: 'vol-example')
    client.stub_responses(:describe_volumes, 'InvalidVolume.NotFound')

    expect do
      converge_volume(:create, availability_zone: 'us-west-2a', size: 2, encrypted: true, kms_key_id: 'alias/storage', timeout: 1)
    end.to raise_error(RuntimeError, /vol-example.*KMS key.*allowed/)

    expect(requests).to eq(%i(create_volume describe_volumes))
  end

  it 'fails promptly when the newly created volume enters the error state' do
    client.stub_responses(:create_volume, volume_id: 'vol-example')
    client.stub_responses(:describe_volumes, volumes: [{ volume_id: 'vol-example', state: 'error' }])

    expect do
      converge_volume(:create, availability_zone: 'us-west-2a', size: 2)
    end.to raise_error(RuntimeError, /vol-example entered error/)
  end

  it 'tags snapshots rather than the source volume' do
    client.stub_responses(:describe_volumes, volumes: [{ volume_id: 'vol-example' }])

    converge_volume(:snapshot, volume_id: 'vol-example', tags: { 'Owner' => 'storage' })

    expect(client.api_requests.last[:params]).to include(tag_specifications: [{ resource_type: 'snapshot', tags: [{ key: 'Owner', value: 'storage' }] }])
    expect(requests).to eq(%i(describe_volumes create_snapshot))
  end

  context 'when modifying an existing volume' do
    before do
      client.stub_responses(:describe_volumes, volumes: [{ volume_id: 'vol-example', size: 8, volume_type: 'gp3', iops: 3000, throughput: 125 }])
    end

    it 'sends only changed fields and skips an unchanged request' do
      client.stub_responses(:describe_volumes_modifications, 'InvalidVolumeModification.NotFound')
      client.stub_responses(:modify_volume, volume_modification: { modification_state: 'completed', target_size: 8, target_iops: 3500 })

      converge_volume(:modify, volume_id: 'vol-example', size: 8, piops: 3500)

      expect(client.api_requests.last[:params]).to eq(volume_id: 'vol-example', iops: 3500)
      converge_volume(:modify, volume_id: 'vol-example', size: 8)
      expect(requests.count(:modify_volume)).to eq(1)
    end

    it 'retains explicit IOPS when a volume type change would reset it' do
      client.stub_responses(:modify_volume, volume_modification: { modification_state: 'completed', target_volume_type: 'io1', target_iops: 3000 })

      converge_volume(:modify, volume_id: 'vol-example', volume_type: 'io1', piops: 3000)

      expect(client.api_requests.last[:params]).to eq(volume_id: 'vol-example', volume_type: 'io1', iops: 3000)
    end

    it 'resumes and waits for a matching active modification without sending a write' do
      client.stub_responses(:describe_volumes_modifications, [
                              { volumes_modifications: [{ modification_state: 'modifying', target_size: 10 }] },
                              { volumes_modifications: [{ modification_state: 'optimizing', target_size: 10 }] },
                              { volumes_modifications: [{ modification_state: 'completed', target_size: 10 }] },
                            ])

      converge_volume(:modify, volume_id: 'vol-example', size: 10)

      expect(requests.count(:describe_volumes_modifications)).to eq(3)
      expect(requests).not_to include(:modify_volume)
    end

    it 'rejects shrinking or incompatible settings before writing' do
      expect { converge_volume(:modify, volume_id: 'vol-example', size: 7) }.to raise_error(ArgumentError, /Cannot shrink/)
      expect { converge_volume(:modify, volume_id: 'vol-example', volume_type: 'gp2', throughput: 150) }.to raise_error(ArgumentError, /throughput/)
      expect(requests).not_to include(:modify_volume)
    end

    it 'rejects a different active request instead of racing it' do
      client.stub_responses(:describe_volumes_modifications, volumes_modifications: [{ modification_state: 'optimizing', target_size: 12 }])

      expect { converge_volume(:modify, volume_id: 'vol-example', size: 10) }.to raise_error(RuntimeError, /different modification/)
      expect(requests).not_to include(:modify_volume)
    end

    it 'reports the service failure from a submitted modification' do
      client.stub_responses(:modify_volume, volume_modification: { modification_state: 'failed', status_message: 'test failure' })

      expect { converge_volume(:modify, volume_id: 'vol-example', size: 10) }.to raise_error(RuntimeError, /test failure/)
    end
  end
end

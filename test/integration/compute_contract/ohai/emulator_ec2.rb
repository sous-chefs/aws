# frozen_string_literal: true

Ohai.plugin(:EmulatorEC2) do
  provides 'ec2'

  collect_data do
    region = ENV.fetch('COMPUTE_REGION')
    eni_id = ENV.fetch('COMPUTE_PRIMARY_ENI')
    client = Aws::EC2::Client.new(region: region)
    eni = client.describe_network_interfaces(network_interface_ids: [eni_id]).network_interfaces.first
    ec2(
      'instance_id' => ENV.fetch('COMPUTE_INSTANCE'),
      'region' => region,
      'placement_availability_zone' => ENV.fetch('COMPUTE_ZONE'),
      'network_interfaces_macs' => {
        '02:00:00:00:00:01' => {
          'interface_id' => eni_id,
          'local_ipv4s' => eni.private_ip_addresses.map(&:private_ip_address),
        },
      }
    )
  end
end

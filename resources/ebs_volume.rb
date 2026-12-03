# frozen_string_literal: true

provides :aws_ebs_volume
unified_mode true

use '_partial/_aws_common'

property :size,                  Integer
property :snapshot_id,           String
property :most_recent_snapshot,  [true, false], default: false
property :availability_zone,     String
property :device,                String
property :volume_id,             String
property :description,           String
property :timeout,               Integer, default: 3 * 60 # 3 mins, nil or 0 for no timeout
property :snapshots_to_keep,     Integer, default: 2
property :volume_type,           String
property :piops,                 Integer, default: 0
property :throughput,            Integer, default: 0
property :encrypted,             [true, false], default: false
property :kms_key_id,            String
property :delete_on_termination, [true, false], default: false
property :tags,                  Hash, default: {}

include AwsCookbook::Ec2 # needed for aws_region helper

action :create do
  raise 'Cannot create a volume with a specific volume_id as AWS chooses volume ids. Use volume_id with actions that operate on an existing volume.' if new_resource.volume_id

  nvid = remembered_volume_id
  if nvid
    # volume id is registered in the node data, so check that the volume in fact exists in EC2
    vol = volume_by_id(nvid)
    exists = vol && vol[:state] != 'deleting'
    # TODO: determine whether this should be an error or just cause a new volume to be created. Currently erring on the side of failing loudly
    raise "Volume with id #{nvid} was remembered for #{new_resource.name} but no longer exists in EC2." unless exists
  else
    # Determine if there is a volume that meets the resource's specifications and is attached to the current
    # instance in case a previous [:create, :attach] run created and attached a volume but for some reason was
    # not registered in the node data (e.g. an exception is thrown after the attach_volume request was accepted
    # by EC2, causing the node data to not be stored on the server)
    if new_resource.device && (attached_volume = currently_attached_volume(instance_id, new_resource.device))
      Chef::Log.debug("There is already a volume attached at device #{new_resource.device}")
      compatible = volume_compatible_with_resource_definition?(attached_volume)
      raise "Volume #{attached_volume.volume_id} attached at #{attached_volume.attachments.first.device} but does not conform to this resource's specifications" unless compatible
      Chef::Log.debug("The volume matches the resource's definition, so the volume is assumed to be already created")
      remember_volume_id(attached_volume.volume_id)
    else
      # If not, create volume and remember its id for later actions in the run
      converge_message = "create a #{new_resource.size}GB volume in #{new_resource.region} "
      converge_message += "using snapshot #{true_snapshot_id} " if true_snapshot_id
      converge_message += 'and remember the created volume id'
      converge_by(converge_message) do
        nvid = create_volume(true_snapshot_id,
                             new_resource.size,
                             new_resource.availability_zone,
                             new_resource.timeout,
                             new_resource.volume_type,
                             new_resource.piops,
                             new_resource.throughput,
                             new_resource.encrypted,
                             new_resource.kms_key_id)
        remember_volume_id(nvid)
      end
    end
  end
end

action :attach do
  raise 'The device property is required for attachment' unless new_resource.device

  volume = determine_volume
  target_instance = instance_id
  target_device = new_resource.device
  if volume.attachments.empty?
    converge_by("attach volume #{volume.volume_id} to #{target_instance} as #{target_device}") do
      ec2.attach_volume(volume_id: volume.volume_id, instance_id: target_instance, device: target_device)
      wait_for_attachment(volume.volume_id, target_instance, target_device, new_resource.timeout)
      mark_delete_on_termination(target_device, volume.volume_id, target_instance) if new_resource.delete_on_termination
      remember_volume_id(volume.volume_id)
    end
  else
    attachment = volume.attachments.find { |entry| entry.instance_id == target_instance && entry.device == target_device }
    raise "Volume #{volume.volume_id} is attached to a different instance or device" unless attachment
    raise "Volume #{volume.volume_id} is currently detaching" if attachment.state == 'detaching'

    unless attachment.state == 'attached' || Chef::Config[:why_run]
      attachment = wait_for_attachment(volume.volume_id, target_instance, target_device, new_resource.timeout)
    end
    if new_resource.delete_on_termination && !attachment.delete_on_termination
      converge_by("set delete on termination for EBS volume #{volume.volume_id}") do
        mark_delete_on_termination(target_device, volume.volume_id, target_instance)
      end
    end
    remember_volume_id(volume.volume_id)
  end
end

action :detach do
  volume = determine_volume(allow_absent: true)
  if volume && !volume.attachments.empty?
    attachment = volume.attachments.find do |entry|
      entry.instance_id == instance_id && (!new_resource.device || entry.device == new_resource.device)
    end
    if attachment&.state == 'detaching'
      wait_for_detachment(volume.volume_id, attachment, new_resource.timeout) unless Chef::Config[:why_run]
    elsif attachment
      converge_by("detach volume #{volume.volume_id} from #{attachment.instance_id}") do
        ec2.detach_volume(volume_id: volume.volume_id, instance_id: attachment.instance_id, device: attachment.device)
        wait_for_detachment(volume.volume_id, attachment, new_resource.timeout)
      end
    end
  end
end

action :delete do
  vol = determine_volume(allow_absent: true)
  if vol && !%w(deleting deleted).include?(vol.state)
    raise "Cannot delete attached volume #{vol.volume_id}" unless vol.attachments.empty?

    converge_by("delete volume with id: #{vol.volume_id}") do
      delete_volume(vol.volume_id, new_resource.timeout)
      forget_volume_id if remembered_volume_id == vol.volume_id
    end
  elsif remembered_volume_id && (!new_resource.volume_id || remembered_volume_id == new_resource.volume_id)
    forget_volume_id
  end
end

action :modify do
  volume = determine_volume
  desired = volume_modification_settings(volume)
  unless desired.empty?
    modification = current_modification(volume.volume_id)
    if modification && %w(modifying optimizing).include?(modification.modification_state)
      unless modification_matches?(modification, desired)
        raise "A different modification is active for volume #{volume.volume_id}"
      end

      wait_for_modification(volume.volume_id, desired, modification) unless Chef::Config[:why_run]
    else
      changing_type = desired.key?(:volume_type) && desired[:volume_type] != volume.volume_type
      changes = desired.reject do |property, value|
        volume[property] == value && !(changing_type && %i(iops throughput).include?(property))
      end
      unless changes.empty?
        converge_by("modify EBS volume #{volume.volume_id}") do
          started = ec2.modify_volume(volume_id: volume.volume_id, **changes).volume_modification
          wait_for_modification(volume.volume_id, desired, started)
        end
      end
    end
  end
end

action :snapshot do
  vol = determine_volume
  converge_by("create a snapshot for volume: #{vol[:volume_id]}") do
    request = { volume_id: vol.volume_id, description: new_resource.description }.compact
    request.merge!(creation_tags('snapshot'))
    snapshot = ec2.create_snapshot(request)
    Chef::Log.info("Created snapshot #{snapshot.snapshot_id} of #{vol.volume_id}")
  end
end

action :prune do
  vol = determine_volume
  old_snapshots = []
  Chef::Log.info 'Checking for old snapshots'
  ec2.describe_snapshots[:snapshots].sort { |a, b| b[:start_time] <=> a[:start_time] }.each do |snapshot|
    if snapshot[:volume_id] == vol[:volume_id]
      Chef::Log.info "Found old snapshot #{snapshot[:volume_id]} (#{snapshot[:volume_id]}) #{snapshot[:start_time]}"
      old_snapshots << snapshot
    end
  end
  if old_snapshots.length > new_resource.snapshots_to_keep
    old_snapshots[new_resource.snapshots_to_keep, old_snapshots.length].each do |die|
      converge_by("delete snapshot with id: #{die[:snapshot_id]}") do
        Chef::Log.info "Deleting old snapshot #{die[:snapshot_id]}"
        begin
          ec2.delete_snapshot(snapshot_id: die[:snapshot_id])
        rescue Aws::EC2::Errors::InvalidSnapshotInUse
          Chef::Log.debug "Snapshot with ID #{die[:snapshot_id]} cannot be deleted because it is currently in use."
        end
      end
    end
  end
end

action_class do
  include AwsCookbook::Ec2

  def remembered_volume_id
    node.run_state.dig('aws_cookbook', 'ebs_volume_ids', new_resource.name)
  end

  def remember_volume_id(volume_id)
    node.run_state['aws_cookbook'] ||= {}
    node.run_state['aws_cookbook']['ebs_volume_ids'] ||= {}
    node.run_state['aws_cookbook']['ebs_volume_ids'][new_resource.name] = volume_id
  end

  def forget_volume_id
    node.run_state['aws_cookbook'] ||= {}
    node.run_state['aws_cookbook']['ebs_volume_ids'] ||= {}
    node.run_state['aws_cookbook']['ebs_volume_ids'].delete(new_resource.name)
  rescue NoMethodError
    nil
  end

  # Pulls the volume id from the volume_id attribute, current run state, or the
  # currently attached device and verifies that the volume actually exists.
  def determine_volume(allow_absent: false)
    vol_id = new_resource.volume_id || remembered_volume_id
    attached = currently_attached_volume(instance_id, new_resource.device) if !vol_id && new_resource.device
    vol_id ||= attached&.volume_id
    unless vol_id
      return if allow_absent && new_resource.device

      raise 'Specify volume_id, use a remembered volume, or specify an attached device'
    end

    volume = attached || volume_by_id(vol_id)
    raise "No volume with id #{vol_id} exists" unless volume || allow_absent

    volume
  end

  def volume_by_id(volume_id)
    ec2.describe_volumes(volume_ids: [volume_id]).volumes.first
  rescue Aws::EC2::Errors::InvalidVolumeNotFound
    nil
  end

  # Returns the volume that's attached to the instance at the given device or nil if none matches
  def currently_attached_volume(instance_id, device)
    ec2.describe_volumes(
      filters: [
        { name: 'attachment.device', values: [device] },
        { name: 'attachment.instance-id', values: [instance_id] },
      ]
    ).volumes.first
  end

  # Returns true if the given volume meets the resource's attributes
  def volume_compatible_with_resource_definition?(volume)
    (new_resource.size.nil? || new_resource.size == volume.size) &&
      (new_resource.availability_zone.nil? || new_resource.availability_zone == volume.availability_zone) &&
      (true_snapshot_id.nil? || true_snapshot_id == volume.snapshot_id)
  end

  # Creates a volume according to specifications and blocks until done (or times out)
  def create_volume(snapshot_id, size, availability_zone, timeout, volume_type, piops, throughput, encrypted, kms_key_id)
    availability_zone ||= node['ec2']['placement_availability_zone']

    # Sanity checks so we don't shoot ourselves.
    raise "Invalid volume type: #{volume_type}" if volume_type && !%w(standard io1 io2 gp2 gp3 sc1 st1).include?(volume_type)

    params = { availability_zone: availability_zone, encrypted: encrypted, kms_key_id: kms_key_id }
    params['volume_type'] = volume_type if volume_type

    # PIOPs requested. Must specify an iops param and probably won't be "low".
    if %w(io1 io2).include?(volume_type)
      raise 'IOPS value not specified.' unless piops >= 100
      params[:iops] = piops
    end

    if volume_type == 'gp3' && piops > 0
      raise 'IOPS value invalid.' unless piops.between?(3000, 16_000)
      params[:iops] = piops
    end

    # Shouldn't see non-zero piops param without appropriate type.
    if piops > 0
      raise 'IOPS param without piops volume type.' unless %w(io1 io2 gp3).include?(volume_type)
    end

    if volume_type == 'gp3' && throughput > 0
      raise 'Throughput value incorrect.' unless throughput.between?(125, 1000)
      params[:throughput] = throughput
    end

    # Shouldn't see non-zero throughput param without appropriate type.
    if throughput > 0
      raise 'Throughput param without throughput-adjustable volume type.' unless volume_type == 'gp3'
    end

    params[:snapshot_id] = snapshot_id if snapshot_id
    params[:size] = size if size

    volume_id = ec2.create_volume(params.merge(creation_tags('volume'))).volume_id
    wait_for_volume_creation(volume_id, timeout, kms_key_id)
    volume_id
  end

  def wait_for_volume_creation(volume_id, timeout, kms_key_id)
    kms_hint = ' Verify that the KMS key is enabled and that the caller is allowed to use it for EBS.' if kms_key_id
    Timeout.timeout(timeout) do
      loop do
        state = volume_by_id(volume_id)&.state
        break if %w(in-use available).include?(state)
        if %w(error deleting deleted).include?(state)
          raise "EBS volume #{volume_id} entered #{state} while waiting for creation.#{kms_hint}"
        end

        sleep 3
      end
    end
    Chef::Log.info("Volume #{volume_id} is available")
  rescue Timeout::Error
    raise "Timed out waiting for EBS volume #{volume_id} creation after #{timeout} seconds.#{kms_hint}"
  end

  def wait_for_attachment(volume_id, target_instance, device, timeout)
    attached = Timeout.timeout(timeout) do
      loop do
        volume = volume_by_id(volume_id)
        raise "Volume #{volume_id} disappeared while attaching" unless volume

        attachment = volume.attachments.find { |entry| entry.instance_id == target_instance && entry.device == device }
        break attachment if attachment&.state == 'attached'

        sleep 3
      end
    end
    reload_ohai
    attached
  rescue Timeout::Error
    raise "Timed out waiting for volume attachment after #{timeout} seconds"
  end

  def wait_for_detachment(volume_id, attachment, timeout)
    Timeout.timeout(timeout) do
      loop do
        volume = volume_by_id(volume_id)
        break if volume.nil? || volume.attachments.none? { |entry| entry.instance_id == attachment.instance_id && entry.device == attachment.device }

        sleep 3
      end
    end
    reload_ohai
  rescue Timeout::Error
    raise "Timed out waiting for volume detachment after #{timeout} seconds"
  end

  # Deletes the volume and blocks until done (or times out)
  def delete_volume(volume_id, timeout)
    ec2.delete_volume(volume_id: volume_id)
    Timeout.timeout(timeout) do
      loop do
        vol = volume_by_id(volume_id)
        break if vol.nil? || %w(deleting deleted).include?(vol.state)

        sleep 3
      end
    end
  rescue Aws::EC2::Errors::InvalidVolumeNotFound
    nil
  rescue Timeout::Error
    raise "Timed out waiting for volume #{volume_id} deletion after #{timeout} seconds"
  end

  def mark_delete_on_termination(device_name, volume_id, instance_id)
    Chef::Log.debug("Marking volume #{volume_id} with device name #{device_name} attached to instance #{instance_id} #{new_resource.delete_on_termination} for deletion on instance termination")
    ec2.modify_instance_attribute(block_device_mappings: [{ device_name: device_name, ebs: { volume_id: volume_id, delete_on_termination: new_resource.delete_on_termination } }], instance_id: instance_id)
  end

  # the user may have passed a volume and not a snapshot ID so lookup the snapshot ID instead
  def true_snapshot_id
    id = new_resource.snapshot_id
    if new_resource.snapshot_id =~ /vol/
      Chef::Log.debug("It appears the user passed an EBS volume ID for snapshot_id (#{new_resource.snapshot_id}). Lookup up the snapshot ID from this volume ID.")
      id = new_resource.snapshot_id(find_snapshot_id(new_resource.snapshot_id, new_resource.most_recent_snapshot))
      Chef::Log.debug("Found snapshot ID #{id} from the passed volume ID #{new_resource.snapshot_id}")
    end
    id
  end

  # if volumes are added or removed we need to reload ohai data so cookbook authors
  # have accurate volume data
  def reload_ohai
    ohai 'Reload Ohai data for volume change' do
      action :nothing
    end.run_action(:reload)
  end

  def volume_modification_settings(volume)
    desired = {}
    { size: :size, volume_type: :volume_type, iops: :piops, throughput: :throughput }.each do |setting, property|
      desired[setting] = new_resource.public_send(property) if new_resource.property_is_set?(property)
    end
    if desired[:size] && desired[:size] < volume.size
      raise ArgumentError, "Cannot shrink EBS volume #{volume.volume_id}"
    end

    type = desired.fetch(:volume_type, volume.volume_type)
    if desired.key?(:iops) && (!%w(gp3 io1 io2).include?(type) || !desired[:iops].positive?)
      raise ArgumentError, 'Positive IOPS can only be configured on gp3, io1, or io2 volumes'
    end
    if desired.key?(:throughput) && (type != 'gp3' || !desired[:throughput].positive?)
      raise ArgumentError, 'Positive throughput can only be configured on gp3 volumes'
    end
    desired
  end

  def current_modification(volume_id)
    ec2.describe_volumes_modifications(volume_ids: [volume_id]).volumes_modifications.first
  rescue Aws::EC2::Errors::InvalidVolumeModificationNotFound
    nil
  end

  def modification_matches?(modification, desired)
    desired.all? { |property, value| modification[:"target_#{property}"] == value }
  end

  def wait_for_modification(volume_id, desired, initial)
    start_time = initial&.start_time
    modification = initial
    Timeout.timeout(new_resource.timeout) do
      loop do
        if modification && (!start_time || (modification.start_time && modification.start_time >= start_time))
          if modification.modification_state == 'failed'
            raise "Modification failed for EBS volume #{volume_id}: #{modification.status_message}"
          end
          if modification.modification_state == 'completed' && modification_matches?(modification, desired)
            break
          end
        end

        sleep 3 if modification
        modification = current_modification(volume_id)
        sleep 3 unless modification
      end
    end
  rescue Timeout::Error
    raise "Timed out waiting for EBS volume #{volume_id} modification after #{new_resource.timeout} seconds"
  end

  def creation_tags(resource_type)
    return {} if new_resource.tags.empty?

    tags = new_resource.tags.map { |key, value| { key: key, value: value } }
    { tag_specifications: [{ resource_type: resource_type, tags: tags }] }
  end
end

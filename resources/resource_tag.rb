# frozen_string_literal: true

provides :aws_resource_tag
unified_mode true

use '_partial/_aws_common'

property :resource_id, [String, Array], name_property: true,
                                        callbacks: { 'must contain one or more instance, snapshot or volume IDs' => lambda { |ids|
                                          !Array(ids).empty? && Array(ids).all? { |id| id.is_a?(String) && id.match?(/\A(?:i|snap|vol)-[a-fA-F0-9]{8}(?:[a-fA-F0-9]{9})?\z/) }
                                        } }
property :tags, Hash, required: true

include AwsCookbook::Ec2

action :update do
  reconcile_tags(:create_tags) { |current, key, value| current[key] != value || !current.key?(key) }
end

action :add do
  reconcile_tags(:create_tags) { |current, key, _value| !current.key?(key) }
end

action :remove do
  reconcile_tags(:delete_tags) { |current, key, value| current.key?(key) && current[key] == value }
end

action :force_remove do
  reconcile_tags(:delete_tags, keys_only: true) { |current, key, _value| current.key?(key) }
end

action_class do
  include AwsCookbook::Ec2

  def reconcile_tags(operation, keys_only: false)
    desired = new_resource.tags.transform_keys(&:to_s).reject { |key, _| key.downcase.start_with?('aws:') }
    return if desired.empty?

    ids = Array(new_resource.resource_id).uniq
    current = Hash.new { |hash, id| hash[id] = {} }
    ec2.describe_tags(filters: [{ name: 'resource-id', values: ids }]).each_page do |page|
      page.tags.each { |tag| current[tag.resource_id][tag.key] = tag.value }
    end

    ids.each do |id|
      changes = []
      desired.each do |key, value|
        next unless yield(current[id], key, value)

        changes << (keys_only ? { key: key } : { key: key, value: value })
      end
      next if changes.empty?

      converge_by("#{operation} on #{id} (#{changes.size} tags)") do
        ec2.public_send(operation, resources: [id], tags: changes)
      end
    end
  end
end

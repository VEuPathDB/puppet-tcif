require 'puppetlabs_spec_helper/module_spec_helper'
RSpec.configure do |c|
    c.fail_fast = true
end

RSPEC_FACTS = {
  'os' => {
    'family' => 'RedHat',
    'name' => 'Rocky',
    'release' => { 'major' => '9', 'full' => '9.4' },
    'selinux' => { 'enabled' => true, 'enforced' => true, 'current_mode' => 'enforcing', 'config_mode' => 'enforcing' },
  },
  'osfamily' => 'RedHat',
  'networking' => { 'fqdn' => 'test.example.org' },
  'fqdn' => 'test.example.org',
  'path' => '/usr/bin:/bin:/usr/sbin:/sbin',
}.freeze

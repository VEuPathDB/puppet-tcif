require 'spec_helper'

describe 'tcif::instance' do
  let(:facts) { RSPEC_FACTS }
  let(:title) { 'PlasmoDB' }

  let(:pre_condition) do
    <<-PUPPET
      class { 'tcif':
        catalina_home => '/usr/local/apache-tomcat-9',
        java_home     => '/usr/lib/jvm/java-25',
      }
    PUPPET
  end

  let(:base_params) do
    {
      http_port: 9280,
      ajp13_port: 9209,
      jmx_port: 9205,
      ajp13_secret: 's3cr&t',
      ajp13_allowedRequestAttributesPattern: 'SERVER_ADDR|HTTP_ACCEPT_ENCODING',
      tomcat_user: 'tomcat_c',
      template_ver: '9.0.x',
      catalina_opts: {
        'MEM' => '-Xmx1g',
        'JMX' => "-Dcom.sun.management.jmxremote\n  -Dcom.sun.management.jmxremote.ssl=false",
      },
      env: { 'LANG' => 'en_US.UTF-8', 'QUOTED' => 'a "b" $c' },
    }
  end
  let(:params) { base_params }

  let(:dir) { '/usr/local/tomcat_instances/PlasmoDB' }
  let(:dropin) { '/etc/systemd/system/tomcat@PlasmoDB.service.d/tcif.conf' }

  context 'when running' do
    it { is_expected.to compile.with_all_deps }

    it 'copies the skeleton once' do
      is_expected.to contain_file(dir).with(
        ensure: 'directory',
        source: 'puppet:///modules/tcif/skeleton/9.0.x',
        recurse: 'remote',
        replace: false,
        owner: 'tomcat_c',
        group: 'tomcat',
      )
    end

    ['temp', 'work', 'webapps', 'shared/lib'].each do |d|
      it { is_expected.to contain_file("#{dir}/#{d}").with_ensure('directory') }
    end

    # conf/ comes from the skeleton; declaring it would stop the recursive copy below it
    it { is_expected.not_to contain_file("#{dir}/conf") }

    it { is_expected.to contain_file("#{dir}/logs").with_mode('0640') }

    it 'writes framework and merged catalina_opts to instance.env' do
      is_expected.to contain_file("#{dir}/conf/instance.env")
        .with_content(%r{^HTTP_PORT=9280$})
        .with_content(%r{^TOMCAT_USER=tomcat_c$})
        .with_content(%r{^LANG="en_US.UTF-8"$})
        .with_content(%r{^QUOTED="a \\"b\\" \\\$c"$})
        .with_content(%r{^CATALINA_OPTS="-Dhttp.port=9280 -Dajp13.port=9209 -Dshutdown.port=-1 -Dinstance.name=PlasmoDB -Dtcif.root=/usr/local/tomcat_instances -DautoDeploy=false -Dcom.sun.management.jmxremote.port=9205 -Xmx1g -Dcom.sun.management.jmxremote -Dcom.sun.management.jmxremote.ssl=false"$})
        .that_notifies('Service[tomcat@PlasmoDB.service]')
    end

    it 'renders server.xml with the escaped AJP secret' do
      is_expected.to contain_file("#{dir}/conf/server.xml").with_mode('0640').that_notifies('Service[tomcat@PlasmoDB.service]')
      content = catalogue.resource('File', "#{dir}/conf/server.xml")[:content]
      content = content.unwrap if content.respond_to?(:unwrap)
      expect(content).to match(%r{secret="s3cr&amp;t"})
      expect(content).to match(%r{allowedRequestAttributesPattern="SERVER_ADDR\|HTTP_ACCEPT_ENCODING"})
    end

    it 'renders tomcat-users.xml with a manager-script user' do
      content = catalogue.resource('File', "#{dir}/conf/tomcat-users.xml")[:content]
      content = content.unwrap if content.respond_to?(:unwrap)
      expect(content).to match(%r{<user username="tcif-manager" password="[^"]{16}" roles="manager-script"/>})
    end

    it 'runs the unit as the instance user' do
      is_expected.to contain_file(dropin)
        .with_content(%r{^User=tomcat_c$})
        .with_content(%r{^Group=tomcat$})
        .without_content(%r{tomcat-healthcheck})
        .that_notifies('Systemd::Daemon_reload[tomcat@PlasmoDB.service]')
        .that_notifies('Service[tomcat@PlasmoDB.service]')
    end

    it { is_expected.to contain_systemd__dropin_file('tomcat@PlasmoDB.service-tcif.conf').with(unit: 'tomcat@PlasmoDB.service', filename: 'tcif.conf') }

    it 'serves /health before the access log' do
      content = catalogue.resource('File', "#{dir}/conf/server.xml")[:content]
      content = content.unwrap if content.respond_to?(:unwrap)
      expect(content).to match(%r{HealthCheckValve"\s+checkContainersAvailable="false" />.*AccessLogValve}m)
    end

    it { is_expected.to contain_systemd__daemon_reload('tomcat@PlasmoDB.service').that_comes_before('Service[tomcat@PlasmoDB.service]') }

    it do
      is_expected.to contain_service('tomcat@PlasmoDB.service').with(
        ensure: 'running',
        enable: true,
        provider: 'systemd',
      )
    end
  end

  context 'with addons' do
    let(:params) do
      base_params.merge(
        addons: {
          'JDBC'       => { 'source' => 'file:///tmp/ojdbc8.jar', 'dest' => 'shared/lib/ojdbc8.jar' },
          'oauth-keys' => { 'source' => 'puppet:///modules/profiles/oauth-keys.pkcs12', 'dest' => 'shared/conf/oauth-keys.pkcs12',
                            'mode' => '0600', 'sha256' => 'abc' },
        },
      )
    end

    it { is_expected.to compile.with_all_deps }

    it 'downloads the file and manages its ownership and mode' do
      is_expected.to contain_tcif__instance_addons('PlasmoDB_JDBC')
      is_expected.to contain_archive("#{dir}/shared/lib/ojdbc8.jar")
        .with(source: 'file:///tmp/ojdbc8.jar', extract: false, checksum: nil, checksum_type: nil)
        .that_requires("File[#{dir}]")
        .that_notifies('Service[tomcat@PlasmoDB.service]')
      is_expected.to contain_file("#{dir}/shared/lib/ojdbc8.jar")
        .with(ensure: 'file', owner: 'tomcat_c', group: 'tomcat', mode: '0640')
        .that_requires("Archive[#{dir}/shared/lib/ojdbc8.jar]")
        .that_notifies('Service[tomcat@PlasmoDB.service]')
    end

    it 'applies mode and sha256 from the addon' do
      is_expected.to contain_archive("#{dir}/shared/conf/oauth-keys.pkcs12").with(checksum: 'abc', checksum_type: 'sha256')
      is_expected.to contain_file("#{dir}/shared/conf/oauth-keys.pkcs12").with_mode('0600')
    end
  end

  context 'with instance options and env' do
    let(:params) do
      base_params.merge(
        catalina_opts: { 'MEM' => '-Xmx4g', 'JMX' => :undef },
        env: { 'GUS_HOME' => '/var/www/PlasmoDB/gus_home' },
        public_logs: true,
      )
    end

    it do
      is_expected.to contain_file("#{dir}/conf/instance.env")
        .with_content(%r{^GUS_HOME="/var/www/PlasmoDB/gus_home"$})
        .with_content(%r{-DautoDeploy=false -Dcom.sun.management.jmxremote.port=9205 -Xmx4g"$})
    end

    it { is_expected.to contain_file("#{dir}/logs").with_mode('0644') }
  end

  context 'with healthcheck' do
    let(:params) { base_params.merge(healthcheck: true) }

    it { is_expected.to compile.with_all_deps }

    it 'starts the health check timer with the instance' do
      is_expected.to contain_file(dropin)
        .with_content(%r{^\[Unit\]\nWants=tomcat-healthcheck@%i.timer$})
        .that_notifies('Service[tomcat@PlasmoDB.service]')
    end

    it { is_expected.to contain_systemd__unit_file('tomcat-healthcheck@.timer').that_notifies('Service[tomcat@PlasmoDB.service]') }
  end

  context 'with ensure stopped' do
    let(:params) { base_params.merge(ensure: 'stopped') }

    it { is_expected.to compile.and_raise_error(%r{ensure}) }
  end

  context 'when absent' do
    let(:params) { base_params.merge(ensure: 'absent') }

    it { is_expected.to compile.with_all_deps }
    it { is_expected.to contain_service('tomcat@PlasmoDB.service').with(ensure: 'stopped', enable: false) }
    # the instance directory (logs etc.) is kept, to be removed manually
    it { is_expected.not_to contain_exec('delete-PlasmoDB') }
    it { is_expected.not_to contain_file(dir) }
    it do
      is_expected.to contain_file('/etc/systemd/system/tomcat@PlasmoDB.service.d')
        .with(ensure: 'absent', force: true)
        .that_requires('Service[tomcat@PlasmoDB.service]')
        .that_notifies('Systemd::Daemon_reload[tomcat@PlasmoDB.service]')
    end

    it { is_expected.not_to contain_systemd__dropin_file('tomcat@PlasmoDB.service-tcif.conf') }
    it { is_expected.not_to contain_file("#{dir}/conf/instance.env") }
  end

  context 'without jmx_port' do
    let(:params) { base_params.reject { |k, _| k == :jmx_port } }

    it do
      is_expected.to contain_file("#{dir}/conf/instance.env")
        .with_content(%r{^CATALINA_OPTS="[^"]*-DautoDeploy=false -Xmx1g })
        .without_content(%r{jmxremote\.port})
    end
  end

  context 'with the AJP settings on the tcif class only' do
    let(:pre_condition) do
      <<-PUPPET
        class { 'tcif':
          catalina_home => '/usr/local/apache-tomcat-9',
          java_home     => '/usr/lib/jvm/java-25',
          ajp13_secret  => Sensitive('class-secret'),
          ajp13_allowedRequestAttributesPattern => 'SERVER_ADDR',
        }
      PUPPET
    end
    let(:params) { base_params.reject { |k, _| [:ajp13_secret, :ajp13_allowedRequestAttributesPattern].include?(k) } }

    it 'uses them' do
      content = catalogue.resource('File', "#{dir}/conf/server.xml")[:content]
      content = content.unwrap if content.respond_to?(:unwrap)
      expect(content).to match(%r{secret="class-secret"})
      expect(content).to match(%r{allowedRequestAttributesPattern="SERVER_ADDR"})
    end
  end

  context 'without AJP settings anywhere' do
    let(:params) { base_params.reject { |k, _| k == :ajp13_secret } }

    it { is_expected.to compile.and_raise_error(%r{set ajp13_secret and ajp13_allowedRequestAttributesPattern}) }
  end

  # host-wide settings of the tcif class, not per instance
  [:instances_dir, :tomcat_group].each do |param|
    context "with #{param}" do
      let(:params) { base_params.merge(param => '/srv/x') }

      it { is_expected.to compile.and_raise_error(%r{#{param}}) }
    end
  end

  # instance_manager looks up the fixed 'tcif-manager' user
  context 'with manager_user' do
    let(:params) { base_params.merge(manager_user: 'someone') }

    it { is_expected.to compile.and_raise_error(%r{manager_user}) }
  end
end

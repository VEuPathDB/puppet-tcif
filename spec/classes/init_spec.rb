require 'spec_helper'

describe 'tcif' do
  let(:facts) { RSPEC_FACTS }

  let(:params) do
    {
      catalina_home: '/usr/local/apache-tomcat-9',
      java_home: '/usr/lib/jvm/java-25',
      oracle_home: '/u01/oracle',
    }
  end

  it { is_expected.to compile.with_all_deps }

  it { is_expected.to contain_file('/usr/bin/instance_manager').with_mode('0755') }
  it { is_expected.to contain_file('/etc/profile.d/tcif_bash_completion.sh') }
  it { is_expected.to contain_file('/usr/libexec/tomcat/server').with_mode('0755') }
  it { is_expected.to contain_file('/usr/libexec/tomcat/healthcheck').with_mode('0755') }
  it { is_expected.to contain_file('/usr/libexec/tomcat/oom-report').with_mode('0755') }

  it { is_expected.to contain_class('ebrc_yum_repo').that_comes_before('Class[tcif::install]') }
  it { is_expected.to contain_class('ebrc_java').that_comes_before('Class[tcif::config]') }
  it { is_expected.not_to contain_package('apache-tomcat-9') }

  context 'with packages' do
    let(:params) { super().merge(packages: ['apache-tomcat-9']) }

    it { is_expected.to contain_package('apache-tomcat-9').with_ensure('installed') }
  end

  it 'creates the tomcat group and users before the instances' do
    is_expected.to contain_group('tomcat').with_gid('300')
    is_expected.to contain_users('tomcat_instances_users').that_requires('Group[tomcat]')
    is_expected.to contain_class('tcif::users').that_comes_before('Class[tcif::install]')
  end

  it 'rotates catalina.out' do
    is_expected.to contain_file('/etc/logrotate.d/catalina')
      .with_content(%r{^/usr/local/tomcat_instances/\*/logs/catalina.out \{$})
      .with_content(%r{^    copytruncate$})
  end

  it 'renders global.env in systemd EnvironmentFile syntax' do
    is_expected.to contain_file('/usr/local/tomcat_instances/shared/conf/global.env')
      .with_content(%r{^CATALINA_HOME="/usr/local/apache-tomcat-9"$})
      .with_content(%r{^JAVA_HOME="/usr/lib/jvm/java-25"$})
      .with_content(%r{^LD_LIBRARY_PATH="/u01/oracle/lib"$})
      .that_notifies('Class[tcif::service]')
  end

  context 'with instances and instance_defaults' do
    let(:params) do
      super().merge(
        ajp13_secret: 's3cret',
        ajp13_allowedRequestAttributesPattern: '.*',
        instance_defaults: {
          'public_logs'   => true,
          'env'           => { 'LANG' => 'en_US.UTF-8', 'TZ' => 'UTC' },
          'catalina_opts' => { 'MEM' => '-Xmx1g', 'GC' => '-Xlog:gc*:file=logs/gc.log' },
          'addons'        => { 'JDBC' => { 'source' => 'file:///tmp/ojdbc8.jar', 'dest' => 'shared/lib/ojdbc8.jar' } },
        },
        instances: {
          'AmoebaDB' => {
            'http_port' => 8180, 'ajp13_port' => 8109, 'tomcat_user' => 'tomcat_1', 'template_ver' => '9.0.x',
          },
          'EuPathDB' => {
            'http_port' => 8480, 'ajp13_port' => 8409, 'tomcat_user' => 'tomcat_4', 'template_ver' => '9.0.x',
            'public_logs'   => false,
            'env'           => { 'TZ' => :undef },
            'catalina_opts' => { 'MEM' => '-Xmx3g', 'GC' => :undef },
            'addons'        => { 'Jolokia' => { 'source' => 'file:///tmp/jolokia.war', 'dest' => 'webapps/jolokia.war' } },
          },
        },
      )
    end

    # instances are contained in Class[tcif] and require Class[tcif::service]: no cycle
    it { is_expected.to compile.with_all_deps }

    it 'applies instance_defaults' do
      is_expected.to contain_tcif__instance('AmoebaDB').with(
        public_logs: true,
        catalina_opts: { 'MEM' => '-Xmx1g', 'GC' => '-Xlog:gc*:file=logs/gc.log' },
      )
      is_expected.to contain_file('/usr/local/tomcat_instances/AmoebaDB/conf/instance.env')
        .with_content(%r{^LANG="en_US.UTF-8"$})
        .with_content(%r{-Xmx1g -Xlog:gc\*:file=logs/gc.log"$})
    end

    it 'merges catalina_opts, env and addons per key; the instance wins and ~ removes a key' do
      is_expected.to contain_tcif__instance('EuPathDB').with_public_logs(false)
      is_expected.to contain_file('/usr/local/tomcat_instances/EuPathDB/conf/instance.env')
        .with_content(%r{^LANG="en_US.UTF-8"$})
        .without_content(%r{^TZ=})
        .with_content(%r{-DautoDeploy=false -Xmx3g"$})
      is_expected.to contain_tcif__instance_addons('EuPathDB_JDBC')
      is_expected.to contain_tcif__instance_addons('EuPathDB_Jolokia')
    end

    it 'uses the class AJP settings' do
      content = catalogue.resource('File', '/usr/local/tomcat_instances/AmoebaDB/conf/server.xml')[:content]
      content = content.unwrap if content.respond_to?(:unwrap)
      expect(content).to match(%r{secret="s3cret"})
    end
  end

  it 'renders the unit template with the instances directory' do
    is_expected.to contain_file('/etc/systemd/system/tomcat@.service')
      .with_content(%r{^EnvironmentFile=/usr/local/tomcat_instances/%i/conf/instance.env$})
      .with_content(%r{^EnvironmentFile=-/etc/sysconfig/tomcat-notify$})
      .with_content(%r{^ExecStart=/usr/libexec/tomcat/server$})
      .with_content(%r{^StandardOutput=append:/usr/local/tomcat_instances/%i/logs/catalina.out$})
      .with_content(%r{^PartOf=tomcat.target$})
      .that_notifies('Systemd::Daemon_reload[tomcat@.service]')
  end

  it { is_expected.to contain_file('/etc/systemd/system/tomcat.target').that_notifies('Systemd::Daemon_reload[tomcat.target]') }

  it { is_expected.to contain_service('tomcat').with(name: 'tomcat.target', ensure: 'running', enable: true) }

  it { is_expected.to contain_systemd__timer('tomcat-healthcheck@.timer').without_enable.without_active }

  it 'renders the health check timer with the default settings' do
    is_expected.to contain_file('/etc/systemd/system/tomcat-healthcheck@.timer')
      .with_content(%r{^BindsTo=tomcat@%i.service$})
      .with_content(%r{^OnActiveSec=30min$})
      .with_content(%r{^OnUnitActiveSec=1min$})
      .that_notifies('Systemd::Daemon_reload[tomcat-healthcheck@.timer]')
  end

  it 'renders the health check service' do
    is_expected.to contain_file('/etc/systemd/system/tomcat-healthcheck@.service')
      .with_content(%r{^Requisite=tomcat@%i.service$})
      .with_content(%r{^EnvironmentFile=/usr/local/tomcat_instances/%i/conf/instance.env$})
      .with_content(%r{^EnvironmentFile=-/etc/sysconfig/tomcat-notify$})
      .with_content(%r{^Environment=MAX_FAILURES=5$})
      .with_content(%r{^ExecStart=/usr/libexec/tomcat/healthcheck %i$})
      .that_notifies('Systemd::Daemon_reload[tomcat-healthcheck@.service]')
  end

  def notify_env
    content = catalogue.resource('File', '/etc/sysconfig/tomcat-notify')[:content]
    content.respond_to?(:unwrap) ? content.unwrap : content
  end

  it 'writes the notification settings root only, without email or Slack by default' do
    is_expected.to contain_file('/etc/sysconfig/tomcat-notify').with(owner: 'root', mode: '0600', show_diff: false)
    expect(notify_env).to match(%r{^MAILTO=""$})
    expect(notify_env).to match(%r{^SLACK_WEBHOOK_URL=""$})
  end

  context 'with a list of mail recipients' do
    let(:params) { super().merge(mailto: ['root', 'tomcat-admins@example.org']) }

    it { expect(notify_env).to match(%r{^MAILTO="root tomcat-admins@example.org"$}) }
  end

  it { is_expected.to contain_file('/etc/sysconfig/tomcat-healthcheck').with_ensure('absent') }

  context 'with a Slack webhook' do
    let(:params) { super().merge(slack_webhook_url: sensitive('https://hooks.slack.com/services/T0/B0/x')) }

    it { expect(notify_env).to match(%r{^SLACK_WEBHOOK_URL="https://hooks.slack.com/services/T0/B0/x"$}) }
  end

  context 'with custom health check settings' do
    let(:params) do
      super().merge(healthcheck_max_failures: 7, healthcheck_startup_grace_period: 900, healthcheck_interval: '30s')
    end

    it 'renders seconds and time span strings as given' do
      is_expected.to contain_file('/etc/systemd/system/tomcat-healthcheck@.timer')
        .with_content(%r{^OnActiveSec=900$})
        .with_content(%r{^OnUnitActiveSec=30s$})
    end

    it { is_expected.to contain_file('/etc/systemd/system/tomcat-healthcheck@.service').with_content(%r{^Environment=MAX_FAILURES=7$}) }
  end

  # validate_cmd runs systemd-analyze, which must be installed where the specs run
  context 'with an invalid health check interval' do
    let(:params) { super().merge(healthcheck_interval: '5 fortnights') }

    it { is_expected.to compile.and_raise_error(%r{healthcheck_interval '5 fortnights' is not a valid systemd time span}) }
  end

  it 'installs the tomcat SELinux module' do
    is_expected.to contain_selinux__module('tomcat').with(
      ensure: 'present',
      source_te: 'puppet:///modules/tcif/selinux/tomcat.te',
      source_if: 'puppet:///modules/tcif/selinux/tomcat.if',
      source_fc: 'puppet:///modules/tcif/selinux/tomcat.fc',
      builder: 'refpolicy',
    )
  end

  # files created by the other classes get the module's labels
  it { is_expected.to contain_class('tcif::selinux').that_comes_before('Class[tcif::install]') }

  it { is_expected.to contain_selinux__module('veupathdb_tomcat').with_ensure('absent') }

  it do
    is_expected.to contain_selinux__exec_restorecon('/usr/local/apache-tomcat-9/bin')
      .with_refreshonly(true)
      .that_subscribes_to('Selinux::Module[tomcat]')
  end

  context 'without SELinux' do
    let(:facts) { RSPEC_FACTS.merge('os' => RSPEC_FACTS['os'].merge('selinux' => { 'enabled' => false })) }

    it { is_expected.to compile.with_all_deps }
    it { is_expected.not_to contain_selinux__module('tomcat') }
    it { is_expected.not_to contain_selinux__exec_restorecon('/usr/local/apache-tomcat-9/bin') }
  end

  context 'with a custom instances_dir' do
    let(:params) { super().merge(instances_dir: '/srv/tomcat') }

    it do
      is_expected.to contain_file('/etc/systemd/system/tomcat@.service')
        .with_content(%r{^WorkingDirectory=/srv/tomcat/%i$})
        .with_content(%r{^ReadWritePaths=-/srv/tomcat/%i$})
    end

    it { is_expected.to contain_file('/srv/tomcat/shared/conf/global.env') }
    it { is_expected.to contain_file('/etc/logrotate.d/catalina').with_content(%r{^/srv/tomcat/\*/logs/catalina.out \{$}) }

    it do
      is_expected.to contain_file('/etc/systemd/system/tomcat-healthcheck@.service')
        .with_content(%r{^EnvironmentFile=/srv/tomcat/%i/conf/instance.env$})
    end
  end
end

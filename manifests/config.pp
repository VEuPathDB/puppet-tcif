# Host-wide Tomcat Instance Framework configuration: the instances directory,
# shared files, global.env, the catalina.out logrotate configuration and the
# systemd units.

class tcif::config {

  $instances_dir = $tcif::instances_dir

  file { [
    $instances_dir,
    "${instances_dir}/shared",
    "${instances_dir}/shared/conf",
    "${instances_dir}/shared/webapps",
#     "${instances_dir}/shared/webapps/ROOT",
  ]:
    ensure => directory,
    owner  => 'tomcat',
    group  => $tcif::tomcat_group,
    mode   => '0755',
  }

#   file { "${instances_dir}/shared/conf/cacerts":
#     ensure => file,
#     owner  => 'tomcat',
#     group  => $tcif::tomcat_group,
#     mode   => '0644',
#     source => 'puppet:///modules/tcif/shared/conf/cacerts',
#   }
#
#   file { "${instances_dir}/shared/webapps/ROOT/index.jsp":
#     ensure => file,
#     owner  => 'tomcat',
#     group  => $tcif::tomcat_group,
#     mode   => '0644',
#     source => 'puppet:///modules/tcif/shared/webapps/ROOT/index.jsp',
#   }

  # A change restarts every instance through tomcat.target (PartOf=).
  file { "${instances_dir}/shared/conf/global.env":
    ensure  => file,
    owner   => 'tomcat',
    group   => $tcif::tomcat_group,
    mode    => '0644',
    content => epp('tcif/global.env.epp', {
      catalina_home => $tcif::catalina_home,
      java_home     => $tcif::java_home,
      oracle_home   => $tcif::oracle_home,
    }),
    notify  => Class['tcif::service'],
  }

  file { '/etc/logrotate.d/catalina':
    ensure  => file,
    owner   => 'root',
    group   => 'root',
    mode    => '0644',
    content => epp('tcif/logrotate.epp', {
      instances_dir => $instances_dir,
    }),
  }

  # systemd::unit_file reloads systemd (daemon-reload) when a unit changes.
  # The units are not restarted; tomcat@.service changes apply to each
  # instance on its next restart.
  systemd::unit_file { 'tomcat@.service':
    content => epp('tcif/tomcat@.service.epp', {
      instances_dir => $instances_dir,
      tomcat_group  => $tcif::tomcat_group,
    }),
  }

  systemd::unit_file { 'tomcat.target':
    source => 'puppet:///modules/tcif/tomcat.target',
  }

  # Health check, enabled per instance (tcif::instance healthcheck). A timer
  # change restarts those instances, which restarts their timers.
  ({
    'healthcheck_startup_grace_period' => $tcif::healthcheck_startup_grace_period,
    'healthcheck_interval'             => $tcif::healthcheck_interval,
  }).each |$param, $value| {
      validate_cmd($value, 'systemd-analyze timespan "$(cat % )"', "Provided ${param} '${value}' is not a valid systemd time span. Either fix it or remove the override. ")
  }

  # Notification settings of the health check and the OOM report (mail
  # recipients, Slack webhook), loaded by tomcat@.service and
  # tomcat-healthcheck@.service. Root only: it holds the Slack webhook URL.
  # The health check reads it on each run; an instance (and its OOM report)
  # on its next restart.
  $_slack_webhook_url = $tcif::slack_webhook_url ? {
    Sensitive => $tcif::slack_webhook_url.unwrap,
    default   => $tcif::slack_webhook_url,
  }

  file { '/etc/sysconfig/tomcat-notify':
    ensure    => file,
    owner     => 'root',
    group     => 'root',
    mode      => '0600',
    show_diff => false,
    content   => Sensitive(epp('tcif/tomcat-notify.env.epp', {
      mailto            => [$tcif::mailto].flatten.filter |$m| { $m =~ NotUndef }.join(' '),
      slack_webhook_url => $_slack_webhook_url,
    })),
  }

  # replaced by /etc/sysconfig/tomcat-notify
  file { '/etc/sysconfig/tomcat-healthcheck':
    ensure => absent,
  }

  # tomcat-healthcheck@.timer and tomcat-healthcheck@.service. Neither is
  # enabled or started here: each instance starts its timer (Wants=).
  systemd::timer { 'tomcat-healthcheck@.timer':
    timer_content   => epp('tcif/tomcat-healthcheck@.timer.epp', {
      startup_grace_period => $tcif::healthcheck_startup_grace_period,
      interval             => $tcif::healthcheck_interval,
    }),
    service_content => epp('tcif/tomcat-healthcheck@.service.epp', {
      instances_dir => $instances_dir,
      max_failures  => $tcif::healthcheck_max_failures,
    }),
  }

}

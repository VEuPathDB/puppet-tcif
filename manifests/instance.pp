# Manage an instance of the Tomcat Instance Framework.
#
# The instance directory is created from the skeleton for $template_ver,
# conf/server.xml, conf/tomcat-users.xml and conf/instance.env are rendered
# from templates, and the instance runs as the systemd service
# tomcat@<name>.service (see templates/tomcat@.service.epp).
#
# Usually created by the tcif class from tcif::instances, with
# tcif::instance_defaults deep-merged in. An instance declared on its own gets
# no instance_defaults; ajp13_secret and ajp13_allowedRequestAttributesPattern
# still default to the tcif class parameters.
#
define tcif::instance (
  Integer                                      $http_port,
  Integer                                      $ajp13_port,
  String                                       $tomcat_user,
  String                                       $template_ver,
  Optional[Variant[String, Sensitive[String]]] $ajp13_secret     = undef,
  Optional[String]                             $ajp13_allowedRequestAttributesPattern = undef,
  Enum['running', 'absent']                    $ensure           = 'running',
  Optional[Integer]                            $jmx_port         = undef,
  Optional[Integer]                            $jprofiler_port   = undef,
  Hash[String, Optional[String]]               $catalina_opts    = {},
  Hash[Pattern[/\A[A-Za-z_]\w*\z/], Optional[String]] $env       = {},
  Optional[Variant[String, Sensitive[String]]] $manager_password = undef,
  Hash[String[1], Hash]                        $addons           = {},
  Boolean                                      $public_logs      = false,
  Boolean                                      $healthcheck      = false,
) {

  include tcif

  # Not Class['tcif']: instances from tcif::instances are contained in it.
  # tcif::service is the last of the tcif classes.
  Exec    { require => Class['tcif::service'] }
  File    { require => Class['tcif::service'] }
  Service { require => Class['tcif::service'] }


  $instance_path = "${tcif::instances_dir}/${name}"
  $unit          = "tomcat@${name}.service"

  if ( $ensure == 'absent' ) {
    # do not delete the instance folder, it has logs etc. so it should be removed manually if needed.
    #     exec { "delete-${name}":
    #       command => "rm -rf ${instance_path}",
    #       path    => '/usr/bin:/bin',
    #       onlyif  => "test -d ${instance_path}",
    #       require => Service[$unit],
    #     }

    # we do not use systemd::dropin_file: it leaves the .d directory behind. Removed
    # after the instance is stopped.
    file { "/etc/systemd/system/${unit}.d":
      ensure  => absent,
      force   => true,
      require => Service[$unit],
      notify  => Systemd::Daemon_reload[$unit],
    }
    systemd::daemon_reload { $unit: }
  } else {

    # systemd drop-in: run the instance as its own user. On a change,
    # systemd::dropin_file reloads systemd, then restarts the instance. It
    # also purges unmanaged drop-ins (e.g. from systemctl edit) from the
    # directory (systemd::purge_dropin_dirs).
    systemd::dropin_file { "${unit}-tcif.conf":
      unit     => $unit,
      filename => 'tcif.conf',
      content  => epp('tcif/systemd-dropin.conf.epp', {
        tomcat_user  => $tomcat_user,
        tomcat_group => $tcif::tomcat_group,
        healthcheck  => $healthcheck,
      }),
    }

    # The health check timer is started by the instance (Wants=) and bound to
    # it (BindsTo=), so enabling, disabling or changing it restarts the instance.
    if $healthcheck {
      Systemd::Unit_file['tomcat-healthcheck@.timer'] ~> Service[$unit]
    }

    # Copy the skeleton once; existing files are left alone. 'remote'
    # recursion only visits files present in the skeleton, never runtime
    # content such as webapps or logs.
    # Do not declare directories that exist in the skeleton (conf/...) as
    # separate file resources: Puppet then skips everything below them.
    file { $instance_path:
      ensure  => directory,
      source  => "puppet:///modules/tcif/skeleton/${template_ver}",
      recurse => remote,
      replace => false,
      owner   => $tomcat_user,
      group   => $tcif::tomcat_group,
    }

    file { "${instance_path}/logs":
      ensure  => directory,
      mode    => $public_logs ? { true => '0644', default => '0640' },
      owner   => $tomcat_user,
      group   => $tcif::tomcat_group,
      recurse => false,
      require => File[$instance_path],
    }

    # SELinux labels (tomcat_var_lib_t, logs/ tomcat_log_t) come from the
    # tomcat SELinux module's file contexts (tcif::selinux), which Puppet
    # applies when it creates these files.

    # Changes to the files below restart the instance.

    # properties required by server.xml and the instance_manager status report

    $framework_opts = [
      "-Dhttp.port=${http_port}",
      "-Dajp13.port=${ajp13_port}",
      '-Dshutdown.port=-1',
      "-Dinstance.name=${name}",
      "-Dtcif.root=${tcif::instances_dir}",
      "-DautoDeploy=${tcif::auto_deploy}",
    ]

    # Keys set to undef (~ in hiera, e.g. to drop an instance_defaults entry)
    # are filtered and keys are flattened with the map function. We only need to values from the keys so JMX, MEM etc.
    # are dropped this way.
    $catalina_opts_flat = $catalina_opts
    .filter |$key, $value| { $value =~ NotUndef }
    .map |$key, $value| { regsubst($value, '\s+', ' ', 'G').strip }

#     $all_opts = ($framework_opts + $user_opts).join(' ')

    file { "${instance_path}/conf/instance.env":
      ensure  => file,
      owner   => $tomcat_user,
      group   => $tcif::tomcat_group,
      mode    => '0644',
      content => epp('tcif/instance.env.epp', {
        http_port      => $http_port,
        ajp13_port     => $ajp13_port,
        jmx_port       => $jmx_port,
        jprofiler_port => $jprofiler_port,
        tomcat_user    => $tomcat_user,
        env            => $env.filter |$key, $value| { $value =~ NotUndef },
        catalina_opts  => ($framework_opts + $catalina_opts_flat).join(' '),
      }),
      notify  => Service[$unit],
    }

    # instance values, or the tcif class defaults
    $_ajp13_secret_value = pick_default($ajp13_secret, $tcif::ajp13_secret)
    $_ajp13_pattern      = pick_default($ajp13_allowedRequestAttributesPattern, $tcif::ajp13_allowedRequestAttributesPattern)
    if $_ajp13_secret_value =~ Undef or $_ajp13_pattern =~ Undef {
      fail("tcif::instance ${name}: set ajp13_secret and ajp13_allowedRequestAttributesPattern on the instance or the tcif class")
    }

    $_ajp13_secret = $_ajp13_secret_value ? {
      Sensitive => $_ajp13_secret_value.unwrap,
      default   => $_ajp13_secret_value,
    }

    file { "${instance_path}/conf/server.xml":
      ensure    => file,
      owner     => $tomcat_user,
      group     => $tcif::tomcat_group,
      mode      => '0640',
      show_diff => false,
      content   => Sensitive(epp("tcif/server.xml/${template_ver}.xml.epp", {
        ajp13_secret                             => stdlib::xml_encode($_ajp13_secret),
        ajp13_allowed_request_attributes_pattern => stdlib::xml_encode($_ajp13_pattern),
      })),
      notify    => Service[$unit],
    }

    $_manager_password = $manager_password ? {
      undef     => stdlib::fqdn_rand_string(16, undef, "${name}-manager"),
      Sensitive => $manager_password.unwrap,
      default   => $manager_password,
    }

    # world readable so 'instance_manager manage' works without sudo
    file { "${instance_path}/conf/tomcat-users.xml":
      ensure    => file,
      owner     => $tomcat_user,
      group     => $tcif::tomcat_group,
      mode      => '0644',
      show_diff => false,
      content   => Sensitive(epp('tcif/tomcat-users.xml.epp', {
        manager_password => stdlib::xml_encode($_manager_password),
      })),
      notify    => Service[$unit],
    }

    # Files from addons, e.g. JDBC drivers into shared/lib; each entry gives
    # source, dest and optionally sha256, mode, ensure. Changes restart the
    # instance.
    $addons.each |$addon, $params| {
      tcif::instance_addons { "${name}_${addon}":
        instance_name  => $name,
        instance_path => $instance_path,
        owner         => $tomcat_user,
        group         => $tcif::tomcat_group,
        *             => $params,
      }
    }

  } # $ensure != 'absent'

  service { $unit:
    ensure   => $ensure ? { 'absent' => 'stopped', default => 'running' },
    enable   => $ensure != 'absent',
    provider => 'systemd',
  }

}

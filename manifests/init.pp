# Install the Tomcat Instance Framework, manage its host-wide configuration
# and create the instances in $instances.
#
# Usually included with its parameters from hiera (tcif::<param>). When
# declared with resource-like syntax, declare it before any tcif::instance
# declared outside this class.
#
# Also includes the site dependencies ebrc_yum_repo (the Tomcat packages) and
# ebrc_java (java_home), and creates the tomcat users (tcif::users).
#
# @param catalina_home  Tomcat binary distribution used by all instances.
# @param packages       Tomcat packages to install, e.g. the one providing
#                       catalina_home from the EBRC yum repo.
# @param java_home      Java installation used by all instances.
# @param instances_dir  Base directory for all instances.
# @param oracle_home    Optional Oracle client home; also sets LD_LIBRARY_PATH.
# @param auto_deploy    Value of the Host autoDeploy attribute in server.xml.
# @param tomcat_group   Group owning all instances.
# @param instances      tcif::instance resources to create, keyed by instance
#                       name, with their parameters.
# @param instance_defaults  Default parameters for $instances. Nested hashes
#                       (catalina_opts, env, addons) are merged per key with
#                       the instance's (deep_merge); instance values win and
#                       a catalina_opts/env key set to undef (~) is removed.
# @param ajp13_secret   Default AJP connector secret for all instances; also
#                       the mod_jk worker secret (tcif::modjk_connector).
# @param ajp13_allowedRequestAttributesPattern  Default AJP connector
#                       allowedRequestAttributesPattern for all instances.
# @param healthcheck_max_failures  # of consecutive failed /health probes before
#                       the health check restarts an instance.
# @param healthcheck_startup_grace_period  Time after an instance (re)starts
#                       before its first health check (systemd time span,
#                       e.g. '5min'; a bare number means seconds).
# @param healthcheck_interval  Time between health checks (systemd time span).
# @param mailto         Recipients of the OOM report email: one address or a
#                       list; undef sends none. Instances pick up a change on
#                       their next restart.
# @param slack_webhook_url  Slack incoming webhook URL for the messages the
#                       health check (before it restarts an instance) and the
#                       OOM report send; undef sends none. Instances pick up a
#                       change on their next restart.
#
class tcif (
  Stdlib::AbsolutePath                           $catalina_home,
  Stdlib::AbsolutePath                           $java_home,
  Array[String[1]]                               $packages                          = [],
  Stdlib::AbsolutePath                           $instances_dir                     = '/usr/local/tomcat_instances',
  Optional[Stdlib::AbsolutePath]                 $oracle_home                       = undef,
  Boolean                                        $auto_deploy                       = false,
  String                                         $tomcat_group                      = 'tomcat',
  Hash[String[1], Hash]                          $instances                         = {},
  Hash                                           $instance_defaults                 = {},
  Optional[Variant[String, Sensitive[String]]]   $ajp13_secret                      = undef,
  Optional[String]                               $ajp13_allowedRequestAttributesPattern = undef,
  Integer[1]                                     $healthcheck_max_failures          = 5,
  Systemd::Unit::Timespan                        $healthcheck_startup_grace_period  = '30min',
  Systemd::Unit::Timespan                        $healthcheck_interval              = '1min',
  Optional[Variant[String[1], Array[String[1], 1]]] $mailto                         = undef,
  Optional[Variant[String, Sensitive[String]]]   $slack_webhook_url                 = undef,
) {

  # site dependencies: the EBRC yum repo provides the Tomcat packages,
  # ebrc_java the JVM in java_home
  include ::ebrc_yum_repo
  include ::ebrc_java

  contain tcif::selinux
  contain tcif::users
  contain tcif::install
  contain tcif::config
  contain tcif::service

  # The SELinux module first, so the files the other classes create (and the
  # Tomcat packages install) get its labels (e.g. /usr/libexec/tomcat/server
  # as tomcat_exec_t) right away. The users own the instance files.
  Class['tcif::selinux']
  -> Class['tcif::users']
  -> Class['tcif::install']
  -> Class['tcif::config']
  -> Class['tcif::service']

  Class['ebrc_yum_repo'] -> Class['tcif::install']
  Class['ebrc_java'] -> Class['tcif::config']

  # Instances from hiera (tcif::instances), deep-merged over instance_defaults:
  # nested hashes (catalina_opts, env, addons) are merged per key, instance
  # values win; a catalina_opts/env key set to undef (~) is removed.
  $instances.each |$instance, $instance_params| {
    tcif::instance { $instance:
      * => deep_merge($instance_defaults, $instance_params),
    }
  }

}

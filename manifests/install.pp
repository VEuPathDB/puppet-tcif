# Install the Tomcat packages and the Tomcat Instance Framework tools.
#
# Java comes from ebrc_java, the tomcat group and users from tcif::users.
class tcif::install {

  # e.g. the CATALINA_HOME distribution from the EBRC yum repo
  package { $tcif::packages:
    ensure => installed,
  }

  file { '/usr/bin/instance_manager':
    ensure => file,
    owner  => 'root',
    group  => 'root',
    mode   => '0755',
    source => 'puppet:///modules/tcif/instance_manager',
  }

  file { '/usr/libexec/tomcat':
    ensure => directory,
    owner  => 'root',
    group  => 'root',
    mode   => '0755',
  }

  file { '/usr/libexec/tomcat/server':
    ensure => file,
    owner  => 'root',
    group  => 'root',
    mode   => '0755',
    source => 'puppet:///modules/tcif/server',
  }

  # run by tomcat-healthcheck@.service; not tomcat_exec_t, runs as root
  file { '/usr/libexec/tomcat/healthcheck':
    ensure => file,
    owner  => 'root',
    group  => 'root',
    mode   => '0755',
    source => 'puppet:///modules/tcif/healthcheck',
  }

  # run by the JVM (-XX:OnOutOfMemoryError) as the instance user, in tomcat_t
  file { '/usr/libexec/tomcat/oom-report':
    ensure => file,
    owner  => 'root',
    group  => 'root',
    mode   => '0755',
    source => 'puppet:///modules/tcif/oom-report',
  }

  file { '/etc/profile.d/tcif_bash_completion.sh':
    ensure => file,
    owner  => 'root',
    group  => 'root',
    mode   => '0644',
    source => 'puppet:///modules/tcif/tcif_bash_completion.sh',
  }

}

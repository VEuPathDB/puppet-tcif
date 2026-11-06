# Install an addon file into a TcIF instance, e.g. a JDBC driver into
# shared/lib or a war into webapps. Declared by tcif::instance for each entry
# of its addons parameter.
#
# @param instance_name   The instance, whose service is restarted on changes.
# @param instance_path   The instance directory.
# @param dest            Destination of the file, relative to the instance directory.
# @param owner           Owner of the file.
# @param group           Group of the file.
# @param source          Location of the file; anything puppet/archive accepts
#                        (file://, http(s)://, puppet://, ...).
# @param ensure          'present' or 'absent'.
# @param sha256          Optional sha256 checksum of the source.
# @param mode            Mode of the file.
#
define tcif::instance_addons (
  String[1]                 $instance_name,
  Stdlib::AbsolutePath      $instance_path,
  String[1]                 $source,
  String[1]                 $dest,
  String[1]                 $owner,
  String[1]                 $group,
  Enum['present', 'absent'] $ensure = 'present',
  Optional[String[1]]       $sha256 = undef,
  Stdlib::Filemode          $mode   = '0640',
) {

  $path = "${instance_path}/${dest}"

  $service = Service["tomcat@${instance_name}.service"]

  if $ensure == 'absent' {
    file { $path:
      ensure => absent,
      notify => $service,
    }
  } else {
    archive { $path:
      ensure        => present,
      extract       => false,
      source        => $source,
      checksum      => $sha256,
      checksum_type => $sha256 ? { undef => undef, default => 'sha256' },
      require       => File[$instance_path],
      notify        => $service,
    }

    # ownership and mode only; the content comes from the archive resource
    file { $path:
      ensure  => file,
      owner   => $owner,
      group   => $group,
      mode    => $mode,
      require => Archive[$path],
      notify  => $service,
    }
  }

}

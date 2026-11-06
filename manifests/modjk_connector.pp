# mod_jk workers for all instances in tcif::instances, using the tcif class's
# ajp13_secret as the shared worker secret.
class tcif::modjk_connector {

  include tcif

  $ajp13_secret = $tcif::ajp13_secret ? {
    Sensitive => $tcif::ajp13_secret.unwrap,
    default   => $tcif::ajp13_secret,
  }

  contain '::apache_ext::mod::jk'

  file { '/etc/httpd/conf/workers.properties':
    content => epp('tcif/workers.properties.epp', {
      ajp13_secret => $ajp13_secret,
      instances    => $tcif::instances,
    }),
    require => Class['::apache_ext::mod::jk'],
  }

}

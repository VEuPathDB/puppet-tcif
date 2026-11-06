# Manage tomcat.target, which groups all instances. Restarting it (e.g. on a
# global.env change) restarts every running instance.
class tcif::service {

  service { 'tomcat':
    ensure   => running,
    enable   => true,
    name     => 'tomcat.target',
    provider => 'systemd',
  }

}

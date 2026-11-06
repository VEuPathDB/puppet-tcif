# Tomcat users per EBRC specifications: the tomcat group, the 'tomcat'
# fallback user of the systemd unit template and the users instances run as
# (tcif::instance tomcat_user).
# These are encoded in a manifest instead of
# hiera because these are fixed across all
# use cases. There should never be any reason
# to change them per host.
#
# This requires the users module (git@git.apidb.org:puppet-users), based on
# https://forge.puppetlabs.com/mthibaut/users
class tcif::users {

  $group = 'tomcat'

  realize Group[$group]

  @group { $group:
    ensure => present,
    gid    => '300',
  }

  users { 'tomcat_instances_users':
    require => Group['tomcat'],
    hash    => {
      'tomcat'   => {
        uid        => 300,
        gid        => $group,
        managehome => false,
      },
      'tomcat_1' => {
        uid        => 301,
        gid        => $group,
        managehome => false,
      },
      'tomcat_2' => {
        uid        => 302,
        gid        => $group,
        managehome => false,
      },
      'tomcat_3' => {
        uid        => 303,
        gid        => $group,
        managehome => false,
      },
      'tomcat_4' => {
        uid        => 304,
        gid        => $group,
        managehome => false,
      },
      'tomcat_5' => {
        uid        => 305,
        gid        => $group,
        managehome => false,
      },
      'tomcat_6' => {
        uid        => 306,
        gid        => $group,
        managehome => false,
      },
      'tomcat_7' => {
        uid        => 307,
        gid        => $group,
        managehome => false,
      },
      'tomcat_8' => {
        uid        => 308,
        gid        => $group,
        managehome => false,
      },
      'tomcat_9' => {
        uid        => 309,
        gid        => $group,
        managehome => false,
      },
      'tomcat_a' => {
        uid        => 310,
        gid        => $group,
        managehome => false,
      },
      'tomcat_b' => {
        uid        => 311,
        gid        => $group,
        managehome => false,
      },
      'tomcat_c' => {
        uid        => 312,
        gid        => $group,
        managehome => false,
      },
      'tomcat_d' => {
        uid        => 313,
        gid        => $group,
        managehome => false,
      },
      'tomcat_e' => {
        uid        => 314,
        gid        => $group,
        managehome => false,
      },
      'tomcat_f' => {
        uid        => 317,
        gid        => $group,
        managehome => false,
      },
      'tomcat_g' => {
        uid        => 320,
        gid        => $group,
        managehome => false,
      },
      'tomcat_h' => {
        uid        => 319,
        gid        => $group,
        managehome => false,
      },
      'tomcat_i' => {
        uid        => 321,
        gid        => $group,
        managehome => false,
      },
      'tomcat_j' => {
        uid        => 322,
        gid        => $group,
        managehome => false,
      },
      'tomcat_k' => {
        uid        => 323,
        gid        => $group,
        managehome => false,
      },
      # skip tomcat_l, looks too much like tomcat_1
      'tomcat_m' => {
        uid        => 324,
        gid        => $group,
        managehome => false,
      },
      'tomcat_o' => {
        uid        => 326,
        gid        => $group,
        managehome => false,
      },
    },
  }

}

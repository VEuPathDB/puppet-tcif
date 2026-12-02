# SELinux policy for the Tomcat Instance Framework.
#
# Installs the tcif 'tomcat' policy module (files/selinux/tomcat.{te,if,fc}),
# which replaces the distribution's tomcat module (local modules are
# installed at a higher priority). Instances run in a confined tomcat_t
# domain, with the TcIF paths labeled as the tomcat types.
class tcif::selinux {

  if $facts['os']['selinux']['enabled'] {

    selinux::module { 'tomcat':
      ensure    => 'present',
      source_te => 'puppet:///modules/tcif/selinux/tomcat.te',
      source_if => 'puppet:///modules/tcif/selinux/tomcat.if',
      source_fc => 'puppet:///modules/tcif/selinux/tomcat.fc',
      builder   => 'refpolicy',
    }

    # applies to tomcat_t only;
    # temp rule for initial deploy
    selinux::permissive { 'tomcat_t':
      ensure  => 'present',
      require => Selinux::Module['tomcat'],
    }

    selinux::exec_restorecon { $tcif::instances_dir:
      refreshonly => true,
      subscribe   => Selinux::Module['tomcat'],
    }

    # CATALINA_HOME is not managed by Puppet, so relabel its bin/ (bin_t)
    # when the module changes. Files Puppet manages get their labels on
    # creation and are corrected on later runs.
#     selinux::exec_restorecon { "${tcif::catalina_home}/bin":
#       refreshonly => true,
#       subscribe   => Selinux::Module['tomcat'],
#     }

  }

}

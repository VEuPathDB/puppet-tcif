# An instance declared outside tcif::instances. It gets no
# tcif::instance_defaults; ajp13_secret and ajp13_allowedRequestAttributesPattern
# default to the tcif class parameters.

include ::tcif

tcif::instance { 'TemplateDB':
  http_port     => 9380,
  ajp13_port    => 9309,
  jmx_port      => 9305,
  tomcat_user   => 'tomcat_3',
  template_ver  => '9.0.x',
  catalina_opts => { 'MEM' => '-Xms2g -Xmx2g' },
}

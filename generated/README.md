# Fuchsia LUCI Service Configurations

This directory contains project-specific configuration files for various LUCI
services. Each service's configuration file is denoted by the name of the
service (e.g. luci-notify.cfg refers to the luci-notify configuration). Each
file contains a link to that service's configuration format. All configuration
files are valid protobufs in a text representation.

## Forcing the propagation of these configurations

One may speed up the propagation of these configuration files by visiting the
[luci-config web UI](https://luci-config.appspot.com), logging in, and searching
for `projects/fuchsia`. From there, one may click on the `projects/fuchsia`
search result and click the download icon to force an update.

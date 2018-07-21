local schedulerLib = import 'scheduler.libsonnet';

// Corresponds to ProjectConfig in
// https://github.com/luci/luci-go/blob/master/scheduler/appengine/messages/config.proto
{
  acl_sets: [
    {
      name: 'default',
      acls: [
        {
          role: 0, // READER
          granted_to: 'group:all',
        },
        {
          role: 1, // OWNER
          granted_to: 'group:project-fuchsia-admins',
        },
      ],
    },
    {
      name: 'toolchain-team',
      acls: [
        {
          role: 1, // OWNER
          granted_to: 'group:mdb/fuchsia-toolchain-team',
        }
      ]
    },
  ],
  trigger: schedulerLib.triggers,
  job: schedulerLib.jobs,
}

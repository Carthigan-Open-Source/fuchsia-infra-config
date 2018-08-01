local schedulerLib = import 'scheduler.libsonnet';

// Corresponds to ProjectConfig in
// https://github.com/luci/luci-go/blob/master/scheduler/appengine/messages/config.proto
{
  acl_sets: [
    {
      name: 'default',
      acls: [
        {
          role: 'READER',
          granted_to: 'group:all',
        },
        {
          role: 'OWNER',
          granted_to: 'group:project-fuchsia-admins',
        },
      ],
    },
    {
      name: 'toolchain-team',
      acls: [
        {
          role: 'OWNER',
          granted_to: 'group:mdb/fuchsia-toolchain-team',
        }
      ]
    },
  ],
  trigger: schedulerLib.triggers,
  job: schedulerLib.jobs,
}

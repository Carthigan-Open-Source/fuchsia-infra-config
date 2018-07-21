
local makeGitilesTrigger(idPrefix, triggeredJobs, repo) = {
  id: idPrefix + '-gitiles-trigger',
  acl_sets: ['default'],
  gitiles: {
    repo: repo,
    refs: ['refs/heads/master'],
  },
  triggers: triggeredJobs,
  // This doesn't go into the proto, only used by our jsonnet code to generate
  // jobs.
  jobSchedule:: 'triggered',
};

local makeRollerTrigger(idPrefix, repo) = {
  id: idPrefix + '-roller-trigger',
  acl_sets: ['default'],
  schedule: 'with 30m interval',
  gitiles: {
    repo: repo,
    refs: ['refs/heads/master'],
  },
  triggers: [idPrefix + '-roller'],
  // This doesn't go into the proto, only used by our jsonnet code to generate
  // jobs.
  jobSchedule:: 'triggered',
};

local makeJobs(trigger) = [
  {
    id: triggeredJob,
    acl_sets: trigger.acl_sets,
    schedule: trigger.jobSchedule,
    buildbucket: {
      server: 'cr-buildbucket.appspot.com',
      bucket: 'luci.fuchsia.ci',
      builder: triggeredJob,
    },
  }
  for triggeredJob in trigger.triggers
];

local triggers = [
  makeGitilesTrigger(
      'build-roller',
      ['build-roller'],
      'https://fuchsia.googlesource.com/build'),
  makeGitilesTrigger(
      'buildtools-roller',
      ['buildtools-roller'],
      'https://fuchsia.googlesource.com/buildtools'),
  // TODO: or consistency we should probably change it so all roller triggers
  // have an idPrefix that is the same as the name of the triggered builder.
  makeGitilesTrigger(
      'cr-angle',
      ['cr-angle-roller'],
      'https://chromium.googlesource.com/angle/angle'),
  makeGitilesTrigger(
      'cr-catapult',
      ['cr-catapult-roller'],
      'https://chromium.googlesource.com/catapult'),
  makeGitilesTrigger(
      'cobalt-config',
      ['cobalt-config-roller'],
      'https://cobalt-analytics.googlesource.com/config'),
  makeGitilesTrigger(
      'flutter',
      ['dart-flutter-roller'],
      'https://chromium.googlesource.com/external/github.com/flutter/flutter'
  ),
  makeGitilesTrigger(
      'dart-pkg',
      ['dart-pkg-roller'],
      'https://fuchsia.googlesource.com/third_party/dart-pkg'),
  makeRollerTrigger('garnet', 'https://fuchsia.googlesource.com/garnet'),
  makeRollerTrigger('peridot', 'https://fuchsia.googlesource.com/peridot'),
  makeRollerTrigger('scripts', 'https://fuchsia.googlesource.com/scripts'),
  makeRollerTrigger('syzkaller',
                    'https://fuchsia.googlesource.com/third_party/syzkaller'),
  makeRollerTrigger('zircon', 'https://fuchsia.googlesource.com/zircon'),
];


local jobsFromTriggers = std.flattenArrays([
    makeJobs(t) for t in triggers]);

local jobsNotFromTriggers = [
  {
    id: 'dart-pkg-updater',
    acl_sets: ['default'],
    schedule: '0 17 * * 1-5', // Every weekday at 5 PM UTC.
    buildbucket: {
      server: 'cr-buildbucket.appspot.com',
      bucket: 'luci.fuchsia.ci',
      builder: 'dart-pkg-updater',
    },
  },
];

{
  triggers: triggers,
  jobs: jobsFromTriggers + jobsNotFromTriggers,
}

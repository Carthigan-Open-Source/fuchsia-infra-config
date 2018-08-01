// We might want to write these in Go instead of Jsonnet.
// Advantages of Go:
// * Could potentially re-use validation functions from luci-go code.
// * Will be operating on the final config protos, so no risk of testing
//   something that's different from what we actually use.
// * Perhaps syntactically and conceptually easier for people on our team who
//   are more familiar with imperative than functional programming.
//
// Advantages of Jsonnet:
// * Perhaps more intuitive to have test written in same language as the
//   config.
// * No need to compile the test, just distribute the interpreter and the
//   source.
local buildbucketLib = import 'buildbucket.libsonnet';
local schedulerLib = import 'scheduler.libsonnet';

// We have to call std.set() before calling std.setDiff().
// Unfortunately std.setDiff just silently gives garbage results if the intput
// is a list that's not a set.
local builderNames = std.set([b.name for b in buildbucketLib.builders]);
local buildersFromJobs = std.set([
    j.buildbucket.builder for j in schedulerLib.jobs]);

local buildersWithoutJobs = std.setDiff(builderNames, buildersFromJobs);
local jobsWithoutBuilders = std.setDiff(buildersFromJobs, builderNames);

// TODO: Not sure if there are valid exceptions to either of these.
assert [] == buildersWithoutJobs :
    'Builders without jobs: %s' % std.toString(buildersWithoutJobs);
assert [] == jobsWithoutBuilders :
    'Jobs without builders: %s' % std.toString(jobsWithoutBuilders);

// Arbitrary value, we just need something here besides an assertion.
true

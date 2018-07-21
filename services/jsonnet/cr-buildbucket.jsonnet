local buildbucketLib = import 'buildbucket.libsonnet';

local ciBucket = {
  name: 'luci.fuchsia.ci',
  acl_sets: ['default'],
  acls: [{
    // TODO(garymm): use string enum values instead of ints.
    role: 1, // SCHEDULER
    identity: 'user:luci-scheduler@appspot.gserviceaccount.com'
  }],
  swarming: {
    hostname: 'chromium-swarm.appspot.com',
    url_format: 'https://luci-milo.appspot.com/swarming/task/{task_id}',

    // TODO: Remove builder_defaults and use jsonnet to make these all explicit.
    builder_defaults: {
      swarming_tags: ['allow_milo:1', 'vpython:native-python-wrapper'],
      dimensions: ['pool:luci.fuchsia.ci'],
      recipe: {
        name: 'fuchsia',
        cipd_package: 'fuchsia/infra/recipe_bundles/fuchsia.googlesource.com/infra/recipes',
        properties: ['remote:https://fuchsia.googlesource.com/manifest',
                     'manifest:fuchsia'],
        properties_j: ['packages:["topaz/packages/buildbot"]'],
      },
      execution_timeout_secs: 60 * 60,
    },
    builders: buildbucketLib.builders,
  }
};

local buckets = [ciBucket];

local aclSets = [
  {
    name: 'default',
    acls: [{
      role: 0,  // READER
      group: 'all'
    }],
  },
];

local aclSetsFromBuckets = std.uniq(std.flattenArrays([
    bucket.acl_sets for bucket in buckets]));
local aclSetNames = [a.name for a in aclSets];
local aclSetsFromBucketsNotInAclSetNames = std.setDiff(
    aclSetsFromBuckets, aclSetNames);

assert [] == aclSetsFromBucketsNotInAclSetNames :
     "Referred to in buckets but not defined in aclSets: %s" % std.toString(
         aclSetsFromBucketsNotInAclSetNames);

// Corresponds to BuildbucketCfg in
// http://luci-config.appspot.com/schemas/projects:buildbucket.cfg
{
  buckets: buckets,
  acl_sets: aclSets,
}

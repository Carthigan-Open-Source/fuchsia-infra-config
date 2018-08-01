local buildbucketLib = import 'buildbucket.libsonnet';

local ciBucket = {
  name: 'luci.fuchsia.ci',
  acl_sets: ['default'],
  acls: [{
    role: 'SCHEDULER',
    identity: 'user:luci-scheduler@appspot.gserviceaccount.com'
  }],
  swarming: {
    hostname: 'chromium-swarm.appspot.com',
    url_format: 'https://luci-milo.appspot.com/swarming/task/{task_id}',
    builders: buildbucketLib.builders,
  }
};

local buckets = [ciBucket];

local aclSets = [
  {
    name: 'default',
    acls: [{
      role: 'READER',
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
     'Referred to in buckets but not defined in aclSets: %s' % std.toString(
         aclSetsFromBucketsNotInAclSetNames);

// Corresponds to BuildbucketCfg in
// http://luci-config.appspot.com/schemas/projects:buildbucket.cfg
{
  buckets: buckets,
  acl_sets: aclSets,
}

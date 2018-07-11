local auto_roller_template = {
  "execution_timeout_secs": 100 * 60,
  "dimensions": ["os:Linux"],
  "recipe": {
    "name": "fuchsia_roller",
    "properties_j": [
      "poll_timeout_secs:5400",
      "$kitchen:{\"git_auth\": true}",
    ],
  },
};

local build_roller = auto_roller_template {
  "name": "build-roller",
  "recipe"+: {
    "properties_j"+: [
      "project:garnet",
      "remote:https://fuchsia.googlesource.com/garnet",
      "manifest:manifest/minimal",
      "import_in:manifest/garnet",
      "import_from:build",
    ]
  },
  service_account: "third-party-roller@fuchsia-infra.iam.gserviceaccount.com",
};

local rollers = [
  build_roller,
];
local builders = rollers;

local ci_bucket = {
  "name": "luci.fuchsia.ci",
  // TODO(garymm): assert this exists in the top level acl_sets.
  "acl_sets": ["default"],
  "acls": [{
    // TODO(garymm): use string enum values instead of ints.
    "role": 1, // SCHEDULER
    "identity": "user:luci-scheduler@appspot.gserviceaccount.com"
  }],

  "swarming": {
    "hostname": "chromium-swarm.appspot.com",
    "url_format": "https://luci-milo.appspot.com/swarming/task/{task_id}",

    "builder_defaults": {
      "swarming_tags": ["allow_milo:1", "vpython:native-python-wrapper"],
      "dimensions": ["pool:luci.fuchsia.ci"],
      "recipe": {
        "name": "fuchsia",
        "cipd_package": "fuchsia/infra/recipe_bundles/fuchsia.googlesource.com/infra/recipes",
        "properties": ["remote:https://fuchsia.googlesource.com/manifest",
                       "manifest:fuchsia"],
        "properties_j": ["packages:[\"topaz/packages/buildbot\"]"],
      },
      "execution_timeout_secs": 60 * 60,
    },
    "builders": builders,
  }
};

// Actual config. Corresponds to BuildbucketCfg in
// http://luci-config.appspot.com/schemas/projects:buildbucket.cfg
{
  "buckets": [ci_bucket],
  "acl_sets": [{
    "name": "default",
    "acls": [{
      "role": 0,  // READER
      "group": "all"
    }]
  }],
}

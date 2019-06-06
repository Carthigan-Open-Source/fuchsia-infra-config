#!/usr/bin/env lucicfg

# Copyright 2019 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

# This is Starlark code that gets intepreted by the lucicfg tool, which
# generates text-format protocol buffer config files.
# This file should be executable, meaning you can run it directly in order
# to regenerate the text-format configs.
# Documentation for the starlark functions used:
# https://chromium.googlesource.com/infra/luci/luci-go/+/master/lucicfg/doc/

# Style conventions:
#  * In general follow Google Python style:
#    http://google.github.io/styleguide/pyguide.html
#  * Format with YAPF.
#  * For dict keys and function args, put "name" first, then alphabetize
#    everything after that.
#  * For functions that wrap a recipe, avoid duplicating the documentation of
#    what recipe properties exist and what they are. Instead, point to the
#    recipe source.

load("//lib/accounts.star", "accounts", "fuchsia_infra_account")

# Defaults

# https://groups.google.com/a/google.com/d/topic/luci-eng/7A3qTsDTHKw/discussion
luci.builder.defaults.swarming_tags.set([
    "allow_milo:1", # TODO(garymm): Remove, this is a no-op.
    "vpython:native-python-wrapper"])
luci.recipe.defaults.cipd_package.set(
    "fuchsia/infra/recipe_bundles/fuchsia.googlesource.com/infra/recipes")
luci.recipe.defaults.cipd_version.set("refs/heads/master")

# Constants.

# Dict encoding of a Header message. For definition see
# https://chromium.googlesource.com/infra/luci/luci-go/+/master/milo/api/config/project.proto
CONSOLE_HEADER = {
    "links": [
        {
            "name":
                "Fuchsia",
            "links": [{
                "text": "source",
                "url": "https://fuchsia.googlesource.com"
            },
                      {
                          "text": "reviews",
                          "url": "https://fuchsia-review.googlesource.com"
                      }]
        },
        {
            "name":
                "Docs",
            "links": [
                {
                    "text":
                        "main",
                    "url":
                        "https://fuchsia.googlesource.com/fuchsia/+/master/docs/README.md",
                },
                {
                    "text":
                        "book",
                    "url":
                        "https://fuchsia.googlesource.com/fuchsia/+/HEAD/docs/the-book/README.md",
                },
                {
                    "text":
                        "glossary",
                    "url":
                        "https://fuchsia.googlesource.com/fuchsia/+/master/docs/glossary.md",
                }
            ],
        }
    ],
    "console_groups": [{
        "title": {
            "text": "Fuchsia"
        },
        "console_ids": [
            "fuchsia/fuchsia",
            "fuchsia/experiences",
            "fuchsia/topaz",
            "fuchsia/global_ci",
        ]
    }],
    "tree_status_host": "fuchsia-stem-status.appspot.com",
}
CQ_REFS = ["refs/heads/.+"]
RETRY_CONFIG = cq.retry_config(single_quota=1,
                               global_quota=2,
                               failure_weight=1,
                               transient_failure_weight=1,
                               timeout_weight=2)
SWARMING_HOST = "chromium-swarm.appspot.com"


# Helper functions
def _repo_url_to_luci_object_name(repo_url):
    """Takes a git repository URL and returns a name for a LUCI object.

    Examples:
        https://foo.googlesource.com/bar/baz -> foo-bar-baz
        https://foo.other-domain.com/bar/baz -> foo.other-domain.com-bar-baz
    """
    domain_and_path = repo_url.split("://")[1].split("/")
    domain = domain_and_path[0]
    path = domain_and_path[1:]
    prefix = ""
    if domain.endswith(".googlesource.com"):
        prefix = domain[:-len(".googlesource.com")] + "-"
    return prefix + "-".join(path)


def cq_group_name(repo_url):
    """Returns the name to be passed to cq_group for a repo."""
    return _repo_url_to_luci_object_name(repo_url)


def cq_group(repos, tree_status_host=None):
    luci.cq_group(name=cq_group_name(repos[0]),
                  retry_config=RETRY_CONFIG,
                  tree_status_host=tree_status_host,
                  watch=[cq.refset(repo,
                                   refs=CQ_REFS) for repo in repos])


# End helpers and constants. Below we actually generate the config.

lucicfg.config(fail_on_warnings=True)

luci.project(name="fuchsia",
             acls=[
                 acl.entry(roles=[
                     acl.BUILDBUCKET_READER,
                     acl.LOGDOG_READER,
                     acl.SCHEDULER_READER,
                 ],
                           groups=["all"]),
                 acl.entry(roles=[acl.PROJECT_CONFIGS_READER],
                           groups=["all"]),
                 acl.entry(roles=[acl.SCHEDULER_OWNER],
                           groups=["project-fuchsia-admins"]),
                 acl.entry(roles=[acl.CQ_COMMITTER],
                           groups=["project-fuchsia-committers"]),
                 acl.entry(roles=[acl.CQ_DRY_RUNNER],
                           groups=["project-fuchsia-tryjob-access"]),
                 acl.entry(roles=[acl.LOGDOG_WRITER],
                           groups=["luci-logdog-fuchsia-writers"]),
             ],
             buildbucket="cr-buildbucket.appspot.com",
             logdog="luci-logdog.appspot.com",
             milo="luci-milo.appspot.com",
             notify="luci-notify.appspot.com",
             scheduler="luci-scheduler.appspot.com",
             swarming=SWARMING_HOST)

luci.cq(submit_max_burst=4, submit_burst_delay=8 * time.minute)

# Local post-submit
luci.bucket(name="ci",
            acls=[
                acl.entry(roles=[acl.BUILDBUCKET_TRIGGERER,
                                 acl.SCHEDULER_TRIGGERER],
                          users=[
                              accounts.FUCHSIA_CI,
                              accounts.FUCHSIA_PROD,
                              accounts.INFRA_CI,
                              accounts.LUCI_SCHEDULER,
                              accounts.TOOLS_CI,
                          ]),
                acl.entry(roles=[acl.SCHEDULER_OWNER],
                          groups=["mdb/fuchsia-toolchain-team"]),
            ])
# Global (based on //integration) post-submit
luci.bucket(name="global.ci",
            acls=[
                acl.entry(roles=[acl.BUILDBUCKET_TRIGGERER],
                          users=[
                              accounts.INFRA_CI,
                              accounts.LUCI_SCHEDULER,
                          ])
            ])
# Used to build prebuilts
luci.bucket(name="prod",
            acls=[
                acl.entry(roles=[acl.BUILDBUCKET_TRIGGERER],
                          users=[
                              accounts.FUCHSIA_PROD,
                              accounts.LUCI_SCHEDULER,
                          ]),
                acl.entry(roles=[acl.SCHEDULER_OWNER],
                          groups=["mdb/fuchsia-toolchain-team"]),
            ])
# Local presubmit
luci.bucket(name="try",
            acls=[
                acl.entry(roles=[acl.BUILDBUCKET_TRIGGERER],
                          users=[
                              accounts.FUCHSIA_PROD,
                              accounts.INFRA_TRY,
                              accounts.TOOLS_CI,
                          ],
                          groups=["project-fuchsia-tryjob-access"])
            ])

luci.logdog(gs_bucket="fuchsia-logdog")

luci.milo(logo="https://storage.googleapis.com/fuchsia-infra/logo/fuchsia.svg")

luci.builder(
    name="aemu-linux-x64",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="aemu",
                          ),
    execution_timeout=1 * time.hour,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="aemu-mac-x64",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "os": "Mac",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="aemu",
                          ),
    execution_timeout=1 * time.hour,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="bloaty-arm64-linux",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="bloaty",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "platform": "linux-arm64",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("tools-ci-builder"),
)
luci.builder(
    name="bloaty-x64-linux",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="bloaty",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "platform": "linux-amd64",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("tools-ci-builder"),
)
luci.builder(
    name="bloaty-x64-mac",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "os": "Mac",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="bloaty",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "platform": "mac-amd64",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("tools-ci-builder"),
)
luci.builder(
    name="breakpad-x64-linux",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="breakpad_tools",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "cipd_target": "linux-amd64",
        "gcs_bucket": "fuchsia-build",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("infra-ci-builder"),
)
luci.builder(
    name="bringup-arm64-asan-qemu_kvm",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/arm64.gni",
        "build.board": "boards/arm64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:bringup"],
        "build.product": "products/bringup.gni",
        "build.run_tests": True,
        "build.target": "arm64",
        "build.variants": ["asan",
                           "host_asan"],
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "device_type": "QEMU",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:bringup"],
        "pave": False,
        "product": "products/bringup.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "arm64",
        "test.device_type": "QEMU",
        "test.pave": False,
        "test.test_in_shards": False,
        "test.timeout_secs": 1800,
        "test_in_shards": False,
        "test_timeout_secs": 2700,
        "variants": ["asan",
                     "host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="bringup-arm64-clang-qemu_kvm",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/arm64.gni",
        "build.board": "boards/arm64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:bringup"],
        "build.product": "products/bringup.gni",
        "build.run_tests": True,
        "build.target": "arm64",
        "build.variants": ["clang"],
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "device_type": "QEMU",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:bringup"],
        "pave": False,
        "product": "products/bringup.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "arm64",
        "test.device_type": "QEMU",
        "test.pave": False,
        "test.test_in_shards": False,
        "test.timeout_secs": 1800,
        "test_in_shards": False,
        "test_timeout_secs": 1800,
        "variants": ["clang"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="bringup-arm64-gcc-qemu_kvm",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/arm64.gni",
        "build.board": "boards/arm64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:bringup"],
        "build.product": "products/bringup.gni",
        "build.run_tests": True,
        "build.target": "arm64",
        "build.variants": ["host_asan"],
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "device_type": "QEMU",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:bringup"],
        "pave": False,
        "product": "products/bringup.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "arm64",
        "test.device_type": "QEMU",
        "test.pave": False,
        "test.test_in_shards": False,
        "test.timeout_secs": 1800,
        "test_in_shards": False,
        "test_timeout_secs": 1800,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="bringup-x64-asan-qemu_kvm",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:bringup"],
        "build.product": "products/bringup.gni",
        "build.run_tests": True,
        "build.target": "x64",
        "build.variants": ["asan",
                           "host_asan"],
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "device_type": "QEMU",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:bringup"],
        "pave": False,
        "product": "products/bringup.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "x64",
        "test.device_type": "QEMU",
        "test.pave": False,
        "test.test_in_shards": False,
        "test.timeout_secs": 1800,
        "test_in_shards": False,
        "test_timeout_secs": 1800,
        "variants": ["asan",
                     "host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="bringup-x64-clang-qemu_kvm",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:bringup"],
        "build.product": "products/bringup.gni",
        "build.run_tests": True,
        "build.target": "x64",
        "build.variants": ["clang"],
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "device_type": "QEMU",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:bringup"],
        "pave": False,
        "product": "products/bringup.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "x64",
        "test.device_type": "QEMU",
        "test.pave": False,
        "test.test_in_shards": False,
        "test.timeout_secs": 1800,
        "test_in_shards": False,
        "test_timeout_secs": 1800,
        "variants": ["clang"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="bringup-x64-gcc-qemu_kvm",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:bringup"],
        "build.product": "products/bringup.gni",
        "build.run_tests": True,
        "build.target": "x64",
        "build.variants": ["host_asan"],
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "device_type": "QEMU",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:bringup"],
        "pave": False,
        "product": "products/bringup.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "x64",
        "test.device_type": "QEMU",
        "test.pave": False,
        "test.test_in_shards": False,
        "test.timeout_secs": 1800,
        "test_in_shards": False,
        "test_timeout_secs": 1800,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="clang-x64-linux",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "32",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="clang_toolchain",
                          ),
    execution_timeout=5 * time.hour,
    notifies=[
        luci.notifier(
            name="clang-x64-linux-notifier",
            on_failure=True,
            notified_by=[
                "ci/clang-x64-linux",
                "ci/clang-x64-mac",
                "ci/dart-x64-linux",
                "ci/dart-x64-mac",
                "ci/gcc-x64-linux",
                "ci/gcc-x64-mac",
                "ci/go-x64-linux",
                "ci/go-x64-mac",
                "ci/rust-x64-linux",
                "ci/rust-x64-mac"
            ],
            notify_emails=["fuchsia-toolchain-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "platform": "linux-amd64",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="clang-x64-mac",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "24",
        "os": "Mac",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="clang_toolchain",
                          ),
    execution_timeout=5 * time.hour,
    notifies=[
        luci.notifier(
            name="clang-x64-linux-notifier",
            on_failure=True,
            notified_by=[
                "ci/clang-x64-linux",
                "ci/clang-x64-mac",
                "ci/dart-x64-linux",
                "ci/dart-x64-mac",
                "ci/gcc-x64-linux",
                "ci/gcc-x64-mac",
                "ci/go-x64-linux",
                "ci/go-x64-mac",
                "ci/rust-x64-linux",
                "ci/rust-x64-mac"
            ],
            notify_emails=["fuchsia-toolchain-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "platform": "mac-amd64",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="cobalt-x64-linux",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="cobalt",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="cobalt_prober-x64-debug-notifier",
            on_failure=True,
            notified_by=["ci/cobalt_prober-x64-debug",
                         "ci/cobalt-x64-linux"],
            notify_emails=["cobalt-alerts@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "cobalt",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/manifest",
        "target": "x64",
    },
    schedule="with 20m interval",
    service_account=fuchsia_infra_account("cobalt-ci-builder"),
)
luci.builder(
    name="cobalt-x64-rel-build-only",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="cobalt-x64-rel-build-only-notifier",
            on_failure=True,
            notified_by=["ci/cobalt-x64-rel-build-only"],
            notify_emails=["cobalt-alerts@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.build_type": "release",
        "build.exclude_images": True,
        "build.packages": ["//src/cobalt:tests", "//src/lib/cobalt:tests"],
        "build.product": "products/core.gni",
        "build.target": "x64",
        "build_type": "release",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "exclude_images": True,
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//src/cobalt:tests", "//src/lib/cobalt:tests"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "target": "x64",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="cobalt_prober-x64-debug",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="cobalt_prober-x64-debug-notifier",
            on_failure=True,
            notified_by=["ci/cobalt_prober-x64-debug",
                         "ci/cobalt-x64-linux"],
            notify_emails=["cobalt-alerts@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.build_type":
            "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product":
            "products/core.gni",
        "build.run_tests":
            True,
        "build.target":
            "x64",
        "build.variants": ["host_asan"],
        "build_type":
            "debug",
        "checkout.manifest":
            "flower",
        "checkout.project":
            "integration",
        "checkout.remote":
            "https://fuchsia.googlesource.com/integration",
        "checkout.repo":
            "fuchsia",
        "gcs_bucket":
            "fuchsia-build",
        "manifest":
            "flower",
        "packages": ["//bundles/buildbot:core"],
        "product":
            "products/core.gni",
        "project":
            "integration",
        "remote":
            "https://fuchsia.googlesource.com/integration",
        "repo":
            "fuchsia",
        "run_tests":
            True,
        "runtests_args":
            "-t cobalt_testapp_no_environment '/pkgfs/packages/*/*/test/disabled'",
        "target":
            "x64",
        "test.test_in_shards":
            False,
        "test.timeout_secs":
            1800,
        "test_in_shards":
            False,
        "test_timeout_secs":
            1800,
        "variants": ["host_asan"],
    },
    schedule="with 10m interval",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="dart-x64-linux",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "32",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="dart_toolchain",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="clang-x64-linux-notifier",
            on_failure=True,
            notified_by=[
                "ci/clang-x64-linux",
                "ci/clang-x64-mac",
                "ci/dart-x64-linux",
                "ci/dart-x64-mac",
                "ci/gcc-x64-linux",
                "ci/gcc-x64-mac",
                "ci/go-x64-linux",
                "ci/go-x64-mac",
                "ci/rust-x64-linux",
                "ci/rust-x64-mac"
            ],
            notify_emails=["fuchsia-toolchain-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    schedule="triggered",
    triggering_policy=scheduler.policy(kind=scheduler.GREEDY_BATCHING_KIND,
                                       max_concurrent_invocations=2,
                                       max_batch_size=1),
    service_account=fuchsia_infra_account("tools-ci-builder"),
)
luci.builder(
    name="dart-x64-mac",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "24",
        "os": "Mac",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="dart_toolchain",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="clang-x64-linux-notifier",
            on_failure=True,
            notified_by=[
                "ci/clang-x64-linux",
                "ci/clang-x64-mac",
                "ci/dart-x64-linux",
                "ci/dart-x64-mac",
                "ci/gcc-x64-linux",
                "ci/gcc-x64-mac",
                "ci/go-x64-linux",
                "ci/go-x64-mac",
                "ci/rust-x64-linux",
                "ci/rust-x64-mac"
            ],
            notify_emails=["fuchsia-toolchain-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    schedule="triggered",
    triggering_policy=scheduler.policy(kind=scheduler.GREEDY_BATCHING_KIND,
                                       max_concurrent_invocations=2,
                                       max_batch_size=1),
    service_account=fuchsia_infra_account("tools-ci-builder"),
)
luci.builder(
    name="doc-checker",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="doc_checker",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.variants": ["host_asan"],
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="ffmpeg",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="ffmpeg",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("garnet-ci-builder"),
)
luci.builder(
    name="firebase-docs",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="firebase_docs",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$kitchen": {
            "firebase_auth": True,
        },
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "generators": ["rustdoc"],
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("firebase-hosting-deployer"),
)
luci.builder(
    name="fonts",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fonts",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("tools-ci-builder"),
)
luci.builder(
    name="fuchsia-arm64-asan",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="zircon-arm64-asan-qemu_kvm-notifier",
            on_failure=True,
            notified_by=[
                "ci/zircon-arm64-asan-qemu_kvm",
                "ci/zircon-arm64-clang-no_opt-build_only",
                "ci/zircon-arm64-clang-qemu_kvm",
                "ci/zircon-arm64-gcc-no_opt-build_only",
                "ci/zircon-arm64-clang-release-build_only",
                "ci/zircon-arm64-gcc-qemu_kvm",
                "ci/zircon-x64-asan-qemu_kvm",
                "ci/zircon-x64-clang-no_opt-build_only",
                "ci/zircon-arm64-gcc-release-build_only",
                "ci/zircon-x64-clang-qemu_kvm",
                "ci/zircon-x64-gcc-no_opt-build_only",
                "ci/zircon-x64-clang-release-build_only",
                "ci/zircon-x64-gcc-qemu_kvm",
                "ci/zircon-x64-gcc-release-build_only",
                "ci/fuchsia-arm64-asan",
                "ci/fuchsia-arm64-debug",
                "ci/fuchsia-arm64-debug-build_default",
                "ci/fuchsia-arm64-release",
                "ci/fuchsia-x64-asan",
                "ci/fuchsia-x64-debug",
                "ci/fuchsia-x64-debug-build_default",
                "ci/fuchsia-x64-release",
                "ci/topaz-arm64-debug",
                "ci/topaz-arm64-debug-build_default",
                "ci/topaz-arm64-release",
                "ci/topaz-x64-debug",
                "ci/topaz-x64-debug-build_default",
                "ci/topaz-x64-release"
            ],
            notify_emails=["fuchsia-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/arm64.gni",
        "build.board": "boards/arm64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "arm64",
        "build.variants": ["asan",
                           "host_asan"],
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "arm64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 2700,
        "variants": ["asan",
                     "host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-arm64-asan-subbuild",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia/build",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-arm64-debug",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="zircon-arm64-asan-qemu_kvm-notifier",
            on_failure=True,
            notified_by=[
                "ci/zircon-arm64-asan-qemu_kvm",
                "ci/zircon-arm64-clang-no_opt-build_only",
                "ci/zircon-arm64-clang-qemu_kvm",
                "ci/zircon-arm64-gcc-no_opt-build_only",
                "ci/zircon-arm64-clang-release-build_only",
                "ci/zircon-arm64-gcc-qemu_kvm",
                "ci/zircon-x64-asan-qemu_kvm",
                "ci/zircon-x64-clang-no_opt-build_only",
                "ci/zircon-arm64-gcc-release-build_only",
                "ci/zircon-x64-clang-qemu_kvm",
                "ci/zircon-x64-gcc-no_opt-build_only",
                "ci/zircon-x64-clang-release-build_only",
                "ci/zircon-x64-gcc-qemu_kvm",
                "ci/zircon-x64-gcc-release-build_only",
                "ci/fuchsia-arm64-asan",
                "ci/fuchsia-arm64-debug",
                "ci/fuchsia-arm64-debug-build_default",
                "ci/fuchsia-arm64-release",
                "ci/fuchsia-x64-asan",
                "ci/fuchsia-x64-debug",
                "ci/fuchsia-x64-debug-build_default",
                "ci/fuchsia-x64-release",
                "ci/topaz-arm64-debug",
                "ci/topaz-arm64-debug-build_default",
                "ci/topaz-arm64-release",
                "ci/topaz-x64-debug",
                "ci/topaz-x64-debug-build_default",
                "ci/topaz-x64-release"
            ],
            notify_emails=["fuchsia-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/arm64.gni",
        "build.board": "boards/arm64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "arm64",
        "build.variants": ["host_asan"],
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "arm64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-arm64-debug-build_default",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="zircon-arm64-asan-qemu_kvm-notifier",
            on_failure=True,
            notified_by=[
                "ci/zircon-arm64-asan-qemu_kvm",
                "ci/zircon-arm64-clang-no_opt-build_only",
                "ci/zircon-arm64-clang-qemu_kvm",
                "ci/zircon-arm64-gcc-no_opt-build_only",
                "ci/zircon-arm64-clang-release-build_only",
                "ci/zircon-arm64-gcc-qemu_kvm",
                "ci/zircon-x64-asan-qemu_kvm",
                "ci/zircon-x64-clang-no_opt-build_only",
                "ci/zircon-arm64-gcc-release-build_only",
                "ci/zircon-x64-clang-qemu_kvm",
                "ci/zircon-x64-gcc-no_opt-build_only",
                "ci/zircon-x64-clang-release-build_only",
                "ci/zircon-x64-gcc-qemu_kvm",
                "ci/zircon-x64-gcc-release-build_only",
                "ci/fuchsia-arm64-asan",
                "ci/fuchsia-arm64-debug",
                "ci/fuchsia-arm64-debug-build_default",
                "ci/fuchsia-arm64-release",
                "ci/fuchsia-x64-asan",
                "ci/fuchsia-x64-debug",
                "ci/fuchsia-x64-debug-build_default",
                "ci/fuchsia-x64-release",
                "ci/topaz-arm64-debug",
                "ci/topaz-arm64-debug-build_default",
                "ci/topaz-arm64-release",
                "ci/topaz-x64-debug",
                "ci/topaz-x64-debug-build_default",
                "ci/topaz-x64-release"
            ],
            notify_emails=["fuchsia-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/arm64.gni",
        "build.board": "boards/arm64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.target": "arm64",
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "ninja_targets": [":default"],
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "target": "arm64",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-arm64-debug-build_default-subbuild",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia/build",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-arm64-debug-clang_ci",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "32",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/arm64.gni",
        "build.board": "boards/arm64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "arm64",
        "build.variants": ["host_asan"],
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "arm64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-arm64-debug-clang_ci-subbuild",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "32",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia/build",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-arm64-debug-clang_prod",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "32",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/arm64.gni",
        "build.board": "boards/arm64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "arm64",
        "build.variants": ["host_asan"],
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "arm64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-arm64-debug-clang_prod-subbuild",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "32",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia/build",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-arm64-debug-mac-build_default",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "os": "Mac",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=2 * time.hour,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/arm64.gni",
        "build.board": "boards/arm64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.target": "arm64",
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "ninja_targets": [":default"],
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "target": "arm64",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-arm64-debug-subbuild",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia/build",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-arm64-debug-vim2",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/arm64.gni",
        "build.board": "boards/arm64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "arm64",
        "build.variants": ["host_asan"],
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "device_type": "Khadas Vim2 Max",
        "environment_label": "vim2",
        "environment_tags": ["vim2"],
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "arm64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 2400,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-arm64-debug-vim2-subbuild",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia/build",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-arm64-fuzz_asan",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board":
            "boards/arm64.gni",
        "build.board":
            "boards/arm64.gni",
        "build.build_type":
            "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product":
            "products/core.gni",
        "build.target":
            "arm64",
        "build_type":
            "debug",
        "checkout.manifest":
            "flower",
        "checkout.project":
            "integration",
        "checkout.remote":
            "https://fuchsia.googlesource.com/integration",
        "checkout.repo":
            "fuchsia",
        "gcs_bucket":
            "fuchsia-build",
        "manifest":
            "flower",
        "packages": ["//bundles/buildbot:core"],
        "product":
            "products/core.gni",
        "project":
            "integration",
        "remote":
            "https://fuchsia.googlesource.com/integration",
        "repo":
            "fuchsia",
        "target":
            "arm64",
        "variants": [
            "{variant=\"asan-fuzzer\" target_type=[\"fuzzed_executable\"]}"
        ],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-arm64-fuzz_asan-subbuild",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia/build",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-arm64-fuzz_ubsan",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board":
            "boards/arm64.gni",
        "build.board":
            "boards/arm64.gni",
        "build.build_type":
            "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product":
            "products/core.gni",
        "build.target":
            "arm64",
        "build_type":
            "debug",
        "checkout.manifest":
            "flower",
        "checkout.project":
            "integration",
        "checkout.remote":
            "https://fuchsia.googlesource.com/integration",
        "checkout.repo":
            "fuchsia",
        "gcs_bucket":
            "fuchsia-build",
        "manifest":
            "flower",
        "packages": ["//bundles/buildbot:core"],
        "product":
            "products/core.gni",
        "project":
            "integration",
        "remote":
            "https://fuchsia.googlesource.com/integration",
        "repo":
            "fuchsia",
        "target":
            "arm64",
        "variants": [
            "{variant=\"ubsan-fuzzer\" target_type=[\"fuzzed_executable\"]}"
        ],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-arm64-fuzz_ubsan-subbuild",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia/build",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-arm64-lto",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/arm64.gni",
        "build.board": "boards/arm64.gni",
        "build.build_type": "lto",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "arm64",
        "build.variants": ["host_asan"],
        "build_type": "lto",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "arm64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-arm64-lto-subbuild",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia/build",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-arm64-profile",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=2 * time.hour,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/arm64.gni",
        "build.board": "boards/arm64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "arm64",
        "build.variants": ["host_asan"],
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "arm64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "variants": ["profile"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-arm64-profile-subbuild",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia/build",
                          ),
    execution_timeout=2 * time.hour,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-arm64-profile-vim2",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=2 * time.hour,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/arm64.gni",
        "build.board": "boards/arm64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "arm64",
        "build.variants": ["host_asan"],
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "device_type": "Khadas Vim2 Max",
        "environment_label": "vim2",
        "environment_tags": ["vim2"],
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "arm64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "variants": ["profile"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-arm64-profile-vim2-subbuild",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia/build",
                          ),
    execution_timeout=2 * time.hour,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-arm64-release",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="zircon-arm64-asan-qemu_kvm-notifier",
            on_failure=True,
            notified_by=[
                "ci/zircon-arm64-asan-qemu_kvm",
                "ci/zircon-arm64-clang-no_opt-build_only",
                "ci/zircon-arm64-clang-qemu_kvm",
                "ci/zircon-arm64-gcc-no_opt-build_only",
                "ci/zircon-arm64-clang-release-build_only",
                "ci/zircon-arm64-gcc-qemu_kvm",
                "ci/zircon-x64-asan-qemu_kvm",
                "ci/zircon-x64-clang-no_opt-build_only",
                "ci/zircon-arm64-gcc-release-build_only",
                "ci/zircon-x64-clang-qemu_kvm",
                "ci/zircon-x64-gcc-no_opt-build_only",
                "ci/zircon-x64-clang-release-build_only",
                "ci/zircon-x64-gcc-qemu_kvm",
                "ci/zircon-x64-gcc-release-build_only",
                "ci/fuchsia-arm64-asan",
                "ci/fuchsia-arm64-debug",
                "ci/fuchsia-arm64-debug-build_default",
                "ci/fuchsia-arm64-release",
                "ci/fuchsia-x64-asan",
                "ci/fuchsia-x64-debug",
                "ci/fuchsia-x64-debug-build_default",
                "ci/fuchsia-x64-release",
                "ci/topaz-arm64-debug",
                "ci/topaz-arm64-debug-build_default",
                "ci/topaz-arm64-release",
                "ci/topaz-x64-debug",
                "ci/topaz-x64-debug-build_default",
                "ci/topaz-x64-release"
            ],
            notify_emails=["fuchsia-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/arm64.gni",
        "build.board": "boards/arm64.gni",
        "build.build_type": "release",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "arm64",
        "build.variants": ["host_asan"],
        "build_type": "release",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "arm64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-arm64-release-clang_ci",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "32",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/arm64.gni",
        "build.board": "boards/arm64.gni",
        "build.build_type": "release",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "arm64",
        "build.variants": ["host_asan"],
        "build_type": "release",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "arm64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-arm64-release-clang_prod",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "32",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/arm64.gni",
        "build.board": "boards/arm64.gni",
        "build.build_type": "release",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "arm64",
        "build.variants": ["host_asan"],
        "build_type": "release",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "arm64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-arm64-release-qemu_ssh",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/arm64.gni",
        "build.board": "boards/arm64.gni",
        "build.build_type": "release",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "arm64",
        "build.variants": ["host_asan"],
        "build_type": "release",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "experimental.ssh_into_qemu": True,
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "arm64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-arm64-release-subbuild",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia/build",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-arm64-thinlto",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
        swarming.cache("thinlto",
                       name="thinlto",
                       wait_for_warm_cache=2 * time.minute),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/arm64.gni",
        "build.board": "boards/arm64.gni",
        "build.build_type": "thinlto",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "arm64",
        "build.variants": ["host_asan"],
        "build_type": "thinlto",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "arm64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-docs-roller",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="docs_roller",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "do_zircon": True,
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles:kitchen_sink"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("docs-roller"),
)
luci.builder(
    name="fuchsia-host-mac",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "os": "Mac",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$infra/goma": {
            "local_output_cache": True,
        },
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.build_type": "release",
        "build.exclude_images": True,
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "x64",
        "build_type": "release",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "environment_tags": ["mac"],
        "exclude_images": True,
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test_in_shards": True,
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-x64-acts-bt2-dawson_canyon",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia_connectivity_hacky",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "testbed": "bt_rf_chamber_nuc_nuc",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-x64-asan",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="zircon-arm64-asan-qemu_kvm-notifier",
            on_failure=True,
            notified_by=[
                "ci/zircon-arm64-asan-qemu_kvm",
                "ci/zircon-arm64-clang-no_opt-build_only",
                "ci/zircon-arm64-clang-qemu_kvm",
                "ci/zircon-arm64-gcc-no_opt-build_only",
                "ci/zircon-arm64-clang-release-build_only",
                "ci/zircon-arm64-gcc-qemu_kvm",
                "ci/zircon-x64-asan-qemu_kvm",
                "ci/zircon-x64-clang-no_opt-build_only",
                "ci/zircon-arm64-gcc-release-build_only",
                "ci/zircon-x64-clang-qemu_kvm",
                "ci/zircon-x64-gcc-no_opt-build_only",
                "ci/zircon-x64-clang-release-build_only",
                "ci/zircon-x64-gcc-qemu_kvm",
                "ci/zircon-x64-gcc-release-build_only",
                "ci/fuchsia-arm64-asan",
                "ci/fuchsia-arm64-debug",
                "ci/fuchsia-arm64-debug-build_default",
                "ci/fuchsia-arm64-release",
                "ci/fuchsia-x64-asan",
                "ci/fuchsia-x64-debug",
                "ci/fuchsia-x64-debug-build_default",
                "ci/fuchsia-x64-release",
                "ci/topaz-arm64-debug",
                "ci/topaz-arm64-debug-build_default",
                "ci/topaz-arm64-release",
                "ci/topaz-x64-debug",
                "ci/topaz-x64-debug-build_default",
                "ci/topaz-x64-release"
            ],
            notify_emails=["fuchsia-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "x64",
        "build.variants": ["asan",
                           "host_asan"],
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "variants": ["asan",
                     "host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-x64-debug",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="zircon-arm64-asan-qemu_kvm-notifier",
            on_failure=True,
            notified_by=[
                "ci/zircon-arm64-asan-qemu_kvm",
                "ci/zircon-arm64-clang-no_opt-build_only",
                "ci/zircon-arm64-clang-qemu_kvm",
                "ci/zircon-arm64-gcc-no_opt-build_only",
                "ci/zircon-arm64-clang-release-build_only",
                "ci/zircon-arm64-gcc-qemu_kvm",
                "ci/zircon-x64-asan-qemu_kvm",
                "ci/zircon-x64-clang-no_opt-build_only",
                "ci/zircon-arm64-gcc-release-build_only",
                "ci/zircon-x64-clang-qemu_kvm",
                "ci/zircon-x64-gcc-no_opt-build_only",
                "ci/zircon-x64-clang-release-build_only",
                "ci/zircon-x64-gcc-qemu_kvm",
                "ci/zircon-x64-gcc-release-build_only",
                "ci/fuchsia-arm64-asan",
                "ci/fuchsia-arm64-debug",
                "ci/fuchsia-arm64-debug-build_default",
                "ci/fuchsia-arm64-release",
                "ci/fuchsia-x64-asan",
                "ci/fuchsia-x64-debug",
                "ci/fuchsia-x64-debug-build_default",
                "ci/fuchsia-x64-release",
                "ci/topaz-arm64-debug",
                "ci/topaz-arm64-debug-build_default",
                "ci/topaz-arm64-release",
                "ci/topaz-x64-debug",
                "ci/topaz-x64-debug-build_default",
                "ci/topaz-x64-release"
            ],
            notify_emails=["fuchsia-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "x64",
        "build.variants": ["host_asan"],
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-x64-debug-acts-bt1-dawson_canyon",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "x64",
        "build.variants": ["host_asan"],
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "environment_tags": ["acts-connectivity-bt1"],
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-x64-debug-acts-wifi-dawson_canyon",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=19 * time.hour,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "x64",
        "build.variants": ["host_asan"],
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "environment_tags": ["acts-connectivity-wifi"],
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 64800,
        "test_in_shards": True,
        "test_timeout_secs": 64800,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-x64-debug-build_default",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="zircon-arm64-asan-qemu_kvm-notifier",
            on_failure=True,
            notified_by=[
                "ci/zircon-arm64-asan-qemu_kvm",
                "ci/zircon-arm64-clang-no_opt-build_only",
                "ci/zircon-arm64-clang-qemu_kvm",
                "ci/zircon-arm64-gcc-no_opt-build_only",
                "ci/zircon-arm64-clang-release-build_only",
                "ci/zircon-arm64-gcc-qemu_kvm",
                "ci/zircon-x64-asan-qemu_kvm",
                "ci/zircon-x64-clang-no_opt-build_only",
                "ci/zircon-arm64-gcc-release-build_only",
                "ci/zircon-x64-clang-qemu_kvm",
                "ci/zircon-x64-gcc-no_opt-build_only",
                "ci/zircon-x64-clang-release-build_only",
                "ci/zircon-x64-gcc-qemu_kvm",
                "ci/zircon-x64-gcc-release-build_only",
                "ci/fuchsia-arm64-asan",
                "ci/fuchsia-arm64-debug",
                "ci/fuchsia-arm64-debug-build_default",
                "ci/fuchsia-arm64-release",
                "ci/fuchsia-x64-asan",
                "ci/fuchsia-x64-debug",
                "ci/fuchsia-x64-debug-build_default",
                "ci/fuchsia-x64-release",
                "ci/topaz-arm64-debug",
                "ci/topaz-arm64-debug-build_default",
                "ci/topaz-arm64-release",
                "ci/topaz-x64-debug",
                "ci/topaz-x64-debug-build_default",
                "ci/topaz-x64-release"
            ],
            notify_emails=["fuchsia-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.target": "x64",
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "ninja_targets": [":default"],
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "target": "x64",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-x64-debug-build_default-subbuild",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia/build",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-x64-debug-clang_ci",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "32",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "x64",
        "build.variants": ["host_asan"],
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-x64-debug-clang_prod",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "32",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "x64",
        "build.variants": ["host_asan"],
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-x64-debug-mac-build_default",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "os": "Mac",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=2 * time.hour,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.target": "x64",
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "ninja_targets": [":default"],
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "target": "x64",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-x64-debug-subbuild",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia/build",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-x64-fuzz_asan",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board":
            "boards/x64.gni",
        "build.board":
            "boards/x64.gni",
        "build.build_type":
            "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product":
            "products/core.gni",
        "build.target":
            "x64",
        "build_type":
            "debug",
        "checkout.manifest":
            "flower",
        "checkout.project":
            "integration",
        "checkout.remote":
            "https://fuchsia.googlesource.com/integration",
        "checkout.repo":
            "fuchsia",
        "gcs_bucket":
            "fuchsia-build",
        "manifest":
            "flower",
        "packages": ["//bundles/buildbot:core"],
        "product":
            "products/core.gni",
        "project":
            "integration",
        "remote":
            "https://fuchsia.googlesource.com/integration",
        "repo":
            "fuchsia",
        "target":
            "x64",
        "variants": [
            "{variant=\"asan-fuzzer\" target_type=[\"fuzzed_executable\"]}"
        ],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-x64-fuzz_ubsan",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board":
            "boards/x64.gni",
        "build.board":
            "boards/x64.gni",
        "build.build_type":
            "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product":
            "products/core.gni",
        "build.target":
            "x64",
        "build_type":
            "debug",
        "checkout.manifest":
            "flower",
        "checkout.project":
            "integration",
        "checkout.remote":
            "https://fuchsia.googlesource.com/integration",
        "checkout.repo":
            "fuchsia",
        "gcs_bucket":
            "fuchsia-build",
        "manifest":
            "flower",
        "packages": ["//bundles/buildbot:core"],
        "product":
            "products/core.gni",
        "project":
            "integration",
        "remote":
            "https://fuchsia.googlesource.com/integration",
        "repo":
            "fuchsia",
        "target":
            "x64",
        "variants": [
            "{variant=\"ubsan-fuzzer\" target_type=[\"fuzzed_executable\"]}"
        ],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-x64-lto",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "lto",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "x64",
        "build.variants": ["host_asan"],
        "build_type": "lto",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-x64-profile",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=2 * time.hour,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "x64",
        "build.variants": ["host_asan"],
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "variants": ["profile"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-x64-release",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="zircon-arm64-asan-qemu_kvm-notifier",
            on_failure=True,
            notified_by=[
                "ci/zircon-arm64-asan-qemu_kvm",
                "ci/zircon-arm64-clang-no_opt-build_only",
                "ci/zircon-arm64-clang-qemu_kvm",
                "ci/zircon-arm64-gcc-no_opt-build_only",
                "ci/zircon-arm64-clang-release-build_only",
                "ci/zircon-arm64-gcc-qemu_kvm",
                "ci/zircon-x64-asan-qemu_kvm",
                "ci/zircon-x64-clang-no_opt-build_only",
                "ci/zircon-arm64-gcc-release-build_only",
                "ci/zircon-x64-clang-qemu_kvm",
                "ci/zircon-x64-gcc-no_opt-build_only",
                "ci/zircon-x64-clang-release-build_only",
                "ci/zircon-x64-gcc-qemu_kvm",
                "ci/zircon-x64-gcc-release-build_only",
                "ci/fuchsia-arm64-asan",
                "ci/fuchsia-arm64-debug",
                "ci/fuchsia-arm64-debug-build_default",
                "ci/fuchsia-arm64-release",
                "ci/fuchsia-x64-asan",
                "ci/fuchsia-x64-debug",
                "ci/fuchsia-x64-debug-build_default",
                "ci/fuchsia-x64-release",
                "ci/topaz-arm64-debug",
                "ci/topaz-arm64-debug-build_default",
                "ci/topaz-arm64-release",
                "ci/topaz-x64-debug",
                "ci/topaz-x64-debug-build_default",
                "ci/topaz-x64-release"
            ],
            notify_emails=["fuchsia-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "release",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "x64",
        "build.variants": ["host_asan"],
        "build_type": "release",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-x64-release-clang_ci",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "32",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "release",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "x64",
        "build.variants": ["host_asan"],
        "build_type": "release",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-x64-release-clang_prod",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "32",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "release",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "x64",
        "build.variants": ["host_asan"],
        "build_type": "release",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-x64-release-qemu_ssh",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "release",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "x64",
        "build.variants": ["host_asan"],
        "build_type": "release",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "experimental.ssh_into_qemu": True,
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-x64-release-subbuild",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia/build",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-x64-thinlto",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
        swarming.cache("thinlto",
                       name="thinlto",
                       wait_for_warm_cache=2 * time.minute),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "thinlto",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "x64",
        "build.variants": ["host_asan"],
        "build_type": "thinlto",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-x64-thinlto-subbuild",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
        swarming.cache("thinlto",
                       name="thinlto",
                       wait_for_warm_cache=2 * time.minute),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia/build",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.build_type": "thinlto",
        "build_type": "thinlto",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="garnet-arm64-perf-vim2",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia_perf",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "benchmarks_package": "garnet_benchmarks",
        "board": "boards/arm64.gni",
        "build.board": "boards/arm64.gni",
        "build.build_type": "release",
        "build.target": "arm64",
        "build.variants": ["host_asan"],
        "build_type": "release",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "dashboard_bots_name": "garnet-arm64-perf-vim2",
        "dashboard_masters_name": "fuchsia.ci",
        "device_type": "Khadas Vim2 Max",
        "environment_label": "vim2",
        "environment_tags": ["vim2"],
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "pave": False,
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "garnet",
        "target": "arm64",
        "test_timeout_secs": 1200,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("garnet-ci-builder"),
)
luci.builder(
    name="garnet-x64-perf-dawson_canyon",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia_perf",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="garnet-x64-perf-dawson_canyon-notifier",
            on_failure=True,
            notified_by=[
                "ci/garnet-x64-perf-dawson_canyon",
                "ci/peridot-x64-perf-dawson_canyon",
                "ci/topaz-x64-perf-dawson_canyon"
            ],
            notify_emails=["fuchsia-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "benchmarks_package": "garnet_benchmarks",
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "release",
        "build.target": "x64",
        "build.variants": ["host_asan"],
        "build_type": "release",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "dashboard_bots_name": "garnet-x64-perf-dawson_canyon",
        "dashboard_masters_name": "fuchsia.ci",
        "device_type": "Intel NUC Kit NUC7i5DNHE",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "pave": False,
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "garnet",
        "target": "x64",
        "test_timeout_secs": 1200,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("garnet-ci-builder"),
)
luci.builder(
    name="gcc-x64-linux",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "32",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="gcc_toolchain",
                          ),
    execution_timeout=5 * time.hour,
    notifies=[
        luci.notifier(
            name="clang-x64-linux-notifier",
            on_failure=True,
            notified_by=[
                "ci/clang-x64-linux",
                "ci/clang-x64-mac",
                "ci/dart-x64-linux",
                "ci/dart-x64-mac",
                "ci/gcc-x64-linux",
                "ci/gcc-x64-mac",
                "ci/go-x64-linux",
                "ci/go-x64-mac",
                "ci/rust-x64-linux",
                "ci/rust-x64-mac"
            ],
            notify_emails=["fuchsia-toolchain-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("tools-ci-builder"),
)
luci.builder(
    name="gcc-x64-mac",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "24",
        "os": "Mac",
        "pool": "luci.fuchsia.ci",
        "zone": "us-corp",
    },
    executable=luci.recipe(name="gcc_toolchain",
                          ),
    execution_timeout=5 * time.hour,
    notifies=[
        luci.notifier(
            name="clang-x64-linux-notifier",
            on_failure=True,
            notified_by=[
                "ci/clang-x64-linux",
                "ci/clang-x64-mac",
                "ci/dart-x64-linux",
                "ci/dart-x64-mac",
                "ci/gcc-x64-linux",
                "ci/gcc-x64-mac",
                "ci/go-x64-linux",
                "ci/go-x64-mac",
                "ci/rust-x64-linux",
                "ci/rust-x64-mac"
            ],
            notify_emails=["fuchsia-toolchain-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("tools-ci-builder"),
)
luci.builder(
    name="go-arm64-linux",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="go_toolchain",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.manifest": "third_party/go",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "platform": "linux-arm64",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("tools-ci-builder"),
)
luci.builder(
    name="go-x64-linux",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="go_toolchain",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="clang-x64-linux-notifier",
            on_failure=True,
            notified_by=[
                "ci/clang-x64-linux",
                "ci/clang-x64-mac",
                "ci/dart-x64-linux",
                "ci/dart-x64-mac",
                "ci/gcc-x64-linux",
                "ci/gcc-x64-mac",
                "ci/go-x64-linux",
                "ci/go-x64-mac",
                "ci/rust-x64-linux",
                "ci/rust-x64-mac"
            ],
            notify_emails=["fuchsia-toolchain-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.manifest": "third_party/go",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "platform": "linux-amd64",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("tools-ci-builder"),
)
luci.builder(
    name="go-x64-mac",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "os": "Mac",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="go_toolchain",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="clang-x64-linux-notifier",
            on_failure=True,
            notified_by=[
                "ci/clang-x64-linux",
                "ci/clang-x64-mac",
                "ci/dart-x64-linux",
                "ci/dart-x64-mac",
                "ci/gcc-x64-linux",
                "ci/gcc-x64-mac",
                "ci/go-x64-linux",
                "ci/go-x64-mac",
                "ci/rust-x64-linux",
                "ci/rust-x64-mac"
            ],
            notify_emails=["fuchsia-toolchain-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.manifest": "third_party/go",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "platform": "mac-amd64",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("tools-ci-builder"),
)
luci.builder(
    name="infra",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="infra",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "manifest",
        "project": "infra/infra",
        "remote": "https://fuchsia.googlesource.com/infra/infra",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("infra-ci-builder"),
)
luci.builder(
    name="jiri",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="jiri",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "manifest",
        "project": "jiri",
        "remote": "https://fuchsia.googlesource.com/jiri",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("tools-ci-builder"),
)
luci.builder(
    name="ledger_e2e_sync-x64-debug",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="ledger_e2e_sync-x64-debug-notifier",
            on_failure=True,
            notified_by=["ci/ledger_e2e_sync-x64-debug"],
            notify_emails=["tq-ledger@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board":
            "boards/x64.gni",
        "build.board":
            "boards/x64.gni",
        "build.build_type":
            "debug",
        "build.packages": [
            "//peridot/packages/tests:ledger",
            "//garnet/packages:garnet",
            "//garnet/packages/testing:all"
        ],
        "build.product":
            "products/core.gni",
        "build.run_tests":
            True,
        "build.target":
            "x64",
        "build.variants": ["host_asan"],
        "build_type":
            "debug",
        "checkout.manifest":
            "flower",
        "checkout.project":
            "integration",
        "checkout.remote":
            "https://fuchsia.googlesource.com/integration",
        "checkout.repo":
            "fuchsia",
        "gcs_bucket":
            "fuchsia-build",
        "manifest":
            "flower",
        "packages": [
            "//peridot/packages/tests:ledger",
            "//garnet/packages:garnet",
            "//garnet/packages/testing:all"
        ],
        "product":
            "products/core.gni",
        "project":
            "integration",
        "remote":
            "https://fuchsia.googlesource.com/integration",
        "repo":
            "fuchsia",
        "requires_secrets":
            True,
        "run_tests":
            True,
        "runtests_args":
            " -t ledger_e2e_sync '/pkgfs/packages/ledger_tests/*/test/disabled'",
        "target":
            "x64",
        "test.requires_secrets":
            True,
        "test.runtests_args":
            " -t ledger_e2e_sync '/pkgfs/packages/ledger_tests/*/test/disabled'",
        "test.test_in_shards":
            False,
        "test.timeout_secs":
            1800,
        "test_in_shards":
            False,
        "test_timeout_secs":
            1800,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("ledger-tests-remote-ci-builder"),
)
luci.builder(
    name="llvm-fuchsia",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "32",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="llvm",
                          ),
    execution_timeout=5 * time.hour,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "platform": "fuchsia",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("tools-ci-builder"),
)
luci.builder(
    name="llvm-x64-linux",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "32",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="llvm",
                          ),
    execution_timeout=5 * time.hour,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "platform": "linux-amd64",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("tools-ci-builder"),
)
luci.builder(
    name="llvm-x64-mac",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "24",
        "os": "Mac",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="llvm",
                          ),
    execution_timeout=5 * time.hour,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "platform": "mac-amd64",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("tools-ci-builder"),
)
luci.builder(
    name="llvm_test_suite-linux-x64",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "32",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="llvm_test_suite",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "platform": "linux-amd64",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="ovmf-x64",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="ovmf",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("infra-ci-builder"),
)
luci.builder(
    name="peridot-arm64-perf-vim2",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia_perf",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "benchmarks_package": "fuchsia_benchmarks",
        "board": "boards/arm64.gni",
        "build.board": "boards/arm64.gni",
        "build.build_type": "release",
        "build.target": "arm64",
        "build.variants": ["host_asan"],
        "build_type": "release",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "dashboard_bots_name": "peridot-arm64-perf-vim2",
        "dashboard_masters_name": "fuchsia.ci",
        "device_type": "Khadas Vim2 Max",
        "environment_label": "vim2",
        "environment_tags": ["vim2"],
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "peridot",
        "target": "arm64",
        "test_timeout_secs": 1200,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("peridot-ci-builder"),
)
luci.builder(
    name="peridot-x64-perf-dawson_canyon",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia_perf",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="garnet-x64-perf-dawson_canyon-notifier",
            on_failure=True,
            notified_by=[
                "ci/garnet-x64-perf-dawson_canyon",
                "ci/peridot-x64-perf-dawson_canyon",
                "ci/topaz-x64-perf-dawson_canyon"
            ],
            notify_emails=["fuchsia-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "benchmarks_package": "fuchsia_benchmarks",
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "release",
        "build.target": "x64",
        "build.variants": ["host_asan"],
        "build_type": "release",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "dashboard_bots_name": "peridot-x64-perf-dawson_canyon",
        "dashboard_masters_name": "fuchsia.ci",
        "device_type": "Intel NUC Kit NUC7i5DNHE",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "peridot",
        "target": "x64",
        "test_timeout_secs": 1200,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("peridot-ci-builder"),
)
luci.builder(
    name="qemu-arm64-linux",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="qemu",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "platform": "linux-arm64",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("tools-ci-builder"),
)
luci.builder(
    name="qemu-x64-linux",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="qemu",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "platform": "linux-amd64",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("tools-ci-builder"),
)
luci.builder(
    name="qemu-x64-mac",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "os": "Mac",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="qemu",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("tools-ci-builder"),
)
luci.builder(
    name="rust-x64-linux",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "32",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="rust_toolchain",
                          ),
    execution_timeout=5 * time.hour,
    notifies=[
        luci.notifier(
            name="clang-x64-linux-notifier",
            on_failure=True,
            notified_by=[
                "ci/clang-x64-linux",
                "ci/clang-x64-mac",
                "ci/dart-x64-linux",
                "ci/dart-x64-mac",
                "ci/gcc-x64-linux",
                "ci/gcc-x64-mac",
                "ci/go-x64-linux",
                "ci/go-x64-mac",
                "ci/rust-x64-linux",
                "ci/rust-x64-mac"
            ],
            notify_emails=["fuchsia-toolchain-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("tools-ci-builder"),
)
luci.builder(
    name="rust-x64-mac",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "24",
        "os": "Mac",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="rust_toolchain",
                          ),
    execution_timeout=5 * time.hour,
    notifies=[
        luci.notifier(
            name="clang-x64-linux-notifier",
            on_failure=True,
            notified_by=[
                "ci/clang-x64-linux",
                "ci/clang-x64-mac",
                "ci/dart-x64-linux",
                "ci/dart-x64-mac",
                "ci/gcc-x64-linux",
                "ci/gcc-x64-mac",
                "ci/go-x64-linux",
                "ci/go-x64-mac",
                "ci/rust-x64-linux",
                "ci/rust-x64-mac"
            ],
            notify_emails=["fuchsia-toolchain-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("tools-ci-builder"),
)
luci.builder(
    name="sdk-core-linux",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="sdk",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "cipd_root": "fuchsia",
        "embedded_images": True,
        "gcs_bucket": "fuchsia",
        "manifest": "flower",
        "ninja_targets": [
            "sdk/archive/core.tar.gz",
            "sdk/archive/fuchsia_dart.tar.gz",
            "sdk/archive/modular_testing.tar.gz"
        ],
        "packages": ["//topaz/packages/sdk:topaz"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "sdk_name": "core",
        "use_old_names": False,
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("infra-ci-builder"),
)
luci.builder(
    name="sdk-core-mac",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "os": "Mac",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="sdk",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "cipd_root": "fuchsia",
        "embedded_images": True,
        "gcs_bucket": "fuchsia",
        "manifest": "flower",
        "ninja_targets": [
            "sdk/archive/core.tar.gz",
            "sdk/archive/fuchsia_dart.tar.gz",
            "sdk/archive/modular_testing.tar.gz"
        ],
        "packages": ["//topaz/packages/sdk:topaz"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "sdk_name": "core",
        "use_old_names": False,
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("infra-ci-builder"),
)
luci.builder(
    name="sdk-core-subbuild-arm64-linux",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="sdk_subbuild",
                          ),
    execution_timeout=90 * time.minute,
    priority=20,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "cipd_root": "fuchsia",
        "embedded_images": True,
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "ninja_targets": [
            "sdk/archive/core.tar.gz",
            "sdk/archive/fuchsia_dart.tar.gz",
            "sdk/archive/modular_testing.tar.gz"
        ],
        "packages": ["//topaz/packages/sdk:topaz"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "sdk_name": "core",
        "target": "arm64",
        "use_old_names": False,
    },
    service_account=fuchsia_infra_account("infra-ci-builder"),
)
luci.builder(
    name="sdk-core-subbuild-arm64-mac",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "os": "Mac",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="sdk_subbuild",
                          ),
    execution_timeout=90 * time.minute,
    priority=20,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "cipd_root": "fuchsia",
        "embedded_images": True,
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "ninja_targets": [
            "sdk/archive/core.tar.gz",
            "sdk/archive/fuchsia_dart.tar.gz",
            "sdk/archive/modular_testing.tar.gz"
        ],
        "packages": ["//topaz/packages/sdk:topaz"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "sdk_name": "core",
        "target": "arm64",
        "use_old_names": False,
    },
    service_account=fuchsia_infra_account("infra-ci-builder"),
)
luci.builder(
    name="sdk-core-subbuild-x64-linux",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="sdk_subbuild",
                          ),
    execution_timeout=90 * time.minute,
    priority=20,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "cipd_root": "fuchsia",
        "embedded_images": True,
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "ninja_targets": [
            "sdk/archive/core.tar.gz",
            "sdk/archive/fuchsia_dart.tar.gz",
            "sdk/archive/modular_testing.tar.gz"
        ],
        "packages": ["//topaz/packages/sdk:topaz"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "sdk_name": "core",
        "target": "x64",
        "use_old_names": False,
    },
    service_account=fuchsia_infra_account("infra-ci-builder"),
)
luci.builder(
    name="sdk-core-subbuild-x64-mac",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "os": "Mac",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="sdk_subbuild",
                          ),
    execution_timeout=90 * time.minute,
    priority=20,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "cipd_root": "fuchsia",
        "embedded_images": True,
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "ninja_targets": [
            "sdk/archive/core.tar.gz",
            "sdk/archive/fuchsia_dart.tar.gz",
            "sdk/archive/modular_testing.tar.gz"
        ],
        "packages": ["//topaz/packages/sdk:topaz"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "sdk_name": "core",
        "target": "x64",
        "use_old_names": False,
    },
    service_account=fuchsia_infra_account("infra-ci-builder"),
)
luci.builder(
    name="sdk-garnet-linux",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="sdk",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "cipd_root": "fuchsia",
        "embedded_images": True,
        "gcs_bucket": "fuchsia",
        "manifest": "flower",
        "ninja_targets": [
            "sdk/archive/core.tar.gz",
            "sdk/archive/fuchsia_dart.tar.gz",
            "sdk/archive/modular_testing.tar.gz"
        ],
        "packages": ["//topaz/packages/sdk:topaz"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "sdk_name": "core",
        "use_old_names": False,
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("infra-ci-builder"),
)
luci.builder(
    name="sdk-garnet-mac",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "os": "Mac",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="sdk",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "cipd_root": "fuchsia",
        "embedded_images": True,
        "gcs_bucket": "fuchsia",
        "manifest": "flower",
        "ninja_targets": [
            "sdk/archive/core.tar.gz",
            "sdk/archive/fuchsia_dart.tar.gz",
            "sdk/archive/modular_testing.tar.gz"
        ],
        "packages": ["//topaz/packages/sdk:topaz"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "sdk_name": "core",
        "use_old_names": False,
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("infra-ci-builder"),
)
luci.builder(
    name="sdk-images-arm64",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="sdk_subbuild",
                          ),
    execution_timeout=90 * time.minute,
    priority=20,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "cipd_root": "fuchsia",
        "embedded_images": True,
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "ninja_targets": [
            "sdk/archive/core.tar.gz",
            "sdk/archive/fuchsia_dart.tar.gz",
            "sdk/archive/modular_testing.tar.gz"
        ],
        "packages": ["//topaz/packages/sdk:topaz"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "sdk_name": "core",
        "target": "arm64",
        "use_old_names": False,
    },
    service_account=fuchsia_infra_account("infra-ci-builder"),
)
luci.builder(
    name="sdk-images-x64",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="sdk_subbuild",
                          ),
    execution_timeout=90 * time.minute,
    priority=20,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "cipd_root": "fuchsia",
        "embedded_images": True,
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "ninja_targets": [
            "sdk/archive/core.tar.gz",
            "sdk/archive/fuchsia_dart.tar.gz",
            "sdk/archive/modular_testing.tar.gz"
        ],
        "packages": ["//topaz/packages/sdk:topaz"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "sdk_name": "core",
        "target": "x64",
        "use_old_names": False,
    },
    service_account=fuchsia_infra_account("infra-ci-builder"),
)
luci.builder(
    name="terminal-x64-release",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "release",
        "build.packages": ["//bundles/buildbot:terminal"],
        "build.product": "products/terminal.gni",
        "build.run_tests": True,
        "build.target": "x64",
        "build.variants": ["host_asan"],
        "build_type": "release",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:terminal"],
        "product": "products/terminal.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="third-party-rust-licenses",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="third_party_rust_licenses",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="third_party-linux-x64",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="third_party",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="third_party-mac-x64",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "os": "Mac",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="third_party",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="tools",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="tools",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "manifest",
        "packages": [
            "fuchsia.googlesource.com/tools/cmd/bloatalyzer",
            "fuchsia.googlesource.com/tools/cmd/botanist",
            "fuchsia.googlesource.com/tools/cmd/covargs",
            "fuchsia.googlesource.com/tools/cmd/dump_breakpad_symbols",
            "fuchsia.googlesource.com/tools/cmd/gndoc",
            "fuchsia.googlesource.com/tools/cmd/health_checker",
            "fuchsia.googlesource.com/tools/cmd/ninjatrace",
            "fuchsia.googlesource.com/tools/cmd/symbolize",
            "fuchsia.googlesource.com/tools/cmd/testrunner",
            "fuchsia.googlesource.com/tools/cmd/testsharder"
        ],
        "project": "tools",
        "remote": "https://fuchsia.googlesource.com/tools",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("tools-ci-builder"),
)
luci.builder(
    name="topaz-arm64-asan",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "topaz/boards/arm64.gni",
        "build.build_type": "debug",
        "build.run_tests": True,
        "build.target": "arm64",
        "build.variants": ["asan",
                           "host_asan"],
        "build_type": "debug",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "run_tests": True,
        "target": "arm64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "variants": ["asan",
                     "host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("topaz-ci-builder"),
)
luci.builder(
    name="topaz-arm64-debug",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="zircon-arm64-asan-qemu_kvm-notifier",
            on_failure=True,
            notified_by=[
                "ci/zircon-arm64-asan-qemu_kvm",
                "ci/zircon-arm64-clang-no_opt-build_only",
                "ci/zircon-arm64-clang-qemu_kvm",
                "ci/zircon-arm64-gcc-no_opt-build_only",
                "ci/zircon-arm64-clang-release-build_only",
                "ci/zircon-arm64-gcc-qemu_kvm",
                "ci/zircon-x64-asan-qemu_kvm",
                "ci/zircon-x64-clang-no_opt-build_only",
                "ci/zircon-arm64-gcc-release-build_only",
                "ci/zircon-x64-clang-qemu_kvm",
                "ci/zircon-x64-gcc-no_opt-build_only",
                "ci/zircon-x64-clang-release-build_only",
                "ci/zircon-x64-gcc-qemu_kvm",
                "ci/zircon-x64-gcc-release-build_only",
                "ci/fuchsia-arm64-asan",
                "ci/fuchsia-arm64-debug",
                "ci/fuchsia-arm64-debug-build_default",
                "ci/fuchsia-arm64-release",
                "ci/fuchsia-x64-asan",
                "ci/fuchsia-x64-debug",
                "ci/fuchsia-x64-debug-build_default",
                "ci/fuchsia-x64-release",
                "ci/topaz-arm64-debug",
                "ci/topaz-arm64-debug-build_default",
                "ci/topaz-arm64-release",
                "ci/topaz-x64-debug",
                "ci/topaz-x64-debug-build_default",
                "ci/topaz-x64-release"
            ],
            notify_emails=["fuchsia-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "topaz/boards/arm64.gni",
        "build.build_type": "debug",
        "build.run_tests": True,
        "build.target": "arm64",
        "build_type": "debug",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "run_tests": True,
        "target": "arm64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("topaz-ci-builder"),
)
luci.builder(
    name="topaz-arm64-debug-build_default",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="zircon-arm64-asan-qemu_kvm-notifier",
            on_failure=True,
            notified_by=[
                "ci/zircon-arm64-asan-qemu_kvm",
                "ci/zircon-arm64-clang-no_opt-build_only",
                "ci/zircon-arm64-clang-qemu_kvm",
                "ci/zircon-arm64-gcc-no_opt-build_only",
                "ci/zircon-arm64-clang-release-build_only",
                "ci/zircon-arm64-gcc-qemu_kvm",
                "ci/zircon-x64-asan-qemu_kvm",
                "ci/zircon-x64-clang-no_opt-build_only",
                "ci/zircon-arm64-gcc-release-build_only",
                "ci/zircon-x64-clang-qemu_kvm",
                "ci/zircon-x64-gcc-no_opt-build_only",
                "ci/zircon-x64-clang-release-build_only",
                "ci/zircon-x64-gcc-qemu_kvm",
                "ci/zircon-x64-gcc-release-build_only",
                "ci/fuchsia-arm64-asan",
                "ci/fuchsia-arm64-debug",
                "ci/fuchsia-arm64-debug-build_default",
                "ci/fuchsia-arm64-release",
                "ci/fuchsia-x64-asan",
                "ci/fuchsia-x64-debug",
                "ci/fuchsia-x64-debug-build_default",
                "ci/fuchsia-x64-release",
                "ci/topaz-arm64-debug",
                "ci/topaz-arm64-debug-build_default",
                "ci/topaz-arm64-release",
                "ci/topaz-x64-debug",
                "ci/topaz-x64-debug-build_default",
                "ci/topaz-x64-release"
            ],
            notify_emails=["fuchsia-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "topaz/boards/arm64.gni",
        "build.build_type": "debug",
        "build.target": "arm64",
        "build_type": "debug",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "ninja_targets": [":default"],
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "target": "arm64",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("topaz-ci-builder"),
)
luci.builder(
    name="topaz-arm64-debug-mac-build_default",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "os": "Mac",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=2 * time.hour,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "topaz/boards/arm64.gni",
        "build.build_type": "debug",
        "build.target": "arm64",
        "build_type": "debug",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "ninja_targets": [":default"],
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "target": "arm64",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("topaz-ci-builder"),
)
luci.builder(
    name="topaz-arm64-debug-vim2",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "topaz/boards/arm64.gni",
        "build.build_type": "debug",
        "build.run_tests": True,
        "build.target": "arm64",
        "build_type": "debug",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "device_type": "Khadas Vim2 Max",
        "environment_label": "vim2",
        "environment_tags": ["vim2"],
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "run_tests": True,
        "target": "arm64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("topaz-ci-builder"),
)
luci.builder(
    name="topaz-arm64-fuzz_asan",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board":
            "topaz/boards/arm64.gni",
        "build.build_type":
            "debug",
        "build.target":
            "arm64",
        "build_type":
            "debug",
        "checkout.project":
            "integration",
        "checkout.remote":
            "https://fuchsia.googlesource.com/integration",
        "gcs_bucket":
            "fuchsia-build",
        "manifest":
            "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product":
            "products/core.gni",
        "project":
            "integration",
        "remote":
            "https://fuchsia.googlesource.com/integration",
        "repo":
            "topaz",
        "target":
            "arm64",
        "variants": [
            "{variant=\"asan-fuzzer\" target_type=[\"fuzzed_executable\"]}"
        ],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("topaz-ci-builder"),
)
luci.builder(
    name="topaz-arm64-fuzz_ubsan",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board":
            "topaz/boards/arm64.gni",
        "build.build_type":
            "debug",
        "build.target":
            "arm64",
        "build_type":
            "debug",
        "checkout.project":
            "integration",
        "checkout.remote":
            "https://fuchsia.googlesource.com/integration",
        "gcs_bucket":
            "fuchsia-build",
        "manifest":
            "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product":
            "products/core.gni",
        "project":
            "integration",
        "remote":
            "https://fuchsia.googlesource.com/integration",
        "repo":
            "topaz",
        "target":
            "arm64",
        "variants": [
            "{variant=\"ubsan-fuzzer\" target_type=[\"fuzzed_executable\"]}"
        ],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("topaz-ci-builder"),
)
luci.builder(
    name="topaz-arm64-lto",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=2 * time.hour,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "topaz/boards/arm64.gni",
        "build.build_type": "lto",
        "build.run_tests": True,
        "build.target": "arm64",
        "build_type": "lto",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "run_tests": True,
        "target": "arm64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("topaz-ci-builder"),
)
luci.builder(
    name="topaz-arm64-perf-vim2",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia_perf",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "benchmarks_package": "topaz_benchmarks",
        "board": "topaz/boards/arm64.gni",
        "build.build_type": "release",
        "build.target": "arm64",
        "build_type": "release",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "dashboard_bots_name": "topaz-arm64-perf-vim2",
        "dashboard_masters_name": "fuchsia.ci",
        "device_type": "Khadas Vim2 Max",
        "environment_label": "vim2",
        "environment_tags": ["vim2"],
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "target": "arm64",
        "test_timeout_secs": 1200,
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("topaz-ci-builder"),
)
luci.builder(
    name="topaz-arm64-profile",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=2 * time.hour,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "topaz/boards/arm64.gni",
        "build.build_type": "debug",
        "build.run_tests": True,
        "build.target": "arm64",
        "build_type": "debug",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "run_tests": True,
        "target": "arm64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "variants": ["profile"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("topaz-ci-builder"),
)
luci.builder(
    name="topaz-arm64-profile-vim2",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=2 * time.hour,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "topaz/boards/arm64.gni",
        "build.build_type": "debug",
        "build.run_tests": True,
        "build.target": "arm64",
        "build_type": "debug",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "device_type": "Khadas Vim2 Max",
        "environment_label": "vim2",
        "environment_tags": ["vim2"],
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "run_tests": True,
        "target": "arm64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "variants": ["profile"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("topaz-ci-builder"),
)
luci.builder(
    name="topaz-arm64-release",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="zircon-arm64-asan-qemu_kvm-notifier",
            on_failure=True,
            notified_by=[
                "ci/zircon-arm64-asan-qemu_kvm",
                "ci/zircon-arm64-clang-no_opt-build_only",
                "ci/zircon-arm64-clang-qemu_kvm",
                "ci/zircon-arm64-gcc-no_opt-build_only",
                "ci/zircon-arm64-clang-release-build_only",
                "ci/zircon-arm64-gcc-qemu_kvm",
                "ci/zircon-x64-asan-qemu_kvm",
                "ci/zircon-x64-clang-no_opt-build_only",
                "ci/zircon-arm64-gcc-release-build_only",
                "ci/zircon-x64-clang-qemu_kvm",
                "ci/zircon-x64-gcc-no_opt-build_only",
                "ci/zircon-x64-clang-release-build_only",
                "ci/zircon-x64-gcc-qemu_kvm",
                "ci/zircon-x64-gcc-release-build_only",
                "ci/fuchsia-arm64-asan",
                "ci/fuchsia-arm64-debug",
                "ci/fuchsia-arm64-debug-build_default",
                "ci/fuchsia-arm64-release",
                "ci/fuchsia-x64-asan",
                "ci/fuchsia-x64-debug",
                "ci/fuchsia-x64-debug-build_default",
                "ci/fuchsia-x64-release",
                "ci/topaz-arm64-debug",
                "ci/topaz-arm64-debug-build_default",
                "ci/topaz-arm64-release",
                "ci/topaz-x64-debug",
                "ci/topaz-x64-debug-build_default",
                "ci/topaz-x64-release"
            ],
            notify_emails=["fuchsia-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "topaz/boards/arm64.gni",
        "build.build_type": "release",
        "build.run_tests": True,
        "build.target": "arm64",
        "build_type": "release",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "run_tests": True,
        "target": "arm64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("topaz-ci-builder"),
)
luci.builder(
    name="topaz-arm64-thinlto",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
        swarming.cache("thinlto",
                       name="thinlto",
                       wait_for_warm_cache=2 * time.minute),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=2 * time.hour,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "topaz/boards/arm64.gni",
        "build.build_type": "thinlto",
        "build.run_tests": True,
        "build.target": "arm64",
        "build_type": "thinlto",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "run_tests": True,
        "target": "arm64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("topaz-ci-builder"),
)
luci.builder(
    name="topaz-host-mac",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "os": "Mac",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$infra/goma": {
            "local_output_cache": True,
        },
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.build_type": "release",
        "build.exclude_images": True,
        "build.run_tests": True,
        "build.target": "x64",
        "build_type": "release",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "environment_tags": ["mac"],
        "exclude_images": True,
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test_in_shards": True,
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("topaz-ci-builder"),
)
luci.builder(
    name="topaz-licenses",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="licenses",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.run_tests": True,
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "run_tests": True,
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("topaz-ci-builder"),
)
luci.builder(
    name="topaz-x64-asan",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "topaz/boards/x64.gni",
        "build.build_type": "debug",
        "build.run_tests": True,
        "build.target": "x64",
        "build.variants": ["asan",
                           "host_asan"],
        "build_type": "debug",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "variants": ["asan",
                     "host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("topaz-ci-builder"),
)
luci.builder(
    name="topaz-x64-debug",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="zircon-arm64-asan-qemu_kvm-notifier",
            on_failure=True,
            notified_by=[
                "ci/zircon-arm64-asan-qemu_kvm",
                "ci/zircon-arm64-clang-no_opt-build_only",
                "ci/zircon-arm64-clang-qemu_kvm",
                "ci/zircon-arm64-gcc-no_opt-build_only",
                "ci/zircon-arm64-clang-release-build_only",
                "ci/zircon-arm64-gcc-qemu_kvm",
                "ci/zircon-x64-asan-qemu_kvm",
                "ci/zircon-x64-clang-no_opt-build_only",
                "ci/zircon-arm64-gcc-release-build_only",
                "ci/zircon-x64-clang-qemu_kvm",
                "ci/zircon-x64-gcc-no_opt-build_only",
                "ci/zircon-x64-clang-release-build_only",
                "ci/zircon-x64-gcc-qemu_kvm",
                "ci/zircon-x64-gcc-release-build_only",
                "ci/fuchsia-arm64-asan",
                "ci/fuchsia-arm64-debug",
                "ci/fuchsia-arm64-debug-build_default",
                "ci/fuchsia-arm64-release",
                "ci/fuchsia-x64-asan",
                "ci/fuchsia-x64-debug",
                "ci/fuchsia-x64-debug-build_default",
                "ci/fuchsia-x64-release",
                "ci/topaz-arm64-debug",
                "ci/topaz-arm64-debug-build_default",
                "ci/topaz-arm64-release",
                "ci/topaz-x64-debug",
                "ci/topaz-x64-debug-build_default",
                "ci/topaz-x64-release"
            ],
            notify_emails=["fuchsia-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "topaz/boards/x64.gni",
        "build.build_type": "debug",
        "build.run_tests": True,
        "build.target": "x64",
        "build_type": "debug",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("topaz-ci-builder"),
)
luci.builder(
    name="topaz-x64-debug-build_default",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="zircon-arm64-asan-qemu_kvm-notifier",
            on_failure=True,
            notified_by=[
                "ci/zircon-arm64-asan-qemu_kvm",
                "ci/zircon-arm64-clang-no_opt-build_only",
                "ci/zircon-arm64-clang-qemu_kvm",
                "ci/zircon-arm64-gcc-no_opt-build_only",
                "ci/zircon-arm64-clang-release-build_only",
                "ci/zircon-arm64-gcc-qemu_kvm",
                "ci/zircon-x64-asan-qemu_kvm",
                "ci/zircon-x64-clang-no_opt-build_only",
                "ci/zircon-arm64-gcc-release-build_only",
                "ci/zircon-x64-clang-qemu_kvm",
                "ci/zircon-x64-gcc-no_opt-build_only",
                "ci/zircon-x64-clang-release-build_only",
                "ci/zircon-x64-gcc-qemu_kvm",
                "ci/zircon-x64-gcc-release-build_only",
                "ci/fuchsia-arm64-asan",
                "ci/fuchsia-arm64-debug",
                "ci/fuchsia-arm64-debug-build_default",
                "ci/fuchsia-arm64-release",
                "ci/fuchsia-x64-asan",
                "ci/fuchsia-x64-debug",
                "ci/fuchsia-x64-debug-build_default",
                "ci/fuchsia-x64-release",
                "ci/topaz-arm64-debug",
                "ci/topaz-arm64-debug-build_default",
                "ci/topaz-arm64-release",
                "ci/topaz-x64-debug",
                "ci/topaz-x64-debug-build_default",
                "ci/topaz-x64-release"
            ],
            notify_emails=["fuchsia-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "topaz/boards/x64.gni",
        "build.build_type": "debug",
        "build.target": "x64",
        "build_type": "debug",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "ninja_targets": [":default"],
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "target": "x64",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("topaz-ci-builder"),
)
luci.builder(
    name="topaz-x64-debug-mac-build_default",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "os": "Mac",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=2 * time.hour,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "topaz/boards/x64.gni",
        "build.build_type": "debug",
        "build.target": "x64",
        "build_type": "debug",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "ninja_targets": [":default"],
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "target": "x64",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("topaz-ci-builder"),
)
luci.builder(
    name="topaz-x64-fuzz_asan",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board":
            "topaz/boards/x64.gni",
        "build.build_type":
            "debug",
        "build.target":
            "x64",
        "build_type":
            "debug",
        "checkout.project":
            "integration",
        "checkout.remote":
            "https://fuchsia.googlesource.com/integration",
        "gcs_bucket":
            "fuchsia-build",
        "manifest":
            "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product":
            "products/core.gni",
        "project":
            "integration",
        "remote":
            "https://fuchsia.googlesource.com/integration",
        "repo":
            "topaz",
        "target":
            "x64",
        "variants": [
            "{variant=\"asan-fuzzer\" target_type=[\"fuzzed_executable\"]}"
        ],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("topaz-ci-builder"),
)
luci.builder(
    name="topaz-x64-fuzz_ubsan",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board":
            "topaz/boards/x64.gni",
        "build.build_type":
            "debug",
        "build.target":
            "x64",
        "build_type":
            "debug",
        "checkout.project":
            "integration",
        "checkout.remote":
            "https://fuchsia.googlesource.com/integration",
        "gcs_bucket":
            "fuchsia-build",
        "manifest":
            "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product":
            "products/core.gni",
        "project":
            "integration",
        "remote":
            "https://fuchsia.googlesource.com/integration",
        "repo":
            "topaz",
        "target":
            "x64",
        "variants": [
            "{variant=\"ubsan-fuzzer\" target_type=[\"fuzzed_executable\"]}"
        ],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("topaz-ci-builder"),
)
luci.builder(
    name="topaz-x64-lto",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=2 * time.hour,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "topaz/boards/x64.gni",
        "build.build_type": "lto",
        "build.run_tests": True,
        "build.target": "x64",
        "build_type": "lto",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("topaz-ci-builder"),
)
luci.builder(
    name="topaz-x64-perf-dawson_canyon",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia_perf",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="garnet-x64-perf-dawson_canyon-notifier",
            on_failure=True,
            notified_by=[
                "ci/garnet-x64-perf-dawson_canyon",
                "ci/peridot-x64-perf-dawson_canyon",
                "ci/topaz-x64-perf-dawson_canyon"
            ],
            notify_emails=["fuchsia-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "benchmarks_package": "topaz_benchmarks",
        "board": "topaz/boards/x64.gni",
        "build.build_type": "release",
        "build.target": "x64",
        "build_type": "release",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "dashboard_bots_name": "topaz-x64-perf-dawson_canyon",
        "dashboard_masters_name": "fuchsia.ci",
        "device_type": "Intel NUC Kit NUC7i5DNHE",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "target": "x64",
        "test_timeout_secs": 1200,
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("topaz-ci-builder"),
)
luci.builder(
    name="topaz-x64-profile",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=2 * time.hour,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "topaz/boards/x64.gni",
        "build.build_type": "debug",
        "build.run_tests": True,
        "build.target": "x64",
        "build_type": "debug",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "variants": ["profile"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("topaz-ci-builder"),
)
luci.builder(
    name="topaz-x64-release",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="zircon-arm64-asan-qemu_kvm-notifier",
            on_failure=True,
            notified_by=[
                "ci/zircon-arm64-asan-qemu_kvm",
                "ci/zircon-arm64-clang-no_opt-build_only",
                "ci/zircon-arm64-clang-qemu_kvm",
                "ci/zircon-arm64-gcc-no_opt-build_only",
                "ci/zircon-arm64-clang-release-build_only",
                "ci/zircon-arm64-gcc-qemu_kvm",
                "ci/zircon-x64-asan-qemu_kvm",
                "ci/zircon-x64-clang-no_opt-build_only",
                "ci/zircon-arm64-gcc-release-build_only",
                "ci/zircon-x64-clang-qemu_kvm",
                "ci/zircon-x64-gcc-no_opt-build_only",
                "ci/zircon-x64-clang-release-build_only",
                "ci/zircon-x64-gcc-qemu_kvm",
                "ci/zircon-x64-gcc-release-build_only",
                "ci/fuchsia-arm64-asan",
                "ci/fuchsia-arm64-debug",
                "ci/fuchsia-arm64-debug-build_default",
                "ci/fuchsia-arm64-release",
                "ci/fuchsia-x64-asan",
                "ci/fuchsia-x64-debug",
                "ci/fuchsia-x64-debug-build_default",
                "ci/fuchsia-x64-release",
                "ci/topaz-arm64-debug",
                "ci/topaz-arm64-debug-build_default",
                "ci/topaz-arm64-release",
                "ci/topaz-x64-debug",
                "ci/topaz-x64-debug-build_default",
                "ci/topaz-x64-release"
            ],
            notify_emails=["fuchsia-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "topaz/boards/x64.gni",
        "build.build_type": "release",
        "build.run_tests": True,
        "build.target": "x64",
        "build_type": "release",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("topaz-ci-builder"),
)
luci.builder(
    name="topaz-x64-release-host",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "topaz/boards/x64.gni",
        "build.build_type": "release",
        "build.run_tests": True,
        "build.target": "x64",
        "build_type": "release",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
    },
    service_account=fuchsia_infra_account("topaz-ci-builder"),
)
luci.builder(
    name="topaz-x64-release-host_driven",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "topaz/boards/x64.gni",
        "build.build_type": "release",
        "build.run_tests": True,
        "build.target": "x64",
        "build_type": "release",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "experimental.host_driven": True,
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
    },
    service_account=fuchsia_infra_account("topaz-ci-builder"),
)
luci.builder(
    name="topaz-x64-thinlto",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
        swarming.cache("thinlto",
                       name="thinlto",
                       wait_for_warm_cache=2 * time.minute),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=2 * time.hour,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "topaz/boards/x64.gni",
        "build.build_type": "thinlto",
        "build.run_tests": True,
        "build.target": "x64",
        "build_type": "thinlto",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("topaz-ci-builder"),
)
luci.builder(
    name="toulouse-x64-debug",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/toulouse.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "x64",
        "build.variants": ["host_asan"],
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": [],
        "product": "products/router.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="toulouse-x64-release",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/toulouse.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "release",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "x64",
        "build.variants": ["host_asan"],
        "build_type": "release",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": [],
        "product": "products/router.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="vulkan_cts-x64-release",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=15 * time.hour,
    notifies=[
        luci.notifier(
            name="vulkan_cts-x64-release-notifier",
            on_failure=True,
            notified_by=["ci/vulkan_cts-x64-release"],
            notify_emails=["tq-graphics@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "release",
        "build.packages": [
            "//garnet/packages:garnet",
            "//garnet/packages/testing:all",
            "//third_party/vulkan-cts/fuchsia:vulkan-cts"
        ],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "x64",
        "build.variants": ["host_asan"],
        "build_type": "release",
        "checkout.manifest": "flower",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "checkout.repo": "fuchsia",
        "environment_tags": ["vulkan-cts"],
        "experimental.serial_log": True,
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": [
            "//garnet/packages:garnet",
            "//garnet/packages/testing:all",
            "//third_party/vulkan-cts/fuchsia:vulkan-cts"
        ],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "x64",
        "test.swarming_io_timeout_secs": 0,
        "test.test_in_shards": True,
        "test.timeout_secs": 50400,
        "test_in_shards": True,
        "test_timeout_secs": 50400,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="vulkan_sdk",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="vulkan_sdk",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("tools-ci-builder"),
)
luci.builder(
    name="zircon-arm64-asan-qemu_kvm",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="zircon-arm64-asan-qemu_kvm-notifier",
            on_failure=True,
            notified_by=[
                "ci/zircon-arm64-asan-qemu_kvm",
                "ci/zircon-arm64-clang-no_opt-build_only",
                "ci/zircon-arm64-clang-qemu_kvm",
                "ci/zircon-arm64-gcc-no_opt-build_only",
                "ci/zircon-arm64-clang-release-build_only",
                "ci/zircon-arm64-gcc-qemu_kvm",
                "ci/zircon-x64-asan-qemu_kvm",
                "ci/zircon-x64-clang-no_opt-build_only",
                "ci/zircon-arm64-gcc-release-build_only",
                "ci/zircon-x64-clang-qemu_kvm",
                "ci/zircon-x64-gcc-no_opt-build_only",
                "ci/zircon-x64-clang-release-build_only",
                "ci/zircon-x64-gcc-qemu_kvm",
                "ci/zircon-x64-gcc-release-build_only",
                "ci/fuchsia-arm64-asan",
                "ci/fuchsia-arm64-debug",
                "ci/fuchsia-arm64-debug-build_default",
                "ci/fuchsia-arm64-release",
                "ci/fuchsia-x64-asan",
                "ci/fuchsia-x64-debug",
                "ci/fuchsia-x64-debug-build_default",
                "ci/fuchsia-x64-release",
                "ci/topaz-arm64-debug",
                "ci/topaz-arm64-debug-build_default",
                "ci/topaz-arm64-release",
                "ci/topaz-x64-debug",
                "ci/topaz-x64-debug-build_default",
                "ci/topaz-x64-release"
            ],
            notify_emails=["fuchsia-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "arm64",
        "variants": ["host_asan",
                     "asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="zircon-arm64-clang-enable_lock_dep",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "gn_args": ["enable_lock_dep=true"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "arm64",
        "variants": ["host_asan",
                     "clang"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="zircon-arm64-clang-large_tests-qemu_kvm",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "runtests_args": "-s -m -L",
        "target": "arm64",
        "variants": ["host_asan",
                     "clang"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="zircon-arm64-clang-no_opt-build_only",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="zircon-arm64-asan-qemu_kvm-notifier",
            on_failure=True,
            notified_by=[
                "ci/zircon-arm64-asan-qemu_kvm",
                "ci/zircon-arm64-clang-no_opt-build_only",
                "ci/zircon-arm64-clang-qemu_kvm",
                "ci/zircon-arm64-gcc-no_opt-build_only",
                "ci/zircon-arm64-clang-release-build_only",
                "ci/zircon-arm64-gcc-qemu_kvm",
                "ci/zircon-x64-asan-qemu_kvm",
                "ci/zircon-x64-clang-no_opt-build_only",
                "ci/zircon-arm64-gcc-release-build_only",
                "ci/zircon-x64-clang-qemu_kvm",
                "ci/zircon-x64-gcc-no_opt-build_only",
                "ci/zircon-x64-clang-release-build_only",
                "ci/zircon-x64-gcc-qemu_kvm",
                "ci/zircon-x64-gcc-release-build_only",
                "ci/fuchsia-arm64-asan",
                "ci/fuchsia-arm64-debug",
                "ci/fuchsia-arm64-debug-build_default",
                "ci/fuchsia-arm64-release",
                "ci/fuchsia-x64-asan",
                "ci/fuchsia-x64-debug",
                "ci/fuchsia-x64-debug-build_default",
                "ci/fuchsia-x64-release",
                "ci/topaz-arm64-debug",
                "ci/topaz-arm64-debug-build_default",
                "ci/topaz-arm64-release",
                "ci/topaz-x64-debug",
                "ci/topaz-x64-debug-build_default",
                "ci/topaz-x64-release"
            ],
            notify_emails=["fuchsia-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "gn_args": ["opt_level=-1"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "arm64",
        "variants": ["host_asan",
                     "clang"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="zircon-arm64-clang-no_user_linker_gc-build_only",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "gn_args": ["opt_level=0"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "arm64",
        "variants": ["host_asan",
                     "clang"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="zircon-arm64-clang-qemu",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "arm64",
        "use_kvm": False,
        "variants": ["host_asan",
                     "clang"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="zircon-arm64-clang-qemu_kvm",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="zircon-arm64-asan-qemu_kvm-notifier",
            on_failure=True,
            notified_by=[
                "ci/zircon-arm64-asan-qemu_kvm",
                "ci/zircon-arm64-clang-no_opt-build_only",
                "ci/zircon-arm64-clang-qemu_kvm",
                "ci/zircon-arm64-gcc-no_opt-build_only",
                "ci/zircon-arm64-clang-release-build_only",
                "ci/zircon-arm64-gcc-qemu_kvm",
                "ci/zircon-x64-asan-qemu_kvm",
                "ci/zircon-x64-clang-no_opt-build_only",
                "ci/zircon-arm64-gcc-release-build_only",
                "ci/zircon-x64-clang-qemu_kvm",
                "ci/zircon-x64-gcc-no_opt-build_only",
                "ci/zircon-x64-clang-release-build_only",
                "ci/zircon-x64-gcc-qemu_kvm",
                "ci/zircon-x64-gcc-release-build_only",
                "ci/fuchsia-arm64-asan",
                "ci/fuchsia-arm64-debug",
                "ci/fuchsia-arm64-debug-build_default",
                "ci/fuchsia-arm64-release",
                "ci/fuchsia-x64-asan",
                "ci/fuchsia-x64-debug",
                "ci/fuchsia-x64-debug-build_default",
                "ci/fuchsia-x64-release",
                "ci/topaz-arm64-debug",
                "ci/topaz-arm64-debug-build_default",
                "ci/topaz-arm64-release",
                "ci/topaz-x64-debug",
                "ci/topaz-x64-debug-build_default",
                "ci/topaz-x64-release"
            ],
            notify_emails=["fuchsia-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "arm64",
        "variants": ["host_asan",
                     "clang"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="zircon-arm64-clang-release-build_only",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="zircon-arm64-asan-qemu_kvm-notifier",
            on_failure=True,
            notified_by=[
                "ci/zircon-arm64-asan-qemu_kvm",
                "ci/zircon-arm64-clang-no_opt-build_only",
                "ci/zircon-arm64-clang-qemu_kvm",
                "ci/zircon-arm64-gcc-no_opt-build_only",
                "ci/zircon-arm64-clang-release-build_only",
                "ci/zircon-arm64-gcc-qemu_kvm",
                "ci/zircon-x64-asan-qemu_kvm",
                "ci/zircon-x64-clang-no_opt-build_only",
                "ci/zircon-arm64-gcc-release-build_only",
                "ci/zircon-x64-clang-qemu_kvm",
                "ci/zircon-x64-gcc-no_opt-build_only",
                "ci/zircon-x64-clang-release-build_only",
                "ci/zircon-x64-gcc-qemu_kvm",
                "ci/zircon-x64-gcc-release-build_only",
                "ci/fuchsia-arm64-asan",
                "ci/fuchsia-arm64-debug",
                "ci/fuchsia-arm64-debug-build_default",
                "ci/fuchsia-arm64-release",
                "ci/fuchsia-x64-asan",
                "ci/fuchsia-x64-debug",
                "ci/fuchsia-x64-debug-build_default",
                "ci/fuchsia-x64-release",
                "ci/topaz-arm64-debug",
                "ci/topaz-arm64-debug-build_default",
                "ci/topaz-arm64-release",
                "ci/topaz-x64-debug",
                "ci/topaz-x64-debug-build_default",
                "ci/topaz-x64-release"
            ],
            notify_emails=["fuchsia-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "gn_args": ["assert_level=0"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "arm64",
        "variants": ["host_asan",
                     "clang"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="zircon-arm64-clang-vim2",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "device_type": "Khadas Vim2 Max",
        "environment_label": "vim2",
        "environment_tags": ["vim2"],
        "gcs_bucket": "fuchsia-build",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "arm64",
        "variants": ["host_asan",
                     "clang"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="zircon-arm64-fuzz_asan",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "arm64",
        "variants": ["host_asan",
                     "asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="zircon-arm64-gcc-large_tests-qemu_kvm",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "runtests_args": "-s -m -L",
        "target": "arm64",
        "variants": ["host_asan",
                     "gcc"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="zircon-arm64-gcc-no_opt-build_only",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="zircon-arm64-asan-qemu_kvm-notifier",
            on_failure=True,
            notified_by=[
                "ci/zircon-arm64-asan-qemu_kvm",
                "ci/zircon-arm64-clang-no_opt-build_only",
                "ci/zircon-arm64-clang-qemu_kvm",
                "ci/zircon-arm64-gcc-no_opt-build_only",
                "ci/zircon-arm64-clang-release-build_only",
                "ci/zircon-arm64-gcc-qemu_kvm",
                "ci/zircon-x64-asan-qemu_kvm",
                "ci/zircon-x64-clang-no_opt-build_only",
                "ci/zircon-arm64-gcc-release-build_only",
                "ci/zircon-x64-clang-qemu_kvm",
                "ci/zircon-x64-gcc-no_opt-build_only",
                "ci/zircon-x64-clang-release-build_only",
                "ci/zircon-x64-gcc-qemu_kvm",
                "ci/zircon-x64-gcc-release-build_only",
                "ci/fuchsia-arm64-asan",
                "ci/fuchsia-arm64-debug",
                "ci/fuchsia-arm64-debug-build_default",
                "ci/fuchsia-arm64-release",
                "ci/fuchsia-x64-asan",
                "ci/fuchsia-x64-debug",
                "ci/fuchsia-x64-debug-build_default",
                "ci/fuchsia-x64-release",
                "ci/topaz-arm64-debug",
                "ci/topaz-arm64-debug-build_default",
                "ci/topaz-arm64-release",
                "ci/topaz-x64-debug",
                "ci/topaz-x64-debug-build_default",
                "ci/topaz-x64-release"
            ],
            notify_emails=["fuchsia-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "gn_args": ["opt_level=-1"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "arm64",
        "variants": ["host_asan",
                     "gcc"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="zircon-arm64-gcc-no_user_linker_gc-build_only",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "gn_args": ["opt_level=0"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "arm64",
        "variants": ["host_asan",
                     "gcc"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="zircon-arm64-gcc-qemu",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "arm64",
        "use_kvm": False,
        "variants": ["host_asan",
                     "gcc"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="zircon-arm64-gcc-qemu_kvm",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="zircon-arm64-asan-qemu_kvm-notifier",
            on_failure=True,
            notified_by=[
                "ci/zircon-arm64-asan-qemu_kvm",
                "ci/zircon-arm64-clang-no_opt-build_only",
                "ci/zircon-arm64-clang-qemu_kvm",
                "ci/zircon-arm64-gcc-no_opt-build_only",
                "ci/zircon-arm64-clang-release-build_only",
                "ci/zircon-arm64-gcc-qemu_kvm",
                "ci/zircon-x64-asan-qemu_kvm",
                "ci/zircon-x64-clang-no_opt-build_only",
                "ci/zircon-arm64-gcc-release-build_only",
                "ci/zircon-x64-clang-qemu_kvm",
                "ci/zircon-x64-gcc-no_opt-build_only",
                "ci/zircon-x64-clang-release-build_only",
                "ci/zircon-x64-gcc-qemu_kvm",
                "ci/zircon-x64-gcc-release-build_only",
                "ci/fuchsia-arm64-asan",
                "ci/fuchsia-arm64-debug",
                "ci/fuchsia-arm64-debug-build_default",
                "ci/fuchsia-arm64-release",
                "ci/fuchsia-x64-asan",
                "ci/fuchsia-x64-debug",
                "ci/fuchsia-x64-debug-build_default",
                "ci/fuchsia-x64-release",
                "ci/topaz-arm64-debug",
                "ci/topaz-arm64-debug-build_default",
                "ci/topaz-arm64-release",
                "ci/topaz-x64-debug",
                "ci/topaz-x64-debug-build_default",
                "ci/topaz-x64-release"
            ],
            notify_emails=["fuchsia-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "arm64",
        "variants": ["host_asan",
                     "gcc"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="zircon-arm64-gcc-release-build_only",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="zircon-arm64-asan-qemu_kvm-notifier",
            on_failure=True,
            notified_by=[
                "ci/zircon-arm64-asan-qemu_kvm",
                "ci/zircon-arm64-clang-no_opt-build_only",
                "ci/zircon-arm64-clang-qemu_kvm",
                "ci/zircon-arm64-gcc-no_opt-build_only",
                "ci/zircon-arm64-clang-release-build_only",
                "ci/zircon-arm64-gcc-qemu_kvm",
                "ci/zircon-x64-asan-qemu_kvm",
                "ci/zircon-x64-clang-no_opt-build_only",
                "ci/zircon-arm64-gcc-release-build_only",
                "ci/zircon-x64-clang-qemu_kvm",
                "ci/zircon-x64-gcc-no_opt-build_only",
                "ci/zircon-x64-clang-release-build_only",
                "ci/zircon-x64-gcc-qemu_kvm",
                "ci/zircon-x64-gcc-release-build_only",
                "ci/fuchsia-arm64-asan",
                "ci/fuchsia-arm64-debug",
                "ci/fuchsia-arm64-debug-build_default",
                "ci/fuchsia-arm64-release",
                "ci/fuchsia-x64-asan",
                "ci/fuchsia-x64-debug",
                "ci/fuchsia-x64-debug-build_default",
                "ci/fuchsia-x64-release",
                "ci/topaz-arm64-debug",
                "ci/topaz-arm64-debug-build_default",
                "ci/topaz-arm64-release",
                "ci/topaz-x64-debug",
                "ci/topaz-x64-debug-build_default",
                "ci/topaz-x64-release"
            ],
            notify_emails=["fuchsia-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "gn_args": ["assert_level=0"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "arm64",
        "variants": ["host_asan",
                     "gcc"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="zircon-arm64-lto-qemu_kvm",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "arm64",
        "variants": ["host_asan",
                     "lto"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="zircon-arm64-profile-qemu_kvm",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "arm64",
        "variants": ["host_asan",
                     "profile"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="zircon-arm64-profile-vim2",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "device_type": "Khadas Vim2 Max",
        "environment_label": "vim2",
        "environment_tags": ["vim2"],
        "gcs_bucket": "fuchsia-build",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "arm64",
        "variants": ["host_asan",
                     "profile"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="zircon-arm64-thinlto-qemu_kvm",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
        swarming.cache(
            "thinlto",
            name="thinlto",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "arm64",
        "variants": ["host_asan",
                     "thinlto"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="zircon-host-linux",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_host_tests": True,
        "run_tests": False,
        "target": "x64",
        "variants": ["host_asan",
                     "gcc"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="zircon-host-mac",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "mac_model": "Macmini7,1",
        "os": "Mac",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$infra/goma": {
            "local_output_cache": True,
        },
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_host_tests": True,
        "run_tests": False,
        "target": "x64",
        "variants": ["gcc"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="zircon-x64-asan-qemu_kvm",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="zircon-arm64-asan-qemu_kvm-notifier",
            on_failure=True,
            notified_by=[
                "ci/zircon-arm64-asan-qemu_kvm",
                "ci/zircon-arm64-clang-no_opt-build_only",
                "ci/zircon-arm64-clang-qemu_kvm",
                "ci/zircon-arm64-gcc-no_opt-build_only",
                "ci/zircon-arm64-clang-release-build_only",
                "ci/zircon-arm64-gcc-qemu_kvm",
                "ci/zircon-x64-asan-qemu_kvm",
                "ci/zircon-x64-clang-no_opt-build_only",
                "ci/zircon-arm64-gcc-release-build_only",
                "ci/zircon-x64-clang-qemu_kvm",
                "ci/zircon-x64-gcc-no_opt-build_only",
                "ci/zircon-x64-clang-release-build_only",
                "ci/zircon-x64-gcc-qemu_kvm",
                "ci/zircon-x64-gcc-release-build_only",
                "ci/fuchsia-arm64-asan",
                "ci/fuchsia-arm64-debug",
                "ci/fuchsia-arm64-debug-build_default",
                "ci/fuchsia-arm64-release",
                "ci/fuchsia-x64-asan",
                "ci/fuchsia-x64-debug",
                "ci/fuchsia-x64-debug-build_default",
                "ci/fuchsia-x64-release",
                "ci/topaz-arm64-debug",
                "ci/topaz-arm64-debug-build_default",
                "ci/topaz-arm64-release",
                "ci/topaz-x64-debug",
                "ci/topaz-x64-debug-build_default",
                "ci/topaz-x64-release"
            ],
            notify_emails=["fuchsia-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "x64",
        "variants": ["host_asan",
                     "asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="zircon-x64-clang-dawson_canyon",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "device_type": "Intel NUC Kit NUC7i5DNHE",
        "gcs_bucket": "fuchsia-build",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "x64",
        "variants": ["host_asan",
                     "clang"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="zircon-x64-clang-enable_lock_dep",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "gn_args": ["enable_lock_dep=true"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "x64",
        "variants": ["host_asan",
                     "clang"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="zircon-x64-clang-large_tests-qemu_kvm",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "runtests_args": "-s -m -L",
        "target": "x64",
        "variants": ["host_asan",
                     "clang"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="zircon-x64-clang-no_opt-build_only",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="zircon-arm64-asan-qemu_kvm-notifier",
            on_failure=True,
            notified_by=[
                "ci/zircon-arm64-asan-qemu_kvm",
                "ci/zircon-arm64-clang-no_opt-build_only",
                "ci/zircon-arm64-clang-qemu_kvm",
                "ci/zircon-arm64-gcc-no_opt-build_only",
                "ci/zircon-arm64-clang-release-build_only",
                "ci/zircon-arm64-gcc-qemu_kvm",
                "ci/zircon-x64-asan-qemu_kvm",
                "ci/zircon-x64-clang-no_opt-build_only",
                "ci/zircon-arm64-gcc-release-build_only",
                "ci/zircon-x64-clang-qemu_kvm",
                "ci/zircon-x64-gcc-no_opt-build_only",
                "ci/zircon-x64-clang-release-build_only",
                "ci/zircon-x64-gcc-qemu_kvm",
                "ci/zircon-x64-gcc-release-build_only",
                "ci/fuchsia-arm64-asan",
                "ci/fuchsia-arm64-debug",
                "ci/fuchsia-arm64-debug-build_default",
                "ci/fuchsia-arm64-release",
                "ci/fuchsia-x64-asan",
                "ci/fuchsia-x64-debug",
                "ci/fuchsia-x64-debug-build_default",
                "ci/fuchsia-x64-release",
                "ci/topaz-arm64-debug",
                "ci/topaz-arm64-debug-build_default",
                "ci/topaz-arm64-release",
                "ci/topaz-x64-debug",
                "ci/topaz-x64-debug-build_default",
                "ci/topaz-x64-release"
            ],
            notify_emails=["fuchsia-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "gn_args": ["opt_level=-1"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "x64",
        "variants": ["host_asan",
                     "clang"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="zircon-x64-clang-no_user_linker_gc-build_only",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "gn_args": ["opt_level=0"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "x64",
        "variants": ["host_asan",
                     "clang"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="zircon-x64-clang-qemu_kvm",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="zircon-arm64-asan-qemu_kvm-notifier",
            on_failure=True,
            notified_by=[
                "ci/zircon-arm64-asan-qemu_kvm",
                "ci/zircon-arm64-clang-no_opt-build_only",
                "ci/zircon-arm64-clang-qemu_kvm",
                "ci/zircon-arm64-gcc-no_opt-build_only",
                "ci/zircon-arm64-clang-release-build_only",
                "ci/zircon-arm64-gcc-qemu_kvm",
                "ci/zircon-x64-asan-qemu_kvm",
                "ci/zircon-x64-clang-no_opt-build_only",
                "ci/zircon-arm64-gcc-release-build_only",
                "ci/zircon-x64-clang-qemu_kvm",
                "ci/zircon-x64-gcc-no_opt-build_only",
                "ci/zircon-x64-clang-release-build_only",
                "ci/zircon-x64-gcc-qemu_kvm",
                "ci/zircon-x64-gcc-release-build_only",
                "ci/fuchsia-arm64-asan",
                "ci/fuchsia-arm64-debug",
                "ci/fuchsia-arm64-debug-build_default",
                "ci/fuchsia-arm64-release",
                "ci/fuchsia-x64-asan",
                "ci/fuchsia-x64-debug",
                "ci/fuchsia-x64-debug-build_default",
                "ci/fuchsia-x64-release",
                "ci/topaz-arm64-debug",
                "ci/topaz-arm64-debug-build_default",
                "ci/topaz-arm64-release",
                "ci/topaz-x64-debug",
                "ci/topaz-x64-debug-build_default",
                "ci/topaz-x64-release"
            ],
            notify_emails=["fuchsia-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "x64",
        "variants": ["host_asan",
                     "clang"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="zircon-x64-clang-release-build_only",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="zircon-arm64-asan-qemu_kvm-notifier",
            on_failure=True,
            notified_by=[
                "ci/zircon-arm64-asan-qemu_kvm",
                "ci/zircon-arm64-clang-no_opt-build_only",
                "ci/zircon-arm64-clang-qemu_kvm",
                "ci/zircon-arm64-gcc-no_opt-build_only",
                "ci/zircon-arm64-clang-release-build_only",
                "ci/zircon-arm64-gcc-qemu_kvm",
                "ci/zircon-x64-asan-qemu_kvm",
                "ci/zircon-x64-clang-no_opt-build_only",
                "ci/zircon-arm64-gcc-release-build_only",
                "ci/zircon-x64-clang-qemu_kvm",
                "ci/zircon-x64-gcc-no_opt-build_only",
                "ci/zircon-x64-clang-release-build_only",
                "ci/zircon-x64-gcc-qemu_kvm",
                "ci/zircon-x64-gcc-release-build_only",
                "ci/fuchsia-arm64-asan",
                "ci/fuchsia-arm64-debug",
                "ci/fuchsia-arm64-debug-build_default",
                "ci/fuchsia-arm64-release",
                "ci/fuchsia-x64-asan",
                "ci/fuchsia-x64-debug",
                "ci/fuchsia-x64-debug-build_default",
                "ci/fuchsia-x64-release",
                "ci/topaz-arm64-debug",
                "ci/topaz-arm64-debug-build_default",
                "ci/topaz-arm64-release",
                "ci/topaz-x64-debug",
                "ci/topaz-x64-debug-build_default",
                "ci/topaz-x64-release"
            ],
            notify_emails=["fuchsia-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "gn_args": ["assert_level=0"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "x64",
        "variants": ["host_asan",
                     "clang"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="zircon-x64-fuzz_asan",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "x64",
        "variants": ["host_asan",
                     "asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="zircon-x64-gcc-large_tests-qemu_kvm",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "runtests_args": "-s -m -L",
        "target": "x64",
        "variants": ["host_asan",
                     "gcc"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="zircon-x64-gcc-no_opt-build_only",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="zircon-arm64-asan-qemu_kvm-notifier",
            on_failure=True,
            notified_by=[
                "ci/zircon-arm64-asan-qemu_kvm",
                "ci/zircon-arm64-clang-no_opt-build_only",
                "ci/zircon-arm64-clang-qemu_kvm",
                "ci/zircon-arm64-gcc-no_opt-build_only",
                "ci/zircon-arm64-clang-release-build_only",
                "ci/zircon-arm64-gcc-qemu_kvm",
                "ci/zircon-x64-asan-qemu_kvm",
                "ci/zircon-x64-clang-no_opt-build_only",
                "ci/zircon-arm64-gcc-release-build_only",
                "ci/zircon-x64-clang-qemu_kvm",
                "ci/zircon-x64-gcc-no_opt-build_only",
                "ci/zircon-x64-clang-release-build_only",
                "ci/zircon-x64-gcc-qemu_kvm",
                "ci/zircon-x64-gcc-release-build_only",
                "ci/fuchsia-arm64-asan",
                "ci/fuchsia-arm64-debug",
                "ci/fuchsia-arm64-debug-build_default",
                "ci/fuchsia-arm64-release",
                "ci/fuchsia-x64-asan",
                "ci/fuchsia-x64-debug",
                "ci/fuchsia-x64-debug-build_default",
                "ci/fuchsia-x64-release",
                "ci/topaz-arm64-debug",
                "ci/topaz-arm64-debug-build_default",
                "ci/topaz-arm64-release",
                "ci/topaz-x64-debug",
                "ci/topaz-x64-debug-build_default",
                "ci/topaz-x64-release"
            ],
            notify_emails=["fuchsia-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "gn_args": ["opt_level=-1"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "x64",
        "variants": ["host_asan",
                     "gcc"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="zircon-x64-gcc-no_user_linker_gc-build_only",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "gn_args": ["opt_level=0"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "x64",
        "variants": ["host_asan",
                     "gcc"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="zircon-x64-gcc-qemu_kvm",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="zircon-arm64-asan-qemu_kvm-notifier",
            on_failure=True,
            notified_by=[
                "ci/zircon-arm64-asan-qemu_kvm",
                "ci/zircon-arm64-clang-no_opt-build_only",
                "ci/zircon-arm64-clang-qemu_kvm",
                "ci/zircon-arm64-gcc-no_opt-build_only",
                "ci/zircon-arm64-clang-release-build_only",
                "ci/zircon-arm64-gcc-qemu_kvm",
                "ci/zircon-x64-asan-qemu_kvm",
                "ci/zircon-x64-clang-no_opt-build_only",
                "ci/zircon-arm64-gcc-release-build_only",
                "ci/zircon-x64-clang-qemu_kvm",
                "ci/zircon-x64-gcc-no_opt-build_only",
                "ci/zircon-x64-clang-release-build_only",
                "ci/zircon-x64-gcc-qemu_kvm",
                "ci/zircon-x64-gcc-release-build_only",
                "ci/fuchsia-arm64-asan",
                "ci/fuchsia-arm64-debug",
                "ci/fuchsia-arm64-debug-build_default",
                "ci/fuchsia-arm64-release",
                "ci/fuchsia-x64-asan",
                "ci/fuchsia-x64-debug",
                "ci/fuchsia-x64-debug-build_default",
                "ci/fuchsia-x64-release",
                "ci/topaz-arm64-debug",
                "ci/topaz-arm64-debug-build_default",
                "ci/topaz-arm64-release",
                "ci/topaz-x64-debug",
                "ci/topaz-x64-debug-build_default",
                "ci/topaz-x64-release"
            ],
            notify_emails=["fuchsia-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "x64",
        "variants": ["host_asan",
                     "gcc"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="zircon-x64-gcc-release-build_only",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="zircon-arm64-asan-qemu_kvm-notifier",
            on_failure=True,
            notified_by=[
                "ci/zircon-arm64-asan-qemu_kvm",
                "ci/zircon-arm64-clang-no_opt-build_only",
                "ci/zircon-arm64-clang-qemu_kvm",
                "ci/zircon-arm64-gcc-no_opt-build_only",
                "ci/zircon-arm64-clang-release-build_only",
                "ci/zircon-arm64-gcc-qemu_kvm",
                "ci/zircon-x64-asan-qemu_kvm",
                "ci/zircon-x64-clang-no_opt-build_only",
                "ci/zircon-arm64-gcc-release-build_only",
                "ci/zircon-x64-clang-qemu_kvm",
                "ci/zircon-x64-gcc-no_opt-build_only",
                "ci/zircon-x64-clang-release-build_only",
                "ci/zircon-x64-gcc-qemu_kvm",
                "ci/zircon-x64-gcc-release-build_only",
                "ci/fuchsia-arm64-asan",
                "ci/fuchsia-arm64-debug",
                "ci/fuchsia-arm64-debug-build_default",
                "ci/fuchsia-arm64-release",
                "ci/fuchsia-x64-asan",
                "ci/fuchsia-x64-debug",
                "ci/fuchsia-x64-debug-build_default",
                "ci/fuchsia-x64-release",
                "ci/topaz-arm64-debug",
                "ci/topaz-arm64-debug-build_default",
                "ci/topaz-arm64-release",
                "ci/topaz-x64-debug",
                "ci/topaz-x64-debug-build_default",
                "ci/topaz-x64-release"
            ],
            notify_emails=["fuchsia-builder-status@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "gn_args": ["assert_level=0"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "x64",
        "variants": ["host_asan",
                     "gcc"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="zircon-x64-lto-qemu_kvm",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "x64",
        "variants": ["host_asan",
                     "lto"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="zircon-x64-profile-dawson_canyon",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "device_type": "Intel NUC Kit NUC7i5DNHE",
        "gcs_bucket": "fuchsia-build",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "x64",
        "variants": ["host_asan",
                     "profile"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="zircon-x64-profile-qemu_kvm",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "x64",
        "variants": ["host_asan",
                     "profile"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="zircon-x64-thinlto-qemu_kvm",
    bucket="ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
        swarming.cache(
            "thinlto",
            name="thinlto",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "gcs_bucket": "fuchsia-build",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "x64",
        "variants": ["host_asan",
                     "thinlto"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("zircon-ci-builder"),
)
luci.builder(
    name="fuchsia-arm64-debug",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/arm64.gni",
        "build.board": "boards/arm64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "arm64",
        "build.variants": ["host_asan"],
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.repo": "fuchsia",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "arm64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-arm64-release",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/arm64.gni",
        "build.board": "boards/arm64.gni",
        "build.build_type": "release",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "arm64",
        "build.variants": ["host_asan"],
        "build_type": "release",
        "checkout.manifest": "flower",
        "checkout.repo": "fuchsia",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "arm64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-host-mac",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "os": "Mac",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$infra/goma": {
            "local_output_cache": True,
        },
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.build_type": "release",
        "build.exclude_images": True,
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "x64",
        "build_type": "release",
        "checkout.manifest": "flower",
        "checkout.repo": "fuchsia",
        "environment_tags": ["mac"],
        "exclude_images": True,
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test_in_shards": True,
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-x64-debug",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "x64",
        "build.variants": ["host_asan"],
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.repo": "fuchsia",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="fuchsia-x64-release",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "release",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "x64",
        "build.variants": ["host_asan"],
        "build_type": "release",
        "checkout.manifest": "flower",
        "checkout.repo": "fuchsia",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="garnet-x64-perf-dawson_canyon",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia_perf",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "benchmarks_package": "garnet_benchmarks",
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "release",
        "build.target": "x64",
        "build.variants": ["host_asan"],
        "build_type": "release",
        "dashboard_bots_name": "garnet-x64-perf-dawson_canyon",
        "dashboard_masters_name": "fuchsia.ci",
        "device_type": "Intel NUC Kit NUC7i5DNHE",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "pave": False,
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "garnet",
        "target": "x64",
        "test_timeout_secs": 1200,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="host_prebuilts-x64-linux",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="prebuilt_host_tool",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "cipd_pkg_prefix": "fuchsia/tools",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "ninja_targets": [
            "tools/json_validator",
            "host_x64/banjo_bin",
            "zircon/tools-linux-arm64"
        ],
        "packages": [
            "//build/packages:json_validator",
            "//garnet/packages/prod:banjo"
        ],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("tools-ci-builder"),
)
luci.builder(
    name="host_prebuilts-x64-mac",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "os": "Mac",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="prebuilt_host_tool",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "cipd_pkg_prefix": "fuchsia/tools",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "ninja_targets": ["tools/json_validator",
                          "host_x64/banjo_bin"],
        "packages": [
            "//build/packages:json_validator",
            "//garnet/packages/prod:banjo"
        ],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("tools-ci-builder"),
)
luci.builder(
    name="peridot-x64-perf-dawson_canyon",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia_perf",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "benchmarks_package": "fuchsia_benchmarks",
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "release",
        "build.target": "x64",
        "build.variants": ["host_asan"],
        "build_type": "release",
        "dashboard_bots_name": "peridot-x64-perf-dawson_canyon",
        "dashboard_masters_name": "fuchsia.ci",
        "device_type": "Intel NUC Kit NUC7i5DNHE",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "peridot",
        "target": "x64",
        "test_timeout_secs": 1200,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="sdk-core-linux",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="sdk",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "cipd_root": "fuchsia",
        "embedded_images": True,
        "gcs_bucket": "fuchsia",
        "manifest": "flower",
        "ninja_targets": [
            "sdk/archive/core.tar.gz",
            "sdk/archive/fuchsia_dart.tar.gz",
            "sdk/archive/modular_testing.tar.gz"
        ],
        "packages": ["//topaz/packages/sdk:topaz"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "sdk_name": "core",
        "use_old_names": False,
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("infra-ci-builder"),
)
luci.builder(
    name="sdk-core-mac",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "os": "Mac",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="sdk",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "cipd_root": "fuchsia",
        "embedded_images": True,
        "gcs_bucket": "fuchsia",
        "manifest": "flower",
        "ninja_targets": [
            "sdk/archive/core.tar.gz",
            "sdk/archive/fuchsia_dart.tar.gz",
            "sdk/archive/modular_testing.tar.gz"
        ],
        "packages": ["//topaz/packages/sdk:topaz"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "sdk_name": "core",
        "use_old_names": False,
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("infra-ci-builder"),
)
luci.builder(
    name="sdk-core-subbuild-arm64-linux",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="sdk_subbuild",
                          ),
    execution_timeout=90 * time.minute,
    priority=20,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "cipd_root": "fuchsia",
        "embedded_images": True,
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "ninja_targets": [
            "sdk/archive/core.tar.gz",
            "sdk/archive/fuchsia_dart.tar.gz",
            "sdk/archive/modular_testing.tar.gz"
        ],
        "packages": ["//topaz/packages/sdk:topaz"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "sdk_name": "core",
        "target": "arm64",
        "use_old_names": False,
    },
    service_account=fuchsia_infra_account("infra-ci-builder"),
)
luci.builder(
    name="sdk-core-subbuild-arm64-mac",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "os": "Mac",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="sdk_subbuild",
                          ),
    execution_timeout=90 * time.minute,
    priority=20,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "cipd_root": "fuchsia",
        "embedded_images": True,
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "ninja_targets": [
            "sdk/archive/core.tar.gz",
            "sdk/archive/fuchsia_dart.tar.gz",
            "sdk/archive/modular_testing.tar.gz"
        ],
        "packages": ["//topaz/packages/sdk:topaz"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "sdk_name": "core",
        "target": "arm64",
        "use_old_names": False,
    },
    service_account=fuchsia_infra_account("infra-ci-builder"),
)
luci.builder(
    name="sdk-core-subbuild-x64-linux",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="sdk_subbuild",
                          ),
    execution_timeout=90 * time.minute,
    priority=20,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "cipd_root": "fuchsia",
        "embedded_images": True,
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "ninja_targets": [
            "sdk/archive/core.tar.gz",
            "sdk/archive/fuchsia_dart.tar.gz",
            "sdk/archive/modular_testing.tar.gz"
        ],
        "packages": ["//topaz/packages/sdk:topaz"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "sdk_name": "core",
        "target": "x64",
        "use_old_names": False,
    },
    service_account=fuchsia_infra_account("infra-ci-builder"),
)
luci.builder(
    name="sdk-core-subbuild-x64-mac",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "os": "Mac",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="sdk_subbuild",
                          ),
    execution_timeout=90 * time.minute,
    priority=20,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "cipd_root": "fuchsia",
        "embedded_images": True,
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "ninja_targets": [
            "sdk/archive/core.tar.gz",
            "sdk/archive/fuchsia_dart.tar.gz",
            "sdk/archive/modular_testing.tar.gz"
        ],
        "packages": ["//topaz/packages/sdk:topaz"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "sdk_name": "core",
        "target": "x64",
        "use_old_names": False,
    },
    service_account=fuchsia_infra_account("infra-ci-builder"),
)
luci.builder(
    name="sdk-images-arm64",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="sdk_subbuild",
                          ),
    execution_timeout=90 * time.minute,
    priority=20,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "cipd_root": "fuchsia",
        "embedded_images": True,
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "ninja_targets": [
            "sdk/archive/core.tar.gz",
            "sdk/archive/fuchsia_dart.tar.gz",
            "sdk/archive/modular_testing.tar.gz"
        ],
        "packages": ["//topaz/packages/sdk:topaz"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "sdk_name": "core",
        "target": "arm64",
        "use_old_names": False,
    },
    service_account=fuchsia_infra_account("infra-ci-builder"),
)
luci.builder(
    name="sdk-images-x64",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="sdk_subbuild",
                          ),
    execution_timeout=90 * time.minute,
    priority=20,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "cipd_root": "fuchsia",
        "embedded_images": True,
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "ninja_targets": [
            "sdk/archive/core.tar.gz",
            "sdk/archive/fuchsia_dart.tar.gz",
            "sdk/archive/modular_testing.tar.gz"
        ],
        "packages": ["//topaz/packages/sdk:topaz"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "sdk_name": "core",
        "target": "x64",
        "use_old_names": False,
    },
    service_account=fuchsia_infra_account("infra-ci-builder"),
)
luci.builder(
    name="terminal-x64-release",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "release",
        "build.packages": ["//bundles/buildbot:terminal"],
        "build.product": "products/terminal.gni",
        "build.run_tests": True,
        "build.target": "x64",
        "build.variants": ["host_asan"],
        "build_type": "release",
        "checkout.manifest": "flower",
        "checkout.repo": "fuchsia",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:terminal"],
        "product": "products/terminal.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "variants": ["host_asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="topaz-arm64-debug",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "topaz/boards/arm64.gni",
        "build.build_type": "debug",
        "build.run_tests": True,
        "build.target": "arm64",
        "build_type": "debug",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "run_tests": True,
        "target": "arm64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="topaz-arm64-release",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "topaz/boards/arm64.gni",
        "build.build_type": "release",
        "build.run_tests": True,
        "build.target": "arm64",
        "build_type": "release",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "run_tests": True,
        "target": "arm64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="topaz-host-mac",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "os": "Mac",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$infra/goma": {
            "local_output_cache": True,
        },
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.build_type": "release",
        "build.exclude_images": True,
        "build.run_tests": True,
        "build.target": "x64",
        "build_type": "release",
        "environment_tags": ["mac"],
        "exclude_images": True,
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test_in_shards": True,
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="topaz-licenses",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="licenses",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.run_tests": True,
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "run_tests": True,
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="topaz-x64-debug",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "topaz/boards/x64.gni",
        "build.build_type": "debug",
        "build.run_tests": True,
        "build.target": "x64",
        "build_type": "debug",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="topaz-x64-perf-dawson_canyon",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia_perf",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "benchmarks_package": "topaz_benchmarks",
        "board": "topaz/boards/x64.gni",
        "build.build_type": "release",
        "build.target": "x64",
        "build_type": "release",
        "dashboard_bots_name": "topaz-x64-perf-dawson_canyon",
        "dashboard_masters_name": "fuchsia.ci",
        "device_type": "Intel NUC Kit NUC7i5DNHE",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "target": "x64",
        "test_timeout_secs": 1200,
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="topaz-x64-release",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "topaz/boards/x64.gni",
        "build.build_type": "release",
        "build.run_tests": True,
        "build.target": "x64",
        "build_type": "release",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="toulouse-x64-debug",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/toulouse.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "x64",
        "build.variants": ["host_asan"],
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.repo": "fuchsia",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": [],
        "product": "products/router.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "variants": ["host_asan"],
    },
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="toulouse-x64-release",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/toulouse.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "release",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "x64",
        "build.variants": ["host_asan"],
        "build_type": "release",
        "checkout.manifest": "flower",
        "checkout.repo": "fuchsia",
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "packages": [],
        "product": "products/router.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "variants": ["host_asan"],
    },
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="zircon-arm64-asan-qemu_kvm",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "gcs_bucket": "fuchsia-build",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "arm64",
        "variants": ["host_asan",
                     "asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="zircon-arm64-clang-enable_lock_dep",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "gcs_bucket": "fuchsia-build",
        "gn_args": ["enable_lock_dep=true"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "arm64",
        "variants": ["host_asan",
                     "clang"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="zircon-arm64-clang-no_opt-build_only",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "gcs_bucket": "fuchsia-build",
        "gn_args": ["opt_level=-1"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "arm64",
        "variants": ["host_asan",
                     "clang"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="zircon-arm64-clang-no_user_linker_gc-build_only",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "gcs_bucket": "fuchsia-build",
        "gn_args": ["opt_level=0"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "arm64",
        "variants": ["host_asan",
                     "clang"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="zircon-arm64-clang-qemu",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "gcs_bucket": "fuchsia-build",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "arm64",
        "use_kvm": False,
        "variants": ["host_asan",
                     "clang"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="zircon-arm64-clang-qemu_kvm",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "gcs_bucket": "fuchsia-build",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "arm64",
        "variants": ["host_asan",
                     "clang"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="zircon-arm64-clang-release-build_only",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "gcs_bucket": "fuchsia-build",
        "gn_args": ["assert_level=0"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "arm64",
        "variants": ["host_asan",
                     "clang"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="zircon-arm64-gcc-no_opt-build_only",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "gcs_bucket": "fuchsia-build",
        "gn_args": ["opt_level=-1"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "arm64",
        "variants": ["host_asan",
                     "gcc"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="zircon-arm64-gcc-no_user_linker_gc-build_only",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "gcs_bucket": "fuchsia-build",
        "gn_args": ["opt_level=0"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "arm64",
        "variants": ["host_asan",
                     "gcc"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="zircon-arm64-gcc-qemu",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "gcs_bucket": "fuchsia-build",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "arm64",
        "use_kvm": False,
        "variants": ["host_asan",
                     "gcc"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="zircon-arm64-gcc-qemu_kvm",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "gcs_bucket": "fuchsia-build",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "arm64",
        "variants": ["host_asan",
                     "gcc"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="zircon-arm64-gcc-release-build_only",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "gcs_bucket": "fuchsia-build",
        "gn_args": ["assert_level=0"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "arm64",
        "variants": ["host_asan",
                     "gcc"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="zircon-host-linux",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "gcs_bucket": "fuchsia-build",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_host_tests": True,
        "run_tests": False,
        "target": "x64",
        "variants": ["host_asan",
                     "gcc"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="zircon-host-mac",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "mac_model": "Macmini7,1",
        "os": "Mac",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$infra/goma": {
            "local_output_cache": True,
        },
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "gcs_bucket": "fuchsia-build",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_host_tests": True,
        "run_tests": False,
        "target": "x64",
        "variants": ["gcc"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="zircon-x64-asan-qemu_kvm",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "gcs_bucket": "fuchsia-build",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "x64",
        "variants": ["host_asan",
                     "asan"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="zircon-x64-clang-dawson_canyon",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "device_type": "Intel NUC Kit NUC7i5DNHE",
        "gcs_bucket": "fuchsia-build",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "x64",
        "variants": ["host_asan",
                     "clang"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="zircon-x64-clang-enable_lock_dep",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "gcs_bucket": "fuchsia-build",
        "gn_args": ["enable_lock_dep=true"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "x64",
        "variants": ["host_asan",
                     "clang"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="zircon-x64-clang-no_opt-build_only",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "gcs_bucket": "fuchsia-build",
        "gn_args": ["opt_level=-1"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "x64",
        "variants": ["host_asan",
                     "clang"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="zircon-x64-clang-no_user_linker_gc-build_only",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "gcs_bucket": "fuchsia-build",
        "gn_args": ["opt_level=0"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "x64",
        "variants": ["host_asan",
                     "clang"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="zircon-x64-clang-qemu_kvm",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "gcs_bucket": "fuchsia-build",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "x64",
        "variants": ["host_asan",
                     "clang"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="zircon-x64-clang-release-build_only",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "gcs_bucket": "fuchsia-build",
        "gn_args": ["assert_level=0"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "x64",
        "variants": ["host_asan",
                     "clang"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="zircon-x64-gcc-no_opt-build_only",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "gcs_bucket": "fuchsia-build",
        "gn_args": ["opt_level=-1"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "x64",
        "variants": ["host_asan",
                     "gcc"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="zircon-x64-gcc-no_user_linker_gc-build_only",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "gcs_bucket": "fuchsia-build",
        "gn_args": ["opt_level=0"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "x64",
        "variants": ["host_asan",
                     "gcc"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="zircon-x64-gcc-qemu_kvm",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "gcs_bucket": "fuchsia-build",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "x64",
        "variants": ["host_asan",
                     "gcc"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="zircon-x64-gcc-release-build_only",
    bucket="global.ci",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.ci",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "gcs_bucket": "fuchsia-build",
        "gn_args": ["assert_level=0"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "x64",
        "variants": ["host_asan",
                     "gcc"],
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-ci-builder"),
)
luci.builder(
    name="aemu-linux-x64",
    bucket="prod",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.prod",
    },
    executable=luci.recipe(name="aemu",
                          ),
    execution_timeout=1 * time.hour,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-prod-builder"),
)
luci.builder(
    name="aemu-mac-x64",
    bucket="prod",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "os": "Mac",
        "pool": "luci.fuchsia.prod",
    },
    executable=luci.recipe(name="aemu",
                          ),
    execution_timeout=1 * time.hour,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-prod-builder"),
)
luci.builder(
    name="clang",
    bucket="prod",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "1",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.prod",
    },
    executable=luci.recipe(name="buildbucket_trigger",
                          ),
    execution_timeout=5 * time.hour,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "builders": ["clang-linux-arm64",
                     "clang-linux-x64",
                     "clang-mac-x64"],
        "timeout": 7200,
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-prod-builder"),
)
luci.builder(
    name="clang-linux-arm64",
    bucket="prod",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "32",
        "os": "Linux",
        "pool": "luci.fuchsia.prod",
    },
    executable=luci.recipe(name="clang_toolchain",
                          ),
    execution_timeout=5 * time.hour,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "platform": "linux-arm64",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-prod-builder"),
)
luci.builder(
    name="clang-linux-x64",
    bucket="prod",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "32",
        "os": "Linux",
        "pool": "luci.fuchsia.prod",
    },
    executable=luci.recipe(name="clang_toolchain",
                          ),
    execution_timeout=5 * time.hour,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "platform": "linux-amd64",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-prod-builder"),
)
luci.builder(
    name="clang-mac-x64",
    bucket="prod",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "24",
        "os": "Mac",
        "pool": "luci.fuchsia.prod",
    },
    executable=luci.recipe(name="clang_toolchain",
                          ),
    execution_timeout=5 * time.hour,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "platform": "mac-amd64",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-prod-builder"),
)
luci.builder(
    name="tools",
    bucket="prod",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.prod",
    },
    executable=luci.recipe(name="tools",
                          ),
    execution_timeout=30 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "manifest": "manifest",
        "packages": [
            "fuchsia.googlesource.com/tools/cmd/bloatalyzer",
            "fuchsia.googlesource.com/tools/cmd/botanist",
            "fuchsia.googlesource.com/tools/cmd/covargs",
            "fuchsia.googlesource.com/tools/cmd/dump_breakpad_symbols",
            "fuchsia.googlesource.com/tools/cmd/gndoc",
            "fuchsia.googlesource.com/tools/cmd/health_checker",
            "fuchsia.googlesource.com/tools/cmd/ninjatrace",
            "fuchsia.googlesource.com/tools/cmd/symbolize",
            "fuchsia.googlesource.com/tools/cmd/testrunner",
            "fuchsia.googlesource.com/tools/cmd/testsharder"
        ],
        "project": "tools",
        "remote": "https://fuchsia.googlesource.com/tools",
    },
    schedule="triggered",
    service_account=fuchsia_infra_account("fuchsia-prod-builder"),
)
luci.builder(
    name="bringup-arm64-asan-qemu_kvm",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/arm64.gni",
        "build.board": "boards/arm64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:bringup"],
        "build.product": "products/bringup.gni",
        "build.run_tests": True,
        "build.target": "arm64",
        "build.variants": ["asan",
                           "host_asan"],
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.repo": "fuchsia",
        "device_type": "QEMU",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:bringup"],
        "pave": False,
        "product": "products/bringup.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "arm64",
        "test.device_type": "QEMU",
        "test.pave": False,
        "test.test_in_shards": False,
        "test.timeout_secs": 1800,
        "test_in_shards": False,
        "test_timeout_secs": 2700,
        "tryjob": True,
        "variants": ["asan",
                     "host_asan"],
    },
    service_account=fuchsia_infra_account("fuchsia-try-builder"),
)
luci.builder(
    name="bringup-arm64-clang-qemu_kvm",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/arm64.gni",
        "build.board": "boards/arm64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:bringup"],
        "build.product": "products/bringup.gni",
        "build.run_tests": True,
        "build.target": "arm64",
        "build.variants": ["clang"],
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.repo": "fuchsia",
        "device_type": "QEMU",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:bringup"],
        "pave": False,
        "product": "products/bringup.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "arm64",
        "test.device_type": "QEMU",
        "test.pave": False,
        "test.test_in_shards": False,
        "test.timeout_secs": 1800,
        "test_in_shards": False,
        "test_timeout_secs": 1800,
        "tryjob": True,
        "variants": ["clang"],
    },
    service_account=fuchsia_infra_account("fuchsia-try-builder"),
)
luci.builder(
    name="bringup-arm64-gcc-qemu_kvm",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/arm64.gni",
        "build.board": "boards/arm64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:bringup"],
        "build.product": "products/bringup.gni",
        "build.run_tests": True,
        "build.target": "arm64",
        "build.variants": ["host_asan"],
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.repo": "fuchsia",
        "device_type": "QEMU",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:bringup"],
        "pave": False,
        "product": "products/bringup.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "arm64",
        "test.device_type": "QEMU",
        "test.pave": False,
        "test.test_in_shards": False,
        "test.timeout_secs": 1800,
        "test_in_shards": False,
        "test_timeout_secs": 1800,
        "tryjob": True,
        "variants": ["host_asan"],
    },
    service_account=fuchsia_infra_account("fuchsia-try-builder"),
)
luci.builder(
    name="bringup-x64-asan-qemu_kvm",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:bringup"],
        "build.product": "products/bringup.gni",
        "build.run_tests": True,
        "build.target": "x64",
        "build.variants": ["asan",
                           "host_asan"],
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.repo": "fuchsia",
        "device_type": "QEMU",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:bringup"],
        "pave": False,
        "product": "products/bringup.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "x64",
        "test.device_type": "QEMU",
        "test.pave": False,
        "test.test_in_shards": False,
        "test.timeout_secs": 1800,
        "test_in_shards": False,
        "test_timeout_secs": 1800,
        "tryjob": True,
        "variants": ["asan",
                     "host_asan"],
    },
    service_account=fuchsia_infra_account("fuchsia-try-builder"),
)
luci.builder(
    name="bringup-x64-clang-qemu_kvm",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:bringup"],
        "build.product": "products/bringup.gni",
        "build.run_tests": True,
        "build.target": "x64",
        "build.variants": ["clang"],
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.repo": "fuchsia",
        "device_type": "QEMU",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:bringup"],
        "pave": False,
        "product": "products/bringup.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "x64",
        "test.device_type": "QEMU",
        "test.pave": False,
        "test.test_in_shards": False,
        "test.timeout_secs": 1800,
        "test_in_shards": False,
        "test_timeout_secs": 1800,
        "tryjob": True,
        "variants": ["clang"],
    },
    service_account=fuchsia_infra_account("fuchsia-try-builder"),
)
luci.builder(
    name="bringup-x64-gcc-qemu_kvm",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:bringup"],
        "build.product": "products/bringup.gni",
        "build.run_tests": True,
        "build.target": "x64",
        "build.variants": ["host_asan"],
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.repo": "fuchsia",
        "device_type": "QEMU",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:bringup"],
        "pave": False,
        "product": "products/bringup.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "x64",
        "test.device_type": "QEMU",
        "test.pave": False,
        "test.test_in_shards": False,
        "test.timeout_secs": 1800,
        "test_in_shards": False,
        "test_timeout_secs": 1800,
        "tryjob": True,
        "variants": ["host_asan"],
    },
    service_account=fuchsia_infra_account("fuchsia-try-builder"),
)
luci.builder(
    name="cobalt-x64-linux",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="cobalt",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "manifest": "cobalt",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/manifest",
        "target": "x64",
        "tryjob": True,
    },
    service_account=fuchsia_infra_account("cobalt-try-builder"),
)
luci.builder(
    name="cobalt-x64-rel-build-only",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    notifies=[
        luci.notifier(
            name="cobalt-x64-rel-build-only-notifier",
            on_failure=True,
            notified_by=["ci/cobalt-x64-rel-build-only"],
            notify_emails=["cobalt-alerts@google.com"],
        ),
    ],
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.build_type": "release",
        "build.exclude_images": True,
        "build.packages": ["//src/cobalt:tests", "//src/lib/cobalt:tests"],
        "build.product": "products/core.gni",
        "build.target": "x64",
        "build_type": "release",
        "checkout.manifest": "flower",
        "checkout.repo": "fuchsia",
        "exclude_images": True,
        "manifest": "flower",
        "packages": ["//src/cobalt:tests", "//src/lib/cobalt:tests"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "target": "x64",
        "tryjob": True,
    },
    service_account=fuchsia_infra_account("fuchsia-try-builder"),
)
luci.builder(
    name="doc-checker",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="doc_checker",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.variants": ["host_asan"],
        "checkout.manifest": "flower",
        "checkout.repo": "fuchsia",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "tryjob": True,
        "variants": ["host_asan"],
    },
    service_account=fuchsia_infra_account("fuchsia-try-builder"),
)
luci.builder(
    name="fuchsia-arm64-asan",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/arm64.gni",
        "build.board": "boards/arm64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "arm64",
        "build.variants": ["asan",
                           "host_asan"],
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.repo": "fuchsia",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "arm64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 2700,
        "tryjob": True,
        "variants": ["asan",
                     "host_asan"],
    },
    service_account=fuchsia_infra_account("fuchsia-try-builder"),
)
luci.builder(
    name="fuchsia-arm64-debug",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/arm64.gni",
        "build.board": "boards/arm64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "arm64",
        "build.variants": ["host_asan"],
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.repo": "fuchsia",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "arm64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "tryjob": True,
        "variants": ["host_asan"],
    },
    service_account=fuchsia_infra_account("fuchsia-try-builder"),
)
luci.builder(
    name="fuchsia-arm64-debug-build_default",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/arm64.gni",
        "build.board": "boards/arm64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.target": "arm64",
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.repo": "fuchsia",
        "manifest": "flower",
        "ninja_targets": [":default"],
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "target": "arm64",
        "tryjob": True,
    },
    service_account=fuchsia_infra_account("fuchsia-try-builder"),
)
luci.builder(
    name="fuchsia-arm64-debug-mac-build_default",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "os": "Mac",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/arm64.gni",
        "build.board": "boards/arm64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.target": "arm64",
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.repo": "fuchsia",
        "manifest": "flower",
        "ninja_targets": [":default"],
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "target": "arm64",
        "tryjob": True,
    },
    service_account=fuchsia_infra_account("fuchsia-try-builder"),
)
luci.builder(
    name="fuchsia-arm64-debug-vim2",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/arm64.gni",
        "build.board": "boards/arm64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "arm64",
        "build.variants": ["host_asan"],
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.repo": "fuchsia",
        "device_type": "Khadas Vim2 Max",
        "environment_label": "vim2",
        "environment_tags": ["vim2"],
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "arm64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 2400,
        "tryjob": True,
        "variants": ["host_asan"],
    },
    service_account=fuchsia_infra_account("fuchsia-try-builder"),
)
luci.builder(
    name="fuchsia-arm64-fuzz_asan",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board":
            "boards/arm64.gni",
        "build.board":
            "boards/arm64.gni",
        "build.build_type":
            "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product":
            "products/core.gni",
        "build.target":
            "arm64",
        "build_type":
            "debug",
        "checkout.manifest":
            "flower",
        "checkout.repo":
            "fuchsia",
        "manifest":
            "flower",
        "packages": ["//bundles/buildbot:core"],
        "product":
            "products/core.gni",
        "project":
            "integration",
        "remote":
            "https://fuchsia.googlesource.com/integration",
        "repo":
            "fuchsia",
        "target":
            "arm64",
        "tryjob":
            True,
        "variants": [
            "{variant=\"asan-fuzzer\" target_type=[\"fuzzed_executable\"]}"
        ],
    },
    service_account=fuchsia_infra_account("fuchsia-try-builder"),
)
luci.builder(
    name="fuchsia-arm64-fuzz_ubsan",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board":
            "boards/arm64.gni",
        "build.board":
            "boards/arm64.gni",
        "build.build_type":
            "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product":
            "products/core.gni",
        "build.target":
            "arm64",
        "build_type":
            "debug",
        "checkout.manifest":
            "flower",
        "checkout.repo":
            "fuchsia",
        "manifest":
            "flower",
        "packages": ["//bundles/buildbot:core"],
        "product":
            "products/core.gni",
        "project":
            "integration",
        "remote":
            "https://fuchsia.googlesource.com/integration",
        "repo":
            "fuchsia",
        "target":
            "arm64",
        "tryjob":
            True,
        "variants": [
            "{variant=\"ubsan-fuzzer\" target_type=[\"fuzzed_executable\"]}"
        ],
    },
    service_account=fuchsia_infra_account("fuchsia-try-builder"),
)
luci.builder(
    name="fuchsia-arm64-release",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/arm64.gni",
        "build.board": "boards/arm64.gni",
        "build.build_type": "release",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "arm64",
        "build.variants": ["host_asan"],
        "build_type": "release",
        "checkout.manifest": "flower",
        "checkout.repo": "fuchsia",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "arm64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "tryjob": True,
        "variants": ["host_asan"],
    },
    service_account=fuchsia_infra_account("fuchsia-try-builder"),
)
luci.builder(
    name="fuchsia-host-mac",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "os": "Mac",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$infra/goma": {
            "local_output_cache": True,
        },
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.build_type": "release",
        "build.exclude_images": True,
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "x64",
        "build_type": "release",
        "checkout.manifest": "flower",
        "checkout.repo": "fuchsia",
        "environment_tags": ["mac"],
        "exclude_images": True,
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test_in_shards": True,
        "tryjob": True,
    },
    service_account=fuchsia_infra_account("fuchsia-try-builder"),
)
luci.builder(
    name="fuchsia-x64-asan",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "x64",
        "build.variants": ["asan",
                           "host_asan"],
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.repo": "fuchsia",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "tryjob": True,
        "variants": ["asan",
                     "host_asan"],
    },
    service_account=fuchsia_infra_account("fuchsia-try-builder"),
)
luci.builder(
    name="fuchsia-x64-debug",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "x64",
        "build.variants": ["host_asan"],
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.repo": "fuchsia",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "tryjob": True,
        "variants": ["host_asan"],
    },
    service_account=fuchsia_infra_account("fuchsia-try-builder"),
)
luci.builder(
    name="fuchsia-x64-debug-acts-bt1-dawson_canyon",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "x64",
        "build.variants": ["host_asan"],
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.repo": "fuchsia",
        "environment_tags": ["acts-connectivity-bt1"],
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "tryjob": True,
        "variants": ["host_asan"],
    },
    service_account=fuchsia_infra_account("fuchsia-try-builder"),
)
luci.builder(
    name="fuchsia-x64-debug-acts-wifi-dawson_canyon",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=19 * time.hour,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "x64",
        "build.variants": ["host_asan"],
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.repo": "fuchsia",
        "environment_tags": ["acts-connectivity-wifi"],
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 64800,
        "test_in_shards": True,
        "test_timeout_secs": 64800,
        "tryjob": True,
        "variants": ["host_asan"],
    },
    service_account=fuchsia_infra_account("fuchsia-try-builder"),
)
luci.builder(
    name="fuchsia-x64-debug-build_default",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.target": "x64",
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.repo": "fuchsia",
        "manifest": "flower",
        "ninja_targets": [":default"],
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "target": "x64",
        "tryjob": True,
    },
    service_account=fuchsia_infra_account("fuchsia-try-builder"),
)
luci.builder(
    name="fuchsia-x64-debug-mac-build_default",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "os": "Mac",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.target": "x64",
        "build_type": "debug",
        "checkout.manifest": "flower",
        "checkout.repo": "fuchsia",
        "manifest": "flower",
        "ninja_targets": [":default"],
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "target": "x64",
        "tryjob": True,
    },
    service_account=fuchsia_infra_account("fuchsia-try-builder"),
)
luci.builder(
    name="fuchsia-x64-fuzz_asan",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board":
            "boards/x64.gni",
        "build.board":
            "boards/x64.gni",
        "build.build_type":
            "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product":
            "products/core.gni",
        "build.target":
            "x64",
        "build_type":
            "debug",
        "checkout.manifest":
            "flower",
        "checkout.repo":
            "fuchsia",
        "manifest":
            "flower",
        "packages": ["//bundles/buildbot:core"],
        "product":
            "products/core.gni",
        "project":
            "integration",
        "remote":
            "https://fuchsia.googlesource.com/integration",
        "repo":
            "fuchsia",
        "target":
            "x64",
        "tryjob":
            True,
        "variants": [
            "{variant=\"asan-fuzzer\" target_type=[\"fuzzed_executable\"]}"
        ],
    },
    service_account=fuchsia_infra_account("fuchsia-try-builder"),
)
luci.builder(
    name="fuchsia-x64-fuzz_ubsan",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board":
            "boards/x64.gni",
        "build.board":
            "boards/x64.gni",
        "build.build_type":
            "debug",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product":
            "products/core.gni",
        "build.target":
            "x64",
        "build_type":
            "debug",
        "checkout.manifest":
            "flower",
        "checkout.repo":
            "fuchsia",
        "manifest":
            "flower",
        "packages": ["//bundles/buildbot:core"],
        "product":
            "products/core.gni",
        "project":
            "integration",
        "remote":
            "https://fuchsia.googlesource.com/integration",
        "repo":
            "fuchsia",
        "target":
            "x64",
        "tryjob":
            True,
        "variants": [
            "{variant=\"ubsan-fuzzer\" target_type=[\"fuzzed_executable\"]}"
        ],
    },
    service_account=fuchsia_infra_account("fuchsia-try-builder"),
)
luci.builder(
    name="fuchsia-x64-release",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "release",
        "build.packages": ["//bundles/buildbot:core"],
        "build.product": "products/core.gni",
        "build.run_tests": True,
        "build.target": "x64",
        "build.variants": ["host_asan"],
        "build_type": "release",
        "checkout.manifest": "flower",
        "checkout.repo": "fuchsia",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "tryjob": True,
        "variants": ["host_asan"],
    },
    service_account=fuchsia_infra_account("fuchsia-try-builder"),
)
luci.builder(
    name="garnet-arm64-perf-vim2",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia_perf",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "benchmarks_package": "garnet_benchmarks",
        "board": "boards/arm64.gni",
        "build.board": "boards/arm64.gni",
        "build.build_type": "release",
        "build.target": "arm64",
        "build.variants": ["host_asan"],
        "build_type": "release",
        "dashboard_bots_name": "garnet-arm64-perf-vim2",
        "dashboard_masters_name": "fuchsia.try",
        "device_type": "Khadas Vim2 Max",
        "environment_label": "vim2",
        "environment_tags": ["vim2"],
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "pave": False,
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "garnet",
        "target": "arm64",
        "test_timeout_secs": 1200,
        "tryjob": True,
        "variants": ["host_asan"],
    },
    service_account=fuchsia_infra_account("garnet-try-builder"),
)
luci.builder(
    name="garnet-x64-perf-dawson_canyon",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia_perf",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "benchmarks_package": "garnet_benchmarks",
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "release",
        "build.target": "x64",
        "build.variants": ["host_asan"],
        "build_type": "release",
        "dashboard_bots_name": "garnet-x64-perf-dawson_canyon",
        "dashboard_masters_name": "fuchsia.try",
        "device_type": "Intel NUC Kit NUC7i5DNHE",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "pave": False,
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "garnet",
        "target": "x64",
        "test_timeout_secs": 1200,
        "tryjob": True,
        "variants": ["host_asan"],
    },
    service_account=fuchsia_infra_account("garnet-try-builder"),
)
luci.builder(
    name="garnet-x64-perfcompare-dawson_canyon",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia_perfcompare",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "benchmarks_package": "garnet_benchmarks",
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "release",
        "build.target": "x64",
        "build.variants": ["host_asan"],
        "build_type": "release",
        "device_type": "Intel NUC Kit NUC7i5DNHE",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "garnet",
        "target": "x64",
        "test_timeout_secs": 1200,
        "tryjob": True,
        "variants": ["host_asan"],
    },
    service_account=fuchsia_infra_account("garnet-try-builder"),
)
luci.builder(
    name="go-arm64-linux",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="go_toolchain",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.manifest": "third_party/go",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "platform": "linux-arm64",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "tryjob": True,
    },
    service_account=fuchsia_infra_account("tools-try-builder"),
)
luci.builder(
    name="go-x64-linux",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="go_toolchain",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.manifest": "third_party/go",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "platform": "linux-amd64",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "tryjob": True,
    },
    service_account=fuchsia_infra_account("tools-try-builder"),
)
luci.builder(
    name="go-x64-mac",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "os": "Mac",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="go_toolchain",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "checkout.manifest": "third_party/go",
        "checkout.project": "integration",
        "checkout.remote": "https://fuchsia.googlesource.com/integration",
        "platform": "mac-amd64",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "tryjob": True,
    },
    service_account=fuchsia_infra_account("tools-try-builder"),
)
luci.builder(
    name="infra",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="infra",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "manifest": "manifest",
        "project": "infra/infra",
        "remote": "https://fuchsia.googlesource.com/infra/infra",
        "tryjob": True,
    },
    service_account=fuchsia_infra_account("infra-try-builder"),
)
luci.builder(
    name="jiri",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="jiri",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "manifest": "manifest",
        "project": "jiri",
        "remote": "https://fuchsia.googlesource.com/jiri",
        "tryjob": True,
    },
    service_account=fuchsia_infra_account("tools-try-builder"),
)
luci.builder(
    name="peridot-arm64-perf-vim2",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia_perf",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "benchmarks_package": "fuchsia_benchmarks",
        "board": "boards/arm64.gni",
        "build.board": "boards/arm64.gni",
        "build.build_type": "release",
        "build.target": "arm64",
        "build.variants": ["host_asan"],
        "build_type": "release",
        "dashboard_bots_name": "peridot-arm64-perf-vim2",
        "dashboard_masters_name": "fuchsia.try",
        "device_type": "Khadas Vim2 Max",
        "environment_label": "vim2",
        "environment_tags": ["vim2"],
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "peridot",
        "target": "arm64",
        "test_timeout_secs": 1200,
        "tryjob": True,
        "variants": ["host_asan"],
    },
    service_account=fuchsia_infra_account("peridot-try-builder"),
)
luci.builder(
    name="peridot-x64-perf-dawson_canyon",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia_perf",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "benchmarks_package": "fuchsia_benchmarks",
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "release",
        "build.target": "x64",
        "build.variants": ["host_asan"],
        "build_type": "release",
        "dashboard_bots_name": "peridot-x64-perf-dawson_canyon",
        "dashboard_masters_name": "fuchsia.try",
        "device_type": "Intel NUC Kit NUC7i5DNHE",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:core"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "peridot",
        "target": "x64",
        "test_timeout_secs": 1200,
        "tryjob": True,
        "variants": ["host_asan"],
    },
    service_account=fuchsia_infra_account("peridot-try-builder"),
)
luci.builder(
    name="recipes",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="recipes",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "manifest": "manifest/minimal",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/infra/recipes",
        "tryjob": True,
    },
    service_account=fuchsia_infra_account("infra-try-builder"),
)
luci.builder(
    name="sdk-core-linux",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="sdk",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "cipd_root": "fuchsia",
        "embedded_images": True,
        "gcs_bucket": "fuchsia",
        "manifest": "flower",
        "ninja_targets": [
            "sdk/archive/core.tar.gz",
            "sdk/archive/fuchsia_dart.tar.gz",
            "sdk/archive/modular_testing.tar.gz"
        ],
        "packages": ["//topaz/packages/sdk:topaz"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "sdk_name": "core",
        "tryjob": True,
        "use_old_names": False,
    },
    service_account=fuchsia_infra_account("infra-try-builder"),
)
luci.builder(
    name="sdk-core-mac",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "120": "mac_model:VMware7,1",
        "os": "Mac",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="sdk",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "cipd_root": "fuchsia",
        "embedded_images": True,
        "gcs_bucket": "fuchsia",
        "manifest": "flower",
        "ninja_targets": [
            "sdk/archive/core.tar.gz",
            "sdk/archive/fuchsia_dart.tar.gz",
            "sdk/archive/modular_testing.tar.gz"
        ],
        "packages": ["//topaz/packages/sdk:topaz"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "sdk_name": "core",
        "tryjob": True,
        "use_old_names": False,
    },
    service_account=fuchsia_infra_account("infra-try-builder"),
)
luci.builder(
    name="sdk-core-subbuild-arm64-linux",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="sdk_subbuild",
                          ),
    execution_timeout=90 * time.minute,
    priority=20,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "cipd_root": "fuchsia",
        "embedded_images": True,
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "ninja_targets": [
            "sdk/archive/core.tar.gz",
            "sdk/archive/fuchsia_dart.tar.gz",
            "sdk/archive/modular_testing.tar.gz"
        ],
        "packages": ["//topaz/packages/sdk:topaz"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "sdk_name": "core",
        "target": "arm64",
        "tryjob": True,
        "use_old_names": False,
    },
    service_account=fuchsia_infra_account("infra-try-builder"),
)
luci.builder(
    name="sdk-core-subbuild-arm64-mac",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "120": "mac_model:VMware7,1",
        "os": "Mac",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="sdk_subbuild",
                          ),
    execution_timeout=90 * time.minute,
    priority=20,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "cipd_root": "fuchsia",
        "embedded_images": True,
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "ninja_targets": [
            "sdk/archive/core.tar.gz",
            "sdk/archive/fuchsia_dart.tar.gz",
            "sdk/archive/modular_testing.tar.gz"
        ],
        "packages": ["//topaz/packages/sdk:topaz"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "sdk_name": "core",
        "target": "arm64",
        "tryjob": True,
        "use_old_names": False,
    },
    service_account=fuchsia_infra_account("infra-try-builder"),
)
luci.builder(
    name="sdk-core-subbuild-x64-linux",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="sdk_subbuild",
                          ),
    execution_timeout=90 * time.minute,
    priority=20,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "cipd_root": "fuchsia",
        "embedded_images": True,
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "ninja_targets": [
            "sdk/archive/core.tar.gz",
            "sdk/archive/fuchsia_dart.tar.gz",
            "sdk/archive/modular_testing.tar.gz"
        ],
        "packages": ["//topaz/packages/sdk:topaz"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "sdk_name": "core",
        "target": "x64",
        "tryjob": True,
        "use_old_names": False,
    },
    service_account=fuchsia_infra_account("infra-try-builder"),
)
luci.builder(
    name="sdk-core-subbuild-x64-mac",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "120": "mac_model:VMware7,1",
        "os": "Mac",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="sdk_subbuild",
                          ),
    execution_timeout=90 * time.minute,
    priority=20,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "cipd_root": "fuchsia",
        "embedded_images": True,
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "ninja_targets": [
            "sdk/archive/core.tar.gz",
            "sdk/archive/fuchsia_dart.tar.gz",
            "sdk/archive/modular_testing.tar.gz"
        ],
        "packages": ["//topaz/packages/sdk:topaz"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "sdk_name": "core",
        "target": "x64",
        "tryjob": True,
        "use_old_names": False,
    },
    service_account=fuchsia_infra_account("infra-try-builder"),
)
luci.builder(
    name="sdk-images-arm64",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="sdk_subbuild",
                          ),
    execution_timeout=90 * time.minute,
    priority=20,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "cipd_root": "fuchsia",
        "embedded_images": True,
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "ninja_targets": [
            "sdk/archive/core.tar.gz",
            "sdk/archive/fuchsia_dart.tar.gz",
            "sdk/archive/modular_testing.tar.gz"
        ],
        "packages": ["//topaz/packages/sdk:topaz"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "sdk_name": "core",
        "target": "arm64",
        "tryjob": True,
        "use_old_names": False,
    },
    service_account=fuchsia_infra_account("infra-try-builder"),
)
luci.builder(
    name="sdk-images-x64",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="sdk_subbuild",
                          ),
    execution_timeout=90 * time.minute,
    priority=20,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "cipd_root": "fuchsia",
        "embedded_images": True,
        "gcs_bucket": "fuchsia-build",
        "manifest": "flower",
        "ninja_targets": [
            "sdk/archive/core.tar.gz",
            "sdk/archive/fuchsia_dart.tar.gz",
            "sdk/archive/modular_testing.tar.gz"
        ],
        "packages": ["//topaz/packages/sdk:topaz"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "sdk_name": "core",
        "target": "x64",
        "tryjob": True,
        "use_old_names": False,
    },
    service_account=fuchsia_infra_account("infra-try-builder"),
)
luci.builder(
    name="terminal-x64-release",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "boards/x64.gni",
        "build.board": "boards/x64.gni",
        "build.build_type": "release",
        "build.packages": ["//bundles/buildbot:terminal"],
        "build.product": "products/terminal.gni",
        "build.run_tests": True,
        "build.target": "x64",
        "build.variants": ["host_asan"],
        "build_type": "release",
        "checkout.manifest": "flower",
        "checkout.repo": "fuchsia",
        "manifest": "flower",
        "packages": ["//bundles/buildbot:terminal"],
        "product": "products/terminal.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "fuchsia",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "tryjob": True,
        "variants": ["host_asan"],
    },
    service_account=fuchsia_infra_account("fuchsia-try-builder"),
)
luci.builder(
    name="tools",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="tools",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "manifest": "manifest",
        "packages": [
            "fuchsia.googlesource.com/tools/cmd/bloatalyzer",
            "fuchsia.googlesource.com/tools/cmd/botanist",
            "fuchsia.googlesource.com/tools/cmd/covargs",
            "fuchsia.googlesource.com/tools/cmd/dump_breakpad_symbols",
            "fuchsia.googlesource.com/tools/cmd/gndoc",
            "fuchsia.googlesource.com/tools/cmd/health_checker",
            "fuchsia.googlesource.com/tools/cmd/ninjatrace",
            "fuchsia.googlesource.com/tools/cmd/symbolize",
            "fuchsia.googlesource.com/tools/cmd/testrunner",
            "fuchsia.googlesource.com/tools/cmd/testsharder"
        ],
        "project": "tools",
        "remote": "https://fuchsia.googlesource.com/tools",
        "tryjob": True,
    },
    service_account=fuchsia_infra_account("tools-try-builder"),
)
luci.builder(
    name="topaz-arm64-asan",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "topaz/boards/arm64.gni",
        "build.build_type": "debug",
        "build.run_tests": True,
        "build.target": "arm64",
        "build.variants": ["asan",
                           "host_asan"],
        "build_type": "debug",
        "manifest": "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "run_tests": True,
        "target": "arm64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "tryjob": True,
        "variants": ["asan",
                     "host_asan"],
    },
    service_account=fuchsia_infra_account("topaz-try-builder"),
)
luci.builder(
    name="topaz-arm64-debug",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "topaz/boards/arm64.gni",
        "build.build_type": "debug",
        "build.run_tests": True,
        "build.target": "arm64",
        "build_type": "debug",
        "manifest": "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "run_tests": True,
        "target": "arm64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "tryjob": True,
    },
    service_account=fuchsia_infra_account("topaz-try-builder"),
)
luci.builder(
    name="topaz-arm64-debug-build_default",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "topaz/boards/arm64.gni",
        "build.build_type": "debug",
        "build.target": "arm64",
        "build_type": "debug",
        "manifest": "flower",
        "ninja_targets": [":default"],
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "target": "arm64",
        "tryjob": True,
    },
    service_account=fuchsia_infra_account("topaz-try-builder"),
)
luci.builder(
    name="topaz-arm64-debug-mac-build_default",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "os": "Mac",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "topaz/boards/arm64.gni",
        "build.build_type": "debug",
        "build.target": "arm64",
        "build_type": "debug",
        "manifest": "flower",
        "ninja_targets": [":default"],
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "target": "arm64",
        "tryjob": True,
    },
    service_account=fuchsia_infra_account("topaz-try-builder"),
)
luci.builder(
    name="topaz-arm64-debug-vim2",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "topaz/boards/arm64.gni",
        "build.build_type": "debug",
        "build.run_tests": True,
        "build.target": "arm64",
        "build_type": "debug",
        "device_type": "Khadas Vim2 Max",
        "environment_label": "vim2",
        "environment_tags": ["vim2"],
        "manifest": "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "run_tests": True,
        "target": "arm64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "tryjob": True,
    },
    service_account=fuchsia_infra_account("topaz-try-builder"),
)
luci.builder(
    name="topaz-arm64-fuzz_asan",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board":
            "topaz/boards/arm64.gni",
        "build.build_type":
            "debug",
        "build.target":
            "arm64",
        "build_type":
            "debug",
        "manifest":
            "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product":
            "products/core.gni",
        "project":
            "integration",
        "remote":
            "https://fuchsia.googlesource.com/integration",
        "repo":
            "topaz",
        "target":
            "arm64",
        "tryjob":
            True,
        "variants": [
            "{variant=\"asan-fuzzer\" target_type=[\"fuzzed_executable\"]}"
        ],
    },
    service_account=fuchsia_infra_account("topaz-try-builder"),
)
luci.builder(
    name="topaz-arm64-fuzz_ubsan",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board":
            "topaz/boards/arm64.gni",
        "build.build_type":
            "debug",
        "build.target":
            "arm64",
        "build_type":
            "debug",
        "manifest":
            "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product":
            "products/core.gni",
        "project":
            "integration",
        "remote":
            "https://fuchsia.googlesource.com/integration",
        "repo":
            "topaz",
        "target":
            "arm64",
        "tryjob":
            True,
        "variants": [
            "{variant=\"ubsan-fuzzer\" target_type=[\"fuzzed_executable\"]}"
        ],
    },
    service_account=fuchsia_infra_account("topaz-try-builder"),
)
luci.builder(
    name="topaz-arm64-perf-vim2",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia_perf",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "benchmarks_package": "topaz_benchmarks",
        "board": "topaz/boards/arm64.gni",
        "build.build_type": "release",
        "build.target": "arm64",
        "build_type": "release",
        "dashboard_bots_name": "topaz-arm64-perf-vim2",
        "dashboard_masters_name": "fuchsia.try",
        "device_type": "Khadas Vim2 Max",
        "environment_label": "vim2",
        "environment_tags": ["vim2"],
        "manifest": "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "target": "arm64",
        "test_timeout_secs": 1200,
        "tryjob": True,
    },
    service_account=fuchsia_infra_account("topaz-try-builder"),
)
luci.builder(
    name="topaz-arm64-release",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "topaz/boards/arm64.gni",
        "build.build_type": "release",
        "build.run_tests": True,
        "build.target": "arm64",
        "build_type": "release",
        "manifest": "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "run_tests": True,
        "target": "arm64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "tryjob": True,
    },
    service_account=fuchsia_infra_account("topaz-try-builder"),
)
luci.builder(
    name="topaz-host-mac",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "os": "Mac",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$infra/goma": {
            "local_output_cache": True,
        },
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.build_type": "release",
        "build.exclude_images": True,
        "build.run_tests": True,
        "build.target": "x64",
        "build_type": "release",
        "environment_tags": ["mac"],
        "exclude_images": True,
        "manifest": "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test_in_shards": True,
        "tryjob": True,
    },
    service_account=fuchsia_infra_account("topaz-try-builder"),
)
luci.builder(
    name="topaz-licenses",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="licenses",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.run_tests": True,
        "manifest": "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "run_tests": True,
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "tryjob": True,
    },
    service_account=fuchsia_infra_account("topaz-try-builder"),
)
luci.builder(
    name="topaz-x64-asan",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "topaz/boards/x64.gni",
        "build.build_type": "debug",
        "build.run_tests": True,
        "build.target": "x64",
        "build.variants": ["asan",
                           "host_asan"],
        "build_type": "debug",
        "manifest": "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "tryjob": True,
        "variants": ["asan",
                     "host_asan"],
    },
    service_account=fuchsia_infra_account("topaz-try-builder"),
)
luci.builder(
    name="topaz-x64-debug",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "topaz/boards/x64.gni",
        "build.build_type": "debug",
        "build.run_tests": True,
        "build.target": "x64",
        "build_type": "debug",
        "manifest": "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "tryjob": True,
    },
    service_account=fuchsia_infra_account("topaz-try-builder"),
)
luci.builder(
    name="topaz-x64-debug-build_default",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "topaz/boards/x64.gni",
        "build.build_type": "debug",
        "build.target": "x64",
        "build_type": "debug",
        "manifest": "flower",
        "ninja_targets": [":default"],
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "target": "x64",
        "tryjob": True,
    },
    service_account=fuchsia_infra_account("topaz-try-builder"),
)
luci.builder(
    name="topaz-x64-debug-mac-build_default",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "os": "Mac",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "topaz/boards/x64.gni",
        "build.build_type": "debug",
        "build.target": "x64",
        "build_type": "debug",
        "manifest": "flower",
        "ninja_targets": [":default"],
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "target": "x64",
        "tryjob": True,
    },
    service_account=fuchsia_infra_account("topaz-try-builder"),
)
luci.builder(
    name="topaz-x64-fuzz_asan",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board":
            "topaz/boards/x64.gni",
        "build.build_type":
            "debug",
        "build.target":
            "x64",
        "build_type":
            "debug",
        "manifest":
            "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product":
            "products/core.gni",
        "project":
            "integration",
        "remote":
            "https://fuchsia.googlesource.com/integration",
        "repo":
            "topaz",
        "target":
            "x64",
        "tryjob":
            True,
        "variants": [
            "{variant=\"asan-fuzzer\" target_type=[\"fuzzed_executable\"]}"
        ],
    },
    service_account=fuchsia_infra_account("topaz-try-builder"),
)
luci.builder(
    name="topaz-x64-fuzz_ubsan",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board":
            "topaz/boards/x64.gni",
        "build.build_type":
            "debug",
        "build.target":
            "x64",
        "build_type":
            "debug",
        "manifest":
            "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product":
            "products/core.gni",
        "project":
            "integration",
        "remote":
            "https://fuchsia.googlesource.com/integration",
        "repo":
            "topaz",
        "target":
            "x64",
        "tryjob":
            True,
        "variants": [
            "{variant=\"ubsan-fuzzer\" target_type=[\"fuzzed_executable\"]}"
        ],
    },
    service_account=fuchsia_infra_account("topaz-try-builder"),
)
luci.builder(
    name="topaz-x64-perf-dawson_canyon",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia_perf",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "benchmarks_package": "topaz_benchmarks",
        "board": "topaz/boards/x64.gni",
        "build.build_type": "release",
        "build.target": "x64",
        "build_type": "release",
        "dashboard_bots_name": "topaz-x64-perf-dawson_canyon",
        "dashboard_masters_name": "fuchsia.try",
        "device_type": "Intel NUC Kit NUC7i5DNHE",
        "manifest": "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "target": "x64",
        "test_timeout_secs": 1200,
        "tryjob": True,
    },
    service_account=fuchsia_infra_account("topaz-try-builder"),
)
luci.builder(
    name="topaz-x64-release",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="fuchsia",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "board": "topaz/boards/x64.gni",
        "build.build_type": "release",
        "build.run_tests": True,
        "build.target": "x64",
        "build_type": "release",
        "manifest": "flower",
        "packages": ["//topaz/bundles:buildbot"],
        "product": "products/core.gni",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "repo": "topaz",
        "run_tests": True,
        "target": "x64",
        "test.test_in_shards": True,
        "test.timeout_secs": 1800,
        "test_in_shards": True,
        "test_timeout_secs": 1800,
        "tryjob": True,
    },
    service_account=fuchsia_infra_account("topaz-try-builder"),
)
luci.builder(
    name="zircon-arm64-asan-qemu_kvm",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "arm64",
        "tryjob": True,
        "variants": ["host_asan",
                     "asan"],
    },
    service_account=fuchsia_infra_account("zircon-try-builder"),
)
luci.builder(
    name="zircon-arm64-clang-enable_lock_dep",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "gn_args": ["enable_lock_dep=true"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "arm64",
        "tryjob": True,
        "variants": ["host_asan",
                     "clang"],
    },
    service_account=fuchsia_infra_account("zircon-try-builder"),
)
luci.builder(
    name="zircon-arm64-clang-large_tests-qemu_kvm",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "runtests_args": "-s -m -L",
        "target": "arm64",
        "tryjob": True,
        "variants": ["host_asan",
                     "clang"],
    },
    service_account=fuchsia_infra_account("zircon-try-builder"),
)
luci.builder(
    name="zircon-arm64-clang-no_opt-build_only",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "gn_args": ["opt_level=-1"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "arm64",
        "tryjob": True,
        "variants": ["host_asan",
                     "clang"],
    },
    service_account=fuchsia_infra_account("zircon-try-builder"),
)
luci.builder(
    name="zircon-arm64-clang-no_user_linker_gc-build_only",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "gn_args": ["opt_level=0"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "arm64",
        "tryjob": True,
        "variants": ["host_asan",
                     "clang"],
    },
    service_account=fuchsia_infra_account("zircon-try-builder"),
)
luci.builder(
    name="zircon-arm64-clang-qemu",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "arm64",
        "tryjob": True,
        "use_kvm": False,
        "variants": ["host_asan",
                     "clang"],
    },
    service_account=fuchsia_infra_account("zircon-try-builder"),
)
luci.builder(
    name="zircon-arm64-clang-qemu_kvm",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "arm64",
        "tryjob": True,
        "variants": ["host_asan",
                     "clang"],
    },
    service_account=fuchsia_infra_account("zircon-try-builder"),
)
luci.builder(
    name="zircon-arm64-clang-release-build_only",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "gn_args": ["assert_level=0"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "arm64",
        "tryjob": True,
        "variants": ["host_asan",
                     "clang"],
    },
    service_account=fuchsia_infra_account("zircon-try-builder"),
)
luci.builder(
    name="zircon-arm64-clang-vim2",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "device_type": "Khadas Vim2 Max",
        "environment_label": "vim2",
        "environment_tags": ["vim2"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "arm64",
        "tryjob": True,
        "variants": ["host_asan",
                     "clang"],
    },
    service_account=fuchsia_infra_account("zircon-try-builder"),
)
luci.builder(
    name="zircon-arm64-fuzz_asan",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "arm64",
        "tryjob": True,
        "variants": ["host_asan",
                     "asan"],
    },
    service_account=fuchsia_infra_account("zircon-try-builder"),
)
luci.builder(
    name="zircon-arm64-gcc-large_tests-qemu_kvm",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "runtests_args": "-s -m -L",
        "target": "arm64",
        "tryjob": True,
        "variants": ["host_asan",
                     "gcc"],
    },
    service_account=fuchsia_infra_account("zircon-try-builder"),
)
luci.builder(
    name="zircon-arm64-gcc-no_opt-build_only",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "gn_args": ["opt_level=-1"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "arm64",
        "tryjob": True,
        "variants": ["host_asan",
                     "gcc"],
    },
    service_account=fuchsia_infra_account("zircon-try-builder"),
)
luci.builder(
    name="zircon-arm64-gcc-no_user_linker_gc-build_only",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "gn_args": ["opt_level=0"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "arm64",
        "tryjob": True,
        "variants": ["host_asan",
                     "gcc"],
    },
    service_account=fuchsia_infra_account("zircon-try-builder"),
)
luci.builder(
    name="zircon-arm64-gcc-qemu",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "arm64",
        "tryjob": True,
        "use_kvm": False,
        "variants": ["host_asan",
                     "gcc"],
    },
    service_account=fuchsia_infra_account("zircon-try-builder"),
)
luci.builder(
    name="zircon-arm64-gcc-qemu_kvm",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "arm64",
        "tryjob": True,
        "variants": ["host_asan",
                     "gcc"],
    },
    service_account=fuchsia_infra_account("zircon-try-builder"),
)
luci.builder(
    name="zircon-arm64-gcc-release-build_only",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "arm64",
        "gn_args": ["assert_level=0"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "arm64",
        "tryjob": True,
        "variants": ["host_asan",
                     "gcc"],
    },
    service_account=fuchsia_infra_account("zircon-try-builder"),
)
luci.builder(
    name="zircon-host-linux",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_host_tests": True,
        "run_tests": False,
        "target": "x64",
        "tryjob": True,
        "variants": ["host_asan",
                     "gcc"],
    },
    service_account=fuchsia_infra_account("zircon-try-builder"),
)
luci.builder(
    name="zircon-host-mac",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "mac_model": "Macmini7,1",
        "os": "Mac",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_host_tests": True,
        "run_tests": False,
        "target": "x64",
        "tryjob": True,
        "variants": ["gcc"],
    },
    service_account=fuchsia_infra_account("zircon-try-builder"),
)
luci.builder(
    name="zircon-x64-asan-qemu_kvm",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "x64",
        "tryjob": True,
        "variants": ["host_asan",
                     "asan"],
    },
    service_account=fuchsia_infra_account("zircon-try-builder"),
)
luci.builder(
    name="zircon-x64-clang-dawson_canyon",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "device_type": "Intel NUC Kit NUC7i5DNHE",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "x64",
        "tryjob": True,
        "variants": ["host_asan",
                     "clang"],
    },
    service_account=fuchsia_infra_account("zircon-try-builder"),
)
luci.builder(
    name="zircon-x64-clang-enable_lock_dep",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "gn_args": ["enable_lock_dep=true"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "x64",
        "tryjob": True,
        "variants": ["host_asan",
                     "clang"],
    },
    service_account=fuchsia_infra_account("zircon-try-builder"),
)
luci.builder(
    name="zircon-x64-clang-large_tests-qemu_kvm",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "runtests_args": "-s -m -L",
        "target": "x64",
        "tryjob": True,
        "variants": ["host_asan",
                     "clang"],
    },
    service_account=fuchsia_infra_account("zircon-try-builder"),
)
luci.builder(
    name="zircon-x64-clang-no_opt-build_only",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "gn_args": ["opt_level=-1"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "x64",
        "tryjob": True,
        "variants": ["host_asan",
                     "clang"],
    },
    service_account=fuchsia_infra_account("zircon-try-builder"),
)
luci.builder(
    name="zircon-x64-clang-no_user_linker_gc-build_only",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "gn_args": ["opt_level=0"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "x64",
        "tryjob": True,
        "variants": ["host_asan",
                     "clang"],
    },
    service_account=fuchsia_infra_account("zircon-try-builder"),
)
luci.builder(
    name="zircon-x64-clang-qemu_kvm",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "x64",
        "tryjob": True,
        "variants": ["host_asan",
                     "clang"],
    },
    service_account=fuchsia_infra_account("zircon-try-builder"),
)
luci.builder(
    name="zircon-x64-clang-release-build_only",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "gn_args": ["assert_level=0"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "x64",
        "tryjob": True,
        "variants": ["host_asan",
                     "clang"],
    },
    service_account=fuchsia_infra_account("zircon-try-builder"),
)
luci.builder(
    name="zircon-x64-fuzz_asan",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "x64",
        "tryjob": True,
        "variants": ["host_asan",
                     "asan"],
    },
    service_account=fuchsia_infra_account("zircon-try-builder"),
)
luci.builder(
    name="zircon-x64-gcc-large_tests-qemu_kvm",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "runtests_args": "-s -m -L",
        "target": "x64",
        "tryjob": True,
        "variants": ["host_asan",
                     "gcc"],
    },
    service_account=fuchsia_infra_account("zircon-try-builder"),
)
luci.builder(
    name="zircon-x64-gcc-no_opt-build_only",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "gn_args": ["opt_level=-1"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "x64",
        "tryjob": True,
        "variants": ["host_asan",
                     "gcc"],
    },
    service_account=fuchsia_infra_account("zircon-try-builder"),
)
luci.builder(
    name="zircon-x64-gcc-no_user_linker_gc-build_only",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "gn_args": ["opt_level=0"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "x64",
        "tryjob": True,
        "variants": ["host_asan",
                     "gcc"],
    },
    service_account=fuchsia_infra_account("zircon-try-builder"),
)
luci.builder(
    name="zircon-x64-gcc-qemu_kvm",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": True,
        "target": "x64",
        "tryjob": True,
        "variants": ["host_asan",
                     "gcc"],
    },
    service_account=fuchsia_infra_account("zircon-try-builder"),
)
luci.builder(
    name="zircon-x64-gcc-release-build_only",
    bucket="try",
    caches=[
        swarming.cache(
            "go",
            name="go",
        ),
    ],
    dimensions={
        "cores": "16",
        "cpu": "x86",
        "os": "Linux",
        "pool": "luci.fuchsia.try",
    },
    executable=luci.recipe(name="zircon",
                          ),
    execution_timeout=90 * time.minute,
    properties={
        "$recipe_engine/isolated": {
            "server": "https://isolateserver.appspot.com",
        },
        "$recipe_engine/swarming": {
            "server": "https://chromium-swarm.appspot.com",
        },
        "build.target": "x64",
        "gn_args": ["assert_level=0"],
        "manifest": "stem",
        "project": "integration",
        "remote": "https://fuchsia.googlesource.com/integration",
        "run_tests": False,
        "target": "x64",
        "tryjob": True,
        "variants": ["host_asan",
                     "gcc"],
    },
    service_account=fuchsia_infra_account("zircon-try-builder"),
)

luci.gitiles_poller(
    name="aemu-gitiles-trigger",
    bucket="prod",
    repo="https://android.googlesource.com/platform/external/qemu",
    refs=["refs/heads/emu-master-dev"],
    triggers=[
        "ci/aemu-linux-x64",
        "ci/aemu-mac-x64",
        "prod/aemu-linux-x64",
        "prod/aemu-mac-x64"
    ])
luci.gitiles_poller(name="fuchsia-third_party-bloaty-gitiles-trigger",
                    bucket="ci",
                    repo="https://fuchsia.googlesource.com/third_party/bloaty",
                    triggers=[
                        "ci/bloaty-arm64-linux",
                        "ci/bloaty-x64-linux",
                        "ci/bloaty-x64-mac"
                    ])
luci.gitiles_poller(name="chromium-breakpad-breakpad-gitiles-trigger",
                    bucket="ci",
                    repo="https://chromium.googlesource.com/breakpad/breakpad",
                    triggers=["ci/breakpad-x64-linux"])
luci.gitiles_poller(name="fuchsia-cobalt-gitiles-trigger",
                    bucket="ci",
                    repo="https://fuchsia.googlesource.com/cobalt",
                    triggers=["ci/cobalt-x64-linux"])
luci.gitiles_poller(name="fuchsia-third_party-edk2-gitiles-trigger",
                    bucket="ci",
                    repo="https://fuchsia.googlesource.com/third_party/edk2",
                    triggers=["ci/ovmf-x64"])
luci.gitiles_poller(name="firebase-docs-trigger",
                    bucket="ci",
                    repo="https://fuchsia.googlesource.com/topaz",
                    schedule="with 12h interval",
                    triggers=["ci/firebase-docs"])
luci.gitiles_poller(name="dart-sdk-gitiles-trigger",
                    bucket="ci",
                    repo="https://dart.googlesource.com/sdk",
                    triggers=["ci/dart-x64-linux",
                              "ci/dart-x64-mac"])
luci.gitiles_poller(name="fuchsia-third_party-ffmpeg-gitiles-trigger",
                    bucket="ci",
                    repo="https://fuchsia.googlesource.com/third_party/ffmpeg",
                    triggers=["ci/ffmpeg"])
luci.gitiles_poller(name="gnu-binutils-gdb-gitiles-trigger",
                    bucket="ci",
                    path_regexps=[".*"],
                    path_regexps_exclude=["bfd/version\.h"],
                    repo="https://gnu.googlesource.com/binutils-gdb",
                    refs=["refs/tags/binutils-2_32"],
                    triggers=["ci/gcc-x64-linux",
                              "ci/gcc-x64-mac"])
luci.gitiles_poller(name="gnu-gcc-gitiles-trigger",
                    bucket="ci",
                    path_regexps=[".*"],
                    path_regexps_exclude=["gcc/DATESTAMP"],
                    repo="https://gnu.googlesource.com/gcc",
                    refs=["refs/tags/gcc-9_1_0-release"],
                    triggers=["ci/gcc-x64-linux",
                              "ci/gcc-x64-mac"])
luci.gitiles_poller(
    name="fuchsia-third_party-go-gitiles-trigger",
    bucket="ci",
    repo="https://fuchsia.googlesource.com/third_party/go",
    triggers=["ci/go-arm64-linux",
              "ci/go-x64-linux",
              "ci/go-x64-mac"])
luci.gitiles_poller(name="fuchsia-infra-infra-gititles-trigger",
                    bucket="ci",
                    repo="https://fuchsia.googlesource.com/infra/infra",
                    triggers=["ci/infra"])
luci.gitiles_poller(name="host-tools-gitiles-trigger",
                    bucket="global.ci",
                    repo="https://fuchsia.googlesource.com/integration",
                    triggers=[
                        "global.ci/host_prebuilts-x64-linux",
                        "global.ci/host_prebuilts-x64-mac"
                    ])
luci.gitiles_poller(
    name="fuchsia-integration-gitiles-trigger",
    bucket="global.ci",
    repo="https://fuchsia.googlesource.com/integration",
    triggers=[
        "global.ci/fuchsia-arm64-debug",
        "global.ci/fuchsia-arm64-release",
        "global.ci/fuchsia-host-mac",
        "global.ci/fuchsia-x64-debug",
        "global.ci/fuchsia-x64-release",
        "global.ci/garnet-x64-perf-dawson_canyon",
        "global.ci/peridot-x64-perf-dawson_canyon",
        "global.ci/sdk-core-linux",
        "global.ci/sdk-core-mac",
        "global.ci/terminal-x64-release",
        "global.ci/topaz-arm64-debug",
        "global.ci/topaz-arm64-release",
        "global.ci/topaz-host-mac",
        "global.ci/topaz-licenses",
        "global.ci/topaz-x64-debug",
        "global.ci/topaz-x64-perf-dawson_canyon",
        "global.ci/topaz-x64-release",
        "global.ci/zircon-arm64-asan-qemu_kvm",
        "global.ci/zircon-arm64-clang-no_opt-build_only",
        "global.ci/zircon-arm64-clang-no_user_linker_gc-build_only",
        "global.ci/zircon-arm64-clang-qemu",
        "global.ci/zircon-arm64-clang-qemu_kvm",
        "global.ci/zircon-arm64-clang-enable_lock_dep",
        "global.ci/zircon-arm64-clang-release-build_only",
        "global.ci/zircon-arm64-gcc-no_opt-build_only",
        "global.ci/zircon-arm64-gcc-no_user_linker_gc-build_only",
        "global.ci/zircon-arm64-gcc-qemu",
        "global.ci/zircon-arm64-gcc-qemu_kvm",
        "global.ci/zircon-arm64-gcc-release-build_only",
        "global.ci/zircon-host-linux",
        "global.ci/zircon-host-mac",
        "global.ci/zircon-x64-asan-qemu_kvm",
        "global.ci/zircon-x64-clang-dawson_canyon",
        "global.ci/zircon-x64-clang-no_opt-build_only",
        "global.ci/zircon-x64-clang-no_user_linker_gc-build_only",
        "global.ci/zircon-x64-clang-qemu_kvm",
        "global.ci/zircon-x64-clang-enable_lock_dep",
        "global.ci/zircon-x64-clang-release-build_only",
        "global.ci/zircon-x64-gcc-no_opt-build_only",
        "global.ci/zircon-x64-gcc-no_user_linker_gc-build_only",
        "global.ci/zircon-x64-gcc-qemu_kvm",
        "global.ci/zircon-x64-gcc-release-build_only"
    ])
luci.gitiles_poller(name="fuchsia-jiri-gitiles-trigger",
                    bucket="ci",
                    repo="https://fuchsia.googlesource.com/jiri",
                    triggers=["ci/jiri"])
luci.gitiles_poller(
    name="fuchsia-third_party-llvm-project-gitiles-trigger",
    bucket="prod",
    repo="https://fuchsia.googlesource.com/third_party/llvm-project",
    triggers=[
        "ci/clang-x64-linux",
        "ci/clang-x64-mac",
        "ci/llvm-fuchsia",
        "ci/llvm-x64-linux",
        "ci/llvm-x64-mac",
        "prod/clang"
    ])
luci.gitiles_poller(
    name="fuchsia-third_party-qemu-gitiles-trigger",
    bucket="ci",
    repo="https://fuchsia.googlesource.com/third_party/qemu",
    triggers=["ci/qemu-arm64-linux",
              "ci/qemu-x64-linux",
              "ci/qemu-x64-mac"])
luci.gitiles_poller(name="fuchsia-third_party-rust-gitiles-trigger",
                    bucket="ci",
                    repo="https://fuchsia.googlesource.com/third_party/rust",
                    triggers=[
                        "ci/rust-x64-linux",
                        "ci/rust-x64-mac",
                        "ci/third-party-rust-licenses"
                    ])
luci.gitiles_poller(name="fuchsia-tools-gitiles-trigger",
                    bucket="prod",
                    repo="https://fuchsia.googlesource.com/tools",
                    triggers=["ci/tools",
                              "prod/tools"])
luci.gitiles_poller(name="fuchsia-topaz-gitiles-trigger",
                    bucket="ci",
                    repo="https://fuchsia.googlesource.com/topaz",
                    triggers=[
                        "ci/topaz-arm64-asan",
                        "ci/topaz-arm64-debug",
                        "ci/topaz-arm64-debug-build_default",
                        "ci/topaz-arm64-debug-mac-build_default",
                        "ci/topaz-arm64-debug-vim2",
                        "ci/topaz-arm64-fuzz_asan",
                        "ci/topaz-arm64-fuzz_ubsan",
                        "ci/topaz-arm64-lto",
                        "ci/topaz-arm64-perf-vim2",
                        "ci/topaz-arm64-profile",
                        "ci/topaz-arm64-profile-vim2",
                        "ci/topaz-arm64-release",
                        "ci/topaz-arm64-thinlto",
                        "ci/topaz-host-mac",
                        "ci/topaz-licenses",
                        "ci/topaz-x64-asan",
                        "ci/topaz-x64-debug",
                        "ci/topaz-x64-debug-build_default",
                        "ci/topaz-x64-debug-mac-build_default",
                        "ci/topaz-x64-fuzz_asan",
                        "ci/topaz-x64-fuzz_ubsan",
                        "ci/topaz-x64-lto",
                        "ci/topaz-x64-perf-dawson_canyon",
                        "ci/topaz-x64-profile",
                        "ci/topaz-x64-release",
                        "ci/topaz-x64-thinlto",
                        "ci/sdk-core-linux",
                        "ci/sdk-core-mac"
                    ])
luci.gitiles_poller(name="fuchsia-docs-trigger",
                    bucket="ci",
                    repo="https://fuchsia.googlesource.com/fuchsia",
                    schedule="with 12h interval",
                    triggers=["ci/fuchsia-docs-roller"])
luci.gitiles_poller(name="fuchsia-fuchsia-gitiles-trigger",
                    bucket="ci",
                    repo="https://fuchsia.googlesource.com/fuchsia",
                    triggers=[
                        "ci/bringup-arm64-asan-qemu_kvm",
                        "ci/bringup-arm64-clang-qemu_kvm",
                        "ci/bringup-arm64-gcc-qemu_kvm",
                        "ci/bringup-x64-asan-qemu_kvm",
                        "ci/bringup-x64-clang-qemu_kvm",
                        "ci/bringup-x64-gcc-qemu_kvm",
                        "ci/cobalt-x64-rel-build-only",
                        "ci/doc-checker",
                        "ci/fuchsia-arm64-asan",
                        "ci/fuchsia-arm64-debug",
                        "ci/fuchsia-arm64-debug-build_default",
                        "ci/fuchsia-arm64-debug-mac-build_default",
                        "ci/fuchsia-arm64-debug-vim2",
                        "ci/fuchsia-arm64-fuzz_asan",
                        "ci/fuchsia-arm64-fuzz_ubsan",
                        "ci/fuchsia-arm64-lto",
                        "ci/fuchsia-arm64-profile",
                        "ci/fuchsia-arm64-profile-vim2",
                        "ci/fuchsia-arm64-release",
                        "ci/fuchsia-arm64-release-qemu_ssh",
                        "ci/fuchsia-arm64-thinlto",
                        "ci/fuchsia-host-mac",
                        "ci/fuchsia-x64-debug-acts-bt1-dawson_canyon",
                        "ci/fuchsia-x64-debug-acts-wifi-dawson_canyon",
                        "ci/fuchsia-x64-acts-bt2-dawson_canyon",
                        "ci/fuchsia-x64-asan",
                        "ci/fuchsia-x64-debug",
                        "ci/fuchsia-x64-debug-build_default",
                        "ci/fuchsia-x64-debug-mac-build_default",
                        "ci/fuchsia-x64-fuzz_asan",
                        "ci/fuchsia-x64-fuzz_ubsan",
                        "ci/fuchsia-x64-lto",
                        "ci/fuchsia-x64-profile",
                        "ci/fuchsia-x64-release",
                        "ci/fuchsia-x64-release-qemu_ssh",
                        "ci/fuchsia-x64-thinlto",
                        "ci/garnet-arm64-perf-vim2",
                        "ci/garnet-x64-perf-dawson_canyon",
                        "ci/ledger_e2e_sync-x64-debug",
                        "ci/peridot-arm64-perf-vim2",
                        "ci/peridot-x64-perf-dawson_canyon",
                        "ci/sdk-garnet-linux",
                        "ci/sdk-garnet-mac",
                        "ci/terminal-x64-release",
                        "ci/toulouse-x64-debug",
                        "ci/toulouse-x64-release",
                        "ci/vulkan_cts-x64-release",
                        "ci/zircon-arm64-asan-qemu_kvm",
                        "ci/zircon-arm64-clang-large_tests-qemu_kvm",
                        "ci/zircon-arm64-clang-no_opt-build_only",
                        "ci/zircon-arm64-clang-no_user_linker_gc-build_only",
                        "ci/zircon-arm64-clang-qemu",
                        "ci/zircon-arm64-clang-qemu_kvm",
                        "ci/zircon-arm64-clang-enable_lock_dep",
                        "ci/zircon-arm64-clang-release-build_only",
                        "ci/zircon-arm64-clang-vim2",
                        "ci/zircon-arm64-fuzz_asan",
                        "ci/zircon-arm64-gcc-large_tests-qemu_kvm",
                        "ci/zircon-arm64-gcc-no_opt-build_only",
                        "ci/zircon-arm64-gcc-no_user_linker_gc-build_only",
                        "ci/zircon-arm64-gcc-qemu",
                        "ci/zircon-arm64-gcc-qemu_kvm",
                        "ci/zircon-arm64-gcc-release-build_only",
                        "ci/zircon-arm64-lto-qemu_kvm",
                        "ci/zircon-arm64-profile-qemu_kvm",
                        "ci/zircon-arm64-profile-vim2",
                        "ci/zircon-arm64-thinlto-qemu_kvm",
                        "ci/zircon-host-linux",
                        "ci/zircon-host-mac",
                        "ci/zircon-x64-asan-qemu_kvm",
                        "ci/zircon-x64-clang-dawson_canyon",
                        "ci/zircon-x64-clang-large_tests-qemu_kvm",
                        "ci/zircon-x64-clang-no_opt-build_only",
                        "ci/zircon-x64-clang-no_user_linker_gc-build_only",
                        "ci/zircon-x64-clang-qemu_kvm",
                        "ci/zircon-x64-clang-enable_lock_dep",
                        "ci/zircon-x64-clang-release-build_only",
                        "ci/zircon-x64-fuzz_asan",
                        "ci/zircon-x64-gcc-large_tests-qemu_kvm",
                        "ci/zircon-x64-gcc-no_opt-build_only",
                        "ci/zircon-x64-gcc-no_user_linker_gc-build_only",
                        "ci/zircon-x64-gcc-qemu_kvm",
                        "ci/zircon-x64-gcc-release-build_only",
                        "ci/zircon-x64-lto-qemu_kvm",
                        "ci/zircon-x64-profile-dawson_canyon",
                        "ci/zircon-x64-profile-qemu_kvm",
                        "ci/zircon-x64-thinlto-qemu_kvm"
                    ])
luci.gitiles_poller(name="experiences-gitiles-trigger",
                    bucket="ci",
                    repo="https://fuchsia.googlesource.com/experiences",
                    triggers=[
                        "ci/fuchsia-arm64-debug",
                        "ci/fuchsia-arm64-release",
                        "ci/fuchsia-host-mac",
                        "ci/fuchsia-x64-debug",
                        "ci/fuchsia-x64-release"
                    ])

luci.console_view(
    name="fuchsia",
    header=CONSOLE_HEADER,
    repo="https://fuchsia.googlesource.com/fuchsia/",
    refs=["refs/heads/master"],
    favicon=
    "https://storage.googleapis.com/fuchsia-infra/console-favicons/zircon.ico",
)
luci.console_view_entry(
    builder="turquoise:global.roller/fuchsia-roller",
    category="roller",
    console_view="fuchsia",
    short_name="gi",
)
luci.console_view_entry(
    builder="ci/bringup-arm64-asan-qemu_kvm",
    category="bringup|arm64",
    console_view="fuchsia",
    short_name="asan",
)
luci.console_view_entry(
    builder="ci/bringup-arm64-clang-qemu_kvm",
    category="bringup|arm64",
    console_view="fuchsia",
    short_name="clg",
)
luci.console_view_entry(
    builder="ci/bringup-arm64-gcc-qemu_kvm",
    category="bringup|arm64",
    console_view="fuchsia",
    short_name="gcc",
)
luci.console_view_entry(
    builder="ci/bringup-x64-asan-qemu_kvm",
    category="bringup|x64",
    console_view="fuchsia",
    short_name="asan",
)
luci.console_view_entry(
    builder="ci/bringup-x64-clang-qemu_kvm",
    category="bringup|x64",
    console_view="fuchsia",
    short_name="clg",
)
luci.console_view_entry(
    builder="ci/bringup-x64-gcc-qemu_kvm",
    category="bringup|x64",
    console_view="fuchsia",
    short_name="gcc",
)
luci.console_view_entry(
    builder="ci/zircon-arm64-clang-qemu_kvm",
    category="zircon|arm64|qemu_kvm",
    console_view="fuchsia",
    short_name="clg",
)
luci.console_view_entry(
    builder="ci/zircon-arm64-gcc-qemu_kvm",
    category="zircon|arm64|qemu_kvm",
    console_view="fuchsia",
    short_name="gcc",
)
luci.console_view_entry(
    builder="ci/zircon-arm64-clang-large_tests-qemu_kvm",
    category="zircon|arm64|qemu_kvm|large_tests",
    console_view="fuchsia",
    short_name="clg",
)
luci.console_view_entry(
    builder="ci/zircon-arm64-asan-qemu_kvm",
    category="zircon|arm64|qemu_kvm",
    console_view="fuchsia",
    short_name="asn",
)
luci.console_view_entry(
    builder="ci/zircon-arm64-gcc-large_tests-qemu_kvm",
    category="zircon|arm64|qemu_kvm|large_tests",
    console_view="fuchsia",
    short_name="gcc",
)
luci.console_view_entry(
    builder="ci/zircon-x64-asan-qemu_kvm",
    category="zircon|x64|qemu_kvm",
    console_view="fuchsia",
    short_name="asn",
)
luci.console_view_entry(
    builder="ci/zircon-x64-clang-qemu_kvm",
    category="zircon|x64|qemu_kvm",
    console_view="fuchsia",
    short_name="clg",
)
luci.console_view_entry(
    builder="ci/zircon-x64-gcc-qemu_kvm",
    category="zircon|x64|qemu_kvm",
    console_view="fuchsia",
    short_name="gcc",
)
luci.console_view_entry(
    builder="ci/zircon-x64-clang-large_tests-qemu_kvm",
    category="zircon|x64|qemu_kvm|large_tests",
    console_view="fuchsia",
    short_name="clg",
)
luci.console_view_entry(
    builder="ci/zircon-x64-gcc-large_tests-qemu_kvm",
    category="zircon|x64|qemu_kvm|large_tests",
    console_view="fuchsia",
    short_name="gcc",
)
luci.console_view_entry(
    builder="ci/zircon-arm64-clang-qemu",
    category="zircon|arm64|qemu",
    console_view="fuchsia",
    short_name="clg",
)
luci.console_view_entry(
    builder="ci/zircon-arm64-gcc-qemu",
    category="zircon|arm64|qemu",
    console_view="fuchsia",
    short_name="gcc",
)
luci.console_view_entry(
    builder="ci/zircon-x64-clang-dawson_canyon",
    category="zircon|x64|dawson_canyon",
    console_view="fuchsia",
    short_name="clg",
)
luci.console_view_entry(
    builder="ci/zircon-arm64-clang-no_opt-build_only",
    category="zircon|arm64|no_opt",
    console_view="fuchsia",
    short_name="clg",
)
luci.console_view_entry(
    builder="ci/zircon-arm64-gcc-no_opt-build_only",
    category="zircon|arm64|no_opt",
    console_view="fuchsia",
    short_name="gcc",
)
luci.console_view_entry(
    builder="ci/zircon-x64-clang-no_opt-build_only",
    category="zircon|x64|no_opt",
    console_view="fuchsia",
    short_name="clg",
)
luci.console_view_entry(
    builder="ci/zircon-x64-gcc-no_opt-build_only",
    category="zircon|x64|no_opt",
    console_view="fuchsia",
    short_name="gcc",
)
luci.console_view_entry(
    builder="ci/zircon-arm64-clang-no_user_linker_gc-build_only",
    category="zircon|arm64|no_user_linker_gc",
    console_view="fuchsia",
    short_name="clg",
)
luci.console_view_entry(
    builder="ci/zircon-arm64-gcc-no_user_linker_gc-build_only",
    category="zircon|arm64|no_user_linker_gc",
    console_view="fuchsia",
    short_name="gcc",
)
luci.console_view_entry(
    builder="ci/zircon-x64-clang-no_user_linker_gc-build_only",
    category="zircon|x64|no_user_linker_gc",
    console_view="fuchsia",
    short_name="clg",
)
luci.console_view_entry(
    builder="ci/zircon-x64-gcc-no_user_linker_gc-build_only",
    category="zircon|x64|no_user_linker_gc",
    console_view="fuchsia",
    short_name="gcc",
)
luci.console_view_entry(
    builder="ci/zircon-arm64-clang-release-build_only",
    category="zircon|arm64|release",
    console_view="fuchsia",
    short_name="clg",
)
luci.console_view_entry(
    builder="ci/zircon-arm64-gcc-release-build_only",
    category="zircon|arm64|release",
    console_view="fuchsia",
    short_name="gcc",
)
luci.console_view_entry(
    builder="ci/zircon-x64-clang-release-build_only",
    category="zircon|x64|release",
    console_view="fuchsia",
    short_name="clg",
)
luci.console_view_entry(
    builder="ci/zircon-x64-gcc-release-build_only",
    category="zircon|x64|release",
    console_view="fuchsia",
    short_name="gcc",
)
luci.console_view_entry(
    builder="ci/zircon-host-linux",
    category="zircon|host",
    console_view="fuchsia",
    short_name="lnx",
)
luci.console_view_entry(
    builder="ci/zircon-host-mac",
    category="zircon|host",
    console_view="fuchsia",
    short_name="mac",
)
luci.console_view_entry(
    builder="ci/fuchsia-arm64-debug",
    category="fuchsia|arm64",
    console_view="fuchsia",
    short_name="dbg",
)
luci.console_view_entry(
    builder="ci/fuchsia-arm64-debug-build_default",
    category="fuchsia|arm64",
    console_view="fuchsia",
    short_name="dflt",
)
luci.console_view_entry(
    builder="ci/fuchsia-arm64-debug-mac-build_default",
    category="fuchsia|arm64",
    console_view="fuchsia",
    short_name="mac-dflt",
)
luci.console_view_entry(
    builder="ci/fuchsia-arm64-release",
    category="fuchsia|arm64",
    console_view="fuchsia",
    short_name="rls",
)
luci.console_view_entry(
    builder="ci/fuchsia-x64-debug",
    category="fuchsia|x64",
    console_view="fuchsia",
    short_name="dbg",
)
luci.console_view_entry(
    builder="ci/fuchsia-x64-debug-build_default",
    category="fuchsia|x64",
    console_view="fuchsia",
    short_name="dflt",
)
luci.console_view_entry(
    builder="ci/fuchsia-x64-debug-mac-build_default",
    category="fuchsia|x64",
    console_view="fuchsia",
    short_name="mac-dflt",
)
luci.console_view_entry(
    builder="ci/fuchsia-x64-release",
    category="fuchsia|x64",
    console_view="fuchsia",
    short_name="rls",
)
luci.console_view_entry(
    builder="ci/terminal-x64-release",
    category="terminal|x64",
    console_view="fuchsia",
    short_name="rls",
)
luci.console_view_entry(
    builder="ci/fuchsia-host-mac",
    category="fuchsia|host",
    console_view="fuchsia",
    short_name="mac",
)
luci.console_view_entry(
    builder="ci/garnet-x64-perf-dawson_canyon",
    category="garnet|x64|dawson_canyon",
    console_view="fuchsia",
    short_name="perf",
)
luci.console_view_entry(
    builder="ci/peridot-x64-perf-dawson_canyon",
    category="peridot|x64|dawson_canyon",
    console_view="fuchsia",
    short_name="perf",
)
luci.console_view_entry(
    builder="ci/fuchsia-docs-roller",
    category="fuchsia|docs",
    console_view="fuchsia",
    short_name="tdr",
)
luci.console_view_entry(
    builder="ci/doc-checker",
    category="docs",
    console_view="fuchsia",
    short_name="chkr",
)
luci.console_view_entry(
    builder="ci/cobalt-x64-rel-build-only",
    category="cobalt|x64",
    console_view="fuchsia",
    short_name="rls",
)

luci.console_view(
    name="experiences",
    header=CONSOLE_HEADER,
    repo="https://fuchsia.googlesource.com/experiences/",
    refs=["refs/heads/master"],
    favicon=
    "https://storage.googleapis.com/fuchsia-infra/console-favicons/zircon.ico",
)
luci.console_view_entry(
    builder="turquoise:global.roller/experiences-roller",
    category="roller",
    console_view="experiences",
    short_name="gi",
)
luci.console_view_entry(
    builder="ci/fuchsia-arm64-debug",
    category="arm64",
    console_view="experiences",
    short_name="dbg",
)
luci.console_view_entry(
    builder="ci/fuchsia-arm64-release",
    category="arm64",
    console_view="experiences",
    short_name="rls",
)
luci.console_view_entry(
    builder="ci/fuchsia-x64-debug",
    category="x64",
    console_view="experiences",
    short_name="dbg",
)
luci.console_view_entry(
    builder="ci/fuchsia-x64-release",
    category="x64",
    console_view="experiences",
    short_name="rls",
)
luci.console_view_entry(
    builder="ci/fuchsia-host-mac",
    category="host",
    console_view="experiences",
    short_name="mac",
)

luci.console_view(
    name="topaz",
    header=CONSOLE_HEADER,
    repo="https://fuchsia.googlesource.com/topaz",
    refs=["refs/heads/master"],
    favicon=
    "https://storage.googleapis.com/fuchsia-infra/console-favicons/topaz.ico",
)
luci.console_view_entry(
    builder="turquoise:global.roller/topaz-roller",
    category="roller",
    console_view="topaz",
    short_name="gi",
)
luci.console_view_entry(
    builder="ci/topaz-arm64-debug",
    category="arm64",
    console_view="topaz",
    short_name="dbg",
)
luci.console_view_entry(
    builder="ci/topaz-arm64-debug-build_default",
    category="arm64",
    console_view="topaz",
    short_name="dflt",
)
luci.console_view_entry(
    builder="ci/topaz-arm64-debug-mac-build_default",
    category="arm64",
    console_view="topaz",
    short_name="mac-dflt",
)
luci.console_view_entry(
    builder="ci/topaz-arm64-release",
    category="arm64",
    console_view="topaz",
    short_name="rls",
)
luci.console_view_entry(
    builder="ci/topaz-x64-debug",
    category="x64",
    console_view="topaz",
    short_name="dbg",
)
luci.console_view_entry(
    builder="ci/topaz-x64-debug-build_default",
    category="x64",
    console_view="topaz",
    short_name="dflt",
)
luci.console_view_entry(
    builder="ci/topaz-x64-debug-mac-build_default",
    category="x64",
    console_view="topaz",
    short_name="mac-dflt",
)
luci.console_view_entry(
    builder="ci/topaz-x64-release",
    category="x64",
    console_view="topaz",
    short_name="rls",
)
luci.console_view_entry(
    builder="ci/topaz-host-mac",
    category="host",
    console_view="topaz",
    short_name="mac",
)
luci.console_view_entry(
    builder="ci/topaz-x64-perf-dawson_canyon",
    category="x64|dawson_canyon",
    console_view="topaz",
    short_name="perf",
)
luci.console_view_entry(
    builder="ci/topaz-licenses",
    category="licenses",
    console_view="topaz",
    short_name="lic",
)
luci.console_view_entry(
    builder="ci/sdk-core-linux",
    category="sdk",
    console_view="topaz",
    short_name="lnx",
)
luci.console_view_entry(
    builder="ci/sdk-core-mac",
    category="sdk",
    console_view="topaz",
    short_name="mac",
)

luci.console_view(
    name="global_ci",
    header=CONSOLE_HEADER,
    repo="https://fuchsia.googlesource.com/integration",
    refs=["refs/heads/master"],
    title="global integration ci",
)
luci.console_view_entry(
    builder="global.ci/fuchsia-arm64-debug",
    category="fuchsia|arm64",
    console_view="global_ci",
    short_name="dbg",
)
luci.console_view_entry(
    builder="global.ci/fuchsia-arm64-release",
    category="fuchsia|arm64",
    console_view="global_ci",
    short_name="rls",
)
luci.console_view_entry(
    builder="global.ci/fuchsia-host-mac",
    category="fuchsia|host",
    console_view="global_ci",
    short_name="mac",
)
luci.console_view_entry(
    builder="global.ci/fuchsia-x64-debug",
    category="fuchsia|x64",
    console_view="global_ci",
    short_name="dbg",
)
luci.console_view_entry(
    builder="global.ci/fuchsia-x64-release",
    category="fuchsia|x64",
    console_view="global_ci",
    short_name="rls",
)
luci.console_view_entry(
    builder="global.ci/garnet-x64-perf-dawson_canyon",
    category="garnet|x64|dawson_canyon",
    console_view="global_ci",
    short_name="perf",
)
luci.console_view_entry(
    builder="global.ci/peridot-x64-perf-dawson_canyon",
    category="peridot|x64|dawson_canyon",
    console_view="global_ci",
    short_name="perf",
)
luci.console_view_entry(
    builder="global.ci/sdk-core-linux",
    category="sdk|topaz",
    console_view="global_ci",
    short_name="lnx",
)
luci.console_view_entry(
    builder="global.ci/sdk-core-mac",
    category="sdk|topaz",
    console_view="global_ci",
    short_name="mac",
)
luci.console_view_entry(
    builder="global.ci/terminal-x64-release",
    category="terminal|x64",
    console_view="global_ci",
    short_name="rls",
)
luci.console_view_entry(
    builder="global.ci/topaz-arm64-debug",
    category="topaz|arm64",
    console_view="global_ci",
    short_name="dbg",
)
luci.console_view_entry(
    builder="global.ci/topaz-arm64-release",
    category="topaz|arm64",
    console_view="global_ci",
    short_name="rls",
)
luci.console_view_entry(
    builder="global.ci/topaz-host-mac",
    category="topaz|host",
    console_view="global_ci",
    short_name="mac",
)
luci.console_view_entry(
    builder="global.ci/topaz-licenses",
    category="topaz|licenses",
    console_view="global_ci",
    short_name="lic",
)
luci.console_view_entry(
    builder="global.ci/topaz-x64-debug",
    category="topaz|x64",
    console_view="global_ci",
    short_name="dbg",
)
luci.console_view_entry(
    builder="global.ci/topaz-x64-perf-dawson_canyon",
    category="topaz|x64|dawson_canyon",
    console_view="global_ci",
    short_name="perf",
)
luci.console_view_entry(
    builder="global.ci/topaz-x64-release",
    category="topaz|x64",
    console_view="global_ci",
    short_name="rls",
)
luci.console_view_entry(
    builder="global.ci/zircon-arm64-asan-qemu_kvm",
    category="zircon|arm64|qemu_kvm",
    console_view="global_ci",
    short_name="asn",
)
luci.console_view_entry(
    builder="global.ci/zircon-arm64-clang-qemu",
    category="zircon|arm64|qemu",
    console_view="global_ci",
    short_name="clg",
)
luci.console_view_entry(
    builder="global.ci/zircon-arm64-clang-qemu_kvm",
    category="zircon|arm64|qemu_kvm",
    console_view="global_ci",
    short_name="clg",
)
luci.console_view_entry(
    builder="global.ci/zircon-arm64-clang-release-build_only",
    category="zircon|arm64|release",
    console_view="global_ci",
    short_name="clg",
)
luci.console_view_entry(
    builder="global.ci/zircon-arm64-clang-no_opt-build_only",
    category="zircon|arm64|no_opt",
    console_view="global_ci",
    short_name="clg",
)
luci.console_view_entry(
    builder="global.ci/zircon-arm64-clang-no_user_linker_gc-build_only",
    category="zircon|arm64|no_user_linker_gc",
    console_view="global_ci",
    short_name="clg",
)
luci.console_view_entry(
    builder="global.ci/zircon-arm64-gcc-qemu",
    category="zircon|arm64|qemu",
    console_view="global_ci",
    short_name="gcc",
)
luci.console_view_entry(
    builder="global.ci/zircon-arm64-gcc-qemu_kvm",
    category="zircon|arm64|qemu_kvm",
    console_view="global_ci",
    short_name="gcc",
)
luci.console_view_entry(
    builder="global.ci/zircon-arm64-gcc-release-build_only",
    category="zircon|arm64|release",
    console_view="global_ci",
    short_name="gcc",
)
luci.console_view_entry(
    builder="global.ci/zircon-arm64-gcc-no_opt-build_only",
    category="zircon|arm64|no_opt",
    console_view="global_ci",
    short_name="gcc",
)
luci.console_view_entry(
    builder="global.ci/zircon-arm64-gcc-no_user_linker_gc-build_only",
    category="zircon|arm64|no_user_linker_gc",
    console_view="global_ci",
    short_name="gcc",
)
luci.console_view_entry(
    builder="global.ci/zircon-host-linux",
    category="zircon|host",
    console_view="global_ci",
    short_name="lnx",
)
luci.console_view_entry(
    builder="global.ci/zircon-host-mac",
    category="zircon|host",
    console_view="global_ci",
    short_name="mac",
)
luci.console_view_entry(
    builder="global.ci/zircon-x64-asan-qemu_kvm",
    category="zircon|x64|qemu_kvm",
    console_view="global_ci",
    short_name="asn",
)
luci.console_view_entry(
    builder="global.ci/zircon-x64-clang-dawson_canyon",
    category="zircon|x64|dawson_canyon",
    console_view="global_ci",
    short_name="clg",
)
luci.console_view_entry(
    builder="global.ci/zircon-x64-clang-qemu_kvm",
    category="zircon|x64|qemu_kvm",
    console_view="global_ci",
    short_name="clg",
)
luci.console_view_entry(
    builder="global.ci/zircon-x64-clang-release-build_only",
    category="zircon|x64|release",
    console_view="global_ci",
    short_name="clg",
)
luci.console_view_entry(
    builder="global.ci/zircon-x64-clang-no_opt-build_only",
    category="zircon|x64|no_opt",
    console_view="global_ci",
    short_name="clg",
)
luci.console_view_entry(
    builder="global.ci/zircon-x64-clang-no_user_linker_gc-build_only",
    category="zircon|x64|no_user_linker_gc",
    console_view="global_ci",
    short_name="clg",
)
luci.console_view_entry(
    builder="global.ci/zircon-x64-gcc-qemu_kvm",
    category="zircon|x64|qemu_kvm",
    console_view="global_ci",
    short_name="gcc",
)
luci.console_view_entry(
    builder="global.ci/zircon-x64-gcc-release-build_only",
    category="zircon|x64|release",
    console_view="global_ci",
    short_name="gcc",
)
luci.console_view_entry(
    builder="global.ci/zircon-x64-gcc-no_opt-build_only",
    category="zircon|x64|no_opt",
    console_view="global_ci",
    short_name="gcc",
)
luci.console_view_entry(
    builder="global.ci/zircon-x64-gcc-no_user_linker_gc-build_only",
    category="zircon|x64|no_user_linker_gc",
    console_view="global_ci",
    short_name="gcc",
)

luci.console_view(
    name="clang",
    header=CONSOLE_HEADER,
    repo="https://fuchsia.googlesource.com/third_party/llvm-project",
    refs=["refs/heads/master"],
    favicon=
    "https://storage.googleapis.com/fuchsia-infra/console-favicons/llvm.ico",
)
luci.console_view_entry(
    builder="ci/clang-x64-linux",
    category="ci|linux",
    console_view="clang",
    short_name="x64",
)
luci.console_view_entry(
    builder="ci/clang-x64-mac",
    category="ci|mac",
    console_view="clang",
    short_name="x64",
)
luci.console_view_entry(
    builder="prod/clang-linux-arm64",
    category="prod|linux",
    console_view="clang",
    short_name="arm64",
)
luci.console_view_entry(
    builder="prod/clang-linux-x64",
    category="prod|linux",
    console_view="clang",
    short_name="x64",
)
luci.console_view_entry(
    builder="prod/clang-mac-x64",
    category="prod|mac",
    console_view="clang",
    short_name="x64",
)

luci.console_view(
    name="fuchsia.clang",
    header=CONSOLE_HEADER,
    repo="https://fuchsia.googlesource.com/fuchsia/",
    refs=["refs/heads/master"],
    favicon=
    "https://storage.googleapis.com/fuchsia-infra/console-favicons/zircon.ico",
)
luci.console_view_entry(
    builder="ci/fuchsia-arm64-debug-clang_ci",
    category="fuchsia|ci|arm64",
    console_view="fuchsia.clang",
    short_name="dbg",
)
luci.console_view_entry(
    builder="ci/fuchsia-arm64-release-clang_ci",
    category="fuchsia|ci|arm64",
    console_view="fuchsia.clang",
    short_name="rls",
)
luci.console_view_entry(
    builder="ci/fuchsia-x64-debug-clang_ci",
    category="fuchsia|ci|x64",
    console_view="fuchsia.clang",
    short_name="dbg",
)
luci.console_view_entry(
    builder="ci/fuchsia-x64-release-clang_ci",
    category="fuchsia|ci|x64",
    console_view="fuchsia.clang",
    short_name="rls",
)
luci.console_view_entry(
    builder="ci/fuchsia-arm64-debug-clang_prod",
    category="fuchsia|prod|arm64",
    console_view="fuchsia.clang",
    short_name="dbg",
)
luci.console_view_entry(
    builder="ci/fuchsia-arm64-release-clang_prod",
    category="fuchsia|prod|arm64",
    console_view="fuchsia.clang",
    short_name="rls",
)
luci.console_view_entry(
    builder="ci/fuchsia-x64-debug-clang_prod",
    category="fuchsia|prod|x64",
    console_view="fuchsia.clang",
    short_name="dbg",
)
luci.console_view_entry(
    builder="ci/fuchsia-x64-release-clang_prod",
    category="fuchsia|prod|x64",
    console_view="fuchsia.clang",
    short_name="rls",
)

luci.console_view(
    name="dart",
    header=CONSOLE_HEADER,
    repo="https://dart.googlesource.com/sdk",
    refs=["refs/heads/master"],
    favicon=
    "https://storage.googleapis.com/fuchsia-infra/console-favicons/dart.ico",
)
luci.console_view_entry(
    builder="ci/dart-x64-linux",
    category="linux",
    console_view="dart",
    short_name="x64",
)
luci.console_view_entry(
    builder="ci/dart-x64-mac",
    category="mac",
    console_view="dart",
    short_name="x64",
)

luci.console_view(
    name="gcc",
    header=CONSOLE_HEADER,
    repo="https://gnu.googlesource.com/gcc",
    refs=["refs/heads/gcc-8-branch"],
    favicon=
    "https://storage.googleapis.com/fuchsia-infra/console-favicons/gcc.ico",
)
luci.console_view_entry(
    builder="ci/gcc-x64-linux",
    category="linux",
    console_view="gcc",
    short_name="x64",
)
luci.console_view_entry(
    builder="ci/gcc-x64-mac",
    category="mac",
    console_view="gcc",
    short_name="x64",
)

luci.console_view(
    name="go",
    header=CONSOLE_HEADER,
    repo="https://fuchsia.googlesource.com/third_party/go",
    refs=["refs/heads/master"],
    favicon=
    "https://storage.googleapis.com/fuchsia-infra/console-favicons/golang.ico",
)
luci.console_view_entry(
    builder="ci/go-arm64-linux",
    category="linux",
    console_view="go",
    short_name="a64",
)
luci.console_view_entry(
    builder="ci/go-x64-linux",
    category="linux",
    console_view="go",
    short_name="x64",
)
luci.console_view_entry(
    builder="ci/go-x64-mac",
    category="mac",
    console_view="go",
    short_name="x64",
)

luci.console_view(
    name="rust",
    header=CONSOLE_HEADER,
    repo="https://fuchsia.googlesource.com/third_party/rust",
    refs=["refs/heads/master"],
    favicon=
    "https://storage.googleapis.com/fuchsia-infra/console-favicons/rust.ico",
)
luci.console_view_entry(
    builder="ci/rust-x64-linux",
    category="linux",
    console_view="rust",
    short_name="x64",
)
luci.console_view_entry(
    builder="ci/rust-x64-mac",
    category="mac",
    console_view="rust",
    short_name="x64",
)
luci.console_view_entry(
    builder="ci/third-party-rust-licenses",
    category="licenses",
    console_view="rust",
    short_name="lic",
)

luci.console_view(
    name="tools",
    header=CONSOLE_HEADER,
    repo="https://fuchsia.googlesource.com/tools",
    refs=["refs/heads/master"],
)
luci.console_view_entry(
    builder="ci/tools",
    category="ci",
    console_view="tools",
    short_name="ci",
)
luci.console_view_entry(
    builder="prod/tools",
    category="prod",
    console_view="tools",
    short_name="prod",
)

luci.console_view(
    name="fuchsia.fuzz",
    header=CONSOLE_HEADER,
    repo="https://fuchsia.googlesource.com/fuchsia",
    refs=["refs/heads/master"],
    favicon=
    "https://storage.googleapis.com/fuchsia-infra/console-favicons/zircon.ico",
)
luci.console_view_entry(
    builder="ci/zircon-arm64-fuzz_asan",
    category="zircon|asan|arm64",
    console_view="fuchsia.fuzz",
    short_name="dbg",
)
luci.console_view_entry(
    builder="ci/zircon-x64-fuzz_asan",
    category="zircon|asan|x64",
    console_view="fuchsia.fuzz",
    short_name="dbg",
)
luci.console_view_entry(
    builder="ci/fuchsia-arm64-fuzz_asan",
    category="fuchsia|asan|arm64",
    console_view="fuchsia.fuzz",
    short_name="dbg",
)
luci.console_view_entry(
    builder="ci/fuchsia-x64-fuzz_asan",
    category="fuchsia|asan|x64",
    console_view="fuchsia.fuzz",
    short_name="dbg",
)
luci.console_view_entry(
    builder="ci/fuchsia-arm64-fuzz_ubsan",
    category="fuchsia|ubsan|arm64",
    console_view="fuchsia.fuzz",
    short_name="dbg",
)
luci.console_view_entry(
    builder="ci/fuchsia-x64-fuzz_ubsan",
    category="fuchsia|ubsan|x64",
    console_view="fuchsia.fuzz",
    short_name="dbg",
)

luci.console_view(
    name="topaz.fuzz",
    header=CONSOLE_HEADER,
    repo="https://fuchsia.googlesource.com/topaz",
    refs=["refs/heads/master"],
    favicon=
    "https://storage.googleapis.com/fuchsia-infra/console-favicons/topaz.ico",
)
luci.console_view_entry(
    builder="ci/topaz-arm64-fuzz_asan",
    category="asan|arm64",
    console_view="topaz.fuzz",
    short_name="dbg",
)
luci.console_view_entry(
    builder="ci/topaz-x64-fuzz_asan",
    category="asan|x64",
    console_view="topaz.fuzz",
    short_name="dbg",
)
luci.console_view_entry(
    builder="ci/topaz-arm64-fuzz_ubsan",
    category="ubsan|arm64",
    console_view="topaz.fuzz",
    short_name="dbg",
)
luci.console_view_entry(
    builder="ci/topaz-x64-fuzz_ubsan",
    category="ubsan|x64",
    console_view="topaz.fuzz",
    short_name="dbg",
)

luci.console_view(
    name="fuchsia.fyi",
    header=CONSOLE_HEADER,
    repo="https://fuchsia.googlesource.com/fuchsia/",
    refs=["refs/heads/master"],
    favicon=
    "https://storage.googleapis.com/fuchsia-infra/console-favicons/zircon.ico",
)
luci.console_view_entry(
    builder="ci/zircon-arm64-clang-vim2",
    category="zircon|arm64|vim2",
    console_view="fuchsia.fyi",
    short_name="clg",
)
luci.console_view_entry(
    builder="ci/zircon-arm64-profile-vim2",
    category="zircon|arm64|vim2",
    console_view="fuchsia.fyi",
    short_name="pfl",
)
luci.console_view_entry(
    builder="ci/zircon-arm64-lto-qemu_kvm",
    category="zircon|arm64",
    console_view="fuchsia.fyi",
    short_name="lto",
)
luci.console_view_entry(
    builder="ci/zircon-arm64-profile-qemu_kvm",
    category="zircon|arm64",
    console_view="fuchsia.fyi",
    short_name="pfl",
)
luci.console_view_entry(
    builder="ci/zircon-arm64-thinlto-qemu_kvm",
    category="zircon|arm64",
    console_view="fuchsia.fyi",
    short_name="thn",
)
luci.console_view_entry(
    builder="ci/zircon-arm64-clang-enable_lock_dep",
    category="zircon|arm64|enable_lock_dep",
    console_view="fuchsia.fyi",
    short_name="clg",
)
luci.console_view_entry(
    builder="ci/zircon-x64-lto-qemu_kvm",
    category="zircon|x64",
    console_view="fuchsia.fyi",
    short_name="lto",
)
luci.console_view_entry(
    builder="ci/zircon-x64-profile-qemu_kvm",
    category="zircon|x64",
    console_view="fuchsia.fyi",
    short_name="pfl",
)
luci.console_view_entry(
    builder="ci/zircon-x64-thinlto-qemu_kvm",
    category="zircon|x64",
    console_view="fuchsia.fyi",
    short_name="thn",
)
luci.console_view_entry(
    builder="ci/zircon-x64-profile-dawson_canyon",
    category="zircon|x64|dawson_canyon",
    console_view="fuchsia.fyi",
    short_name="pfl",
)
luci.console_view_entry(
    builder="ci/zircon-x64-clang-enable_lock_dep",
    category="zircon|x64|enable_lock_dep",
    console_view="fuchsia.fyi",
    short_name="clg",
)
luci.console_view_entry(
    builder="ci/fuchsia-arm64-asan",
    category="fuchsia|arm64",
    console_view="fuchsia.fyi",
    short_name="asn",
)
luci.console_view_entry(
    builder="ci/fuchsia-arm64-debug-vim2",
    category="fuchsia|arm64|vim2",
    console_view="fuchsia.fyi",
    short_name="dbg",
)
luci.console_view_entry(
    builder="ci/fuchsia-arm64-profile-vim2",
    category="fuchsia|arm64|vim2",
    console_view="fuchsia.fyi",
    short_name="pfl",
)
luci.console_view_entry(
    builder="ci/fuchsia-arm64-lto",
    category="fuchsia|arm64",
    console_view="fuchsia.fyi",
    short_name="lto",
)
luci.console_view_entry(
    builder="ci/fuchsia-arm64-profile",
    category="fuchsia|arm64",
    console_view="fuchsia.fyi",
    short_name="pfl",
)
luci.console_view_entry(
    builder="ci/fuchsia-arm64-thinlto",
    category="fuchsia|arm64",
    console_view="fuchsia.fyi",
    short_name="thn",
)
luci.console_view_entry(
    builder="ci/fuchsia-x64-asan",
    category="fuchsia|x64",
    console_view="fuchsia.fyi",
    short_name="asn",
)
luci.console_view_entry(
    builder="ci/fuchsia-x64-lto",
    category="fuchsia|x64",
    console_view="fuchsia.fyi",
    short_name="lto",
)
luci.console_view_entry(
    builder="ci/fuchsia-x64-profile",
    category="fuchsia|x64",
    console_view="fuchsia.fyi",
    short_name="pfl",
)
luci.console_view_entry(
    builder="ci/fuchsia-x64-thinlto",
    category="fuchsia|x64",
    console_view="fuchsia.fyi",
    short_name="thn",
)
luci.console_view_entry(
    builder="ci/toulouse-x64-debug",
    category="fuchsia|toulouse",
    console_view="fuchsia.fyi",
    short_name="dbg",
)
luci.console_view_entry(
    builder="ci/toulouse-x64-release",
    category="fuchsia|toulouse",
    console_view="fuchsia.fyi",
    short_name="rls",
)
luci.console_view_entry(
    builder="ci/garnet-arm64-perf-vim2",
    category="garnet|arm64|vim2",
    console_view="fuchsia.fyi",
    short_name="perf",
)
luci.console_view_entry(
    builder="ci/peridot-arm64-perf-vim2",
    category="peridot|arm64|vim2",
    console_view="fuchsia.fyi",
    short_name="perf",
)
luci.console_view_entry(
    builder="ci/fuchsia-x64-debug-acts-bt1-dawson_canyon",
    category="connectivity|x64|dawson_canyon",
    console_view="fuchsia.fyi",
    short_name="bt1",
)
luci.console_view_entry(
    builder="ci/fuchsia-x64-acts-bt2-dawson_canyon",
    category="connectivity|x64|dawson_canyon",
    console_view="fuchsia.fyi",
    short_name="bt2",
)
luci.console_view_entry(
    builder="ci/fuchsia-x64-debug-acts-wifi-dawson_canyon",
    category="connectivity|x64|dawson_canyon",
    console_view="fuchsia.fyi",
    short_name="wifi",
)
luci.console_view_entry(
    builder="ci/ledger_e2e_sync-x64-debug",
    category="ledger",
    console_view="fuchsia.fyi",
    short_name="sync",
)
luci.console_view_entry(
    builder="ci/vulkan_cts-x64-release",
    category="vulkan",
    console_view="fuchsia.fyi",
    short_name="cts",
)
luci.console_view_entry(
    builder="ci/fuchsia-arm64-release-qemu_ssh",
    category="fuchsia|arm64",
    console_view="fuchsia.fyi",
    short_name="qssh",
)
luci.console_view_entry(
    builder="ci/fuchsia-x64-release-qemu_ssh",
    category="fuchsia|x64",
    console_view="fuchsia.fyi",
    short_name="qssh",
)
luci.console_view_entry(
    builder="ci/bringup-arm64-asan-qemu_kvm",
    category="bringup|arm64",
    console_view="fuchsia.fyi",
    short_name="asan",
)
luci.console_view_entry(
    builder="ci/bringup-x64-asan-qemu_kvm",
    category="bringup|x64",
    console_view="fuchsia.fyi",
    short_name="asan",
)
luci.console_view_entry(
    builder="ci/fuchsia-arm64-debug-subbuild",
    category="subbuild|arm64",
    console_view="fuchsia.fyi",
    short_name="dbg",
)
luci.console_view_entry(
    builder="ci/fuchsia-arm64-debug-build_default-subbuild",
    category="subbuild|arm64|dbg",
    console_view="fuchsia.fyi",
    short_name="dflt",
)
luci.console_view_entry(
    builder="ci/fuchsia-arm64-release-subbuild",
    category="subbuild|arm64",
    console_view="fuchsia.fyi",
    short_name="rls",
)
luci.console_view_entry(
    builder="ci/fuchsia-x64-debug-subbuild",
    category="subbuild|x64",
    console_view="fuchsia.fyi",
    short_name="dbg",
)
luci.console_view_entry(
    builder="ci/fuchsia-x64-debug-build_default-subbuild",
    category="subbuild|x64|dbg",
    console_view="fuchsia.fyi",
    short_name="dflt",
)
luci.console_view_entry(
    builder="ci/fuchsia-x64-release-subbuild",
    category="subbuild|x64",
    console_view="fuchsia.fyi",
    short_name="rls",
)

luci.console_view(
    name="topaz.fyi",
    header=CONSOLE_HEADER,
    repo="https://fuchsia.googlesource.com/topaz",
    refs=["refs/heads/master"],
    favicon=
    "https://storage.googleapis.com/fuchsia-infra/console-favicons/topaz.ico",
)
luci.console_view_entry(
    builder="ci/topaz-arm64-debug-vim2",
    category="arm64|vim2",
    console_view="topaz.fyi",
    short_name="dbg",
)
luci.console_view_entry(
    builder="ci/topaz-arm64-perf-vim2",
    category="arm64|vim2",
    console_view="topaz.fyi",
    short_name="perf",
)
luci.console_view_entry(
    builder="ci/topaz-arm64-profile-vim2",
    category="arm64|vim2",
    console_view="topaz.fyi",
    short_name="pfl",
)
luci.console_view_entry(
    builder="ci/topaz-arm64-asan",
    category="arm64",
    console_view="topaz.fyi",
    short_name="asn",
)
luci.console_view_entry(
    builder="ci/topaz-arm64-lto",
    category="arm64",
    console_view="topaz.fyi",
    short_name="lto",
)
luci.console_view_entry(
    builder="ci/topaz-arm64-profile",
    category="arm64",
    console_view="topaz.fyi",
    short_name="pfl",
)
luci.console_view_entry(
    builder="ci/topaz-arm64-thinlto",
    category="arm64",
    console_view="topaz.fyi",
    short_name="thn",
)
luci.console_view_entry(
    builder="ci/topaz-x64-asan",
    category="x64",
    console_view="topaz.fyi",
    short_name="asn",
)
luci.console_view_entry(
    builder="ci/topaz-x64-lto",
    category="x64",
    console_view="topaz.fyi",
    short_name="lto",
)
luci.console_view_entry(
    builder="ci/topaz-x64-profile",
    category="x64",
    console_view="topaz.fyi",
    short_name="pfl",
)
luci.console_view_entry(
    builder="ci/topaz-x64-thinlto",
    category="x64",
    console_view="topaz.fyi",
    short_name="thn",
)

cq_group(repos=["https://fuchsia.googlesource.com/infra/recipes"])
luci.cq_tryjob_verifier(
    builder="try/recipes",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/infra/recipes"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
cq_group(repos=["https://fuchsia.googlesource.com/fuchsia"],
         tree_status_host="fuchsia-stem-status.appspot.com")
luci.cq_tryjob_verifier(
    builder="try/bringup-arm64-asan-qemu_kvm",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    location_regexp_exclude=[
        ".+/[+]/.*\.md",
        ".+/[+]/garnet/.+",
        ".+/[+]/peridot/.+",
        ".+/[+].*/docs/.+"
    ])
luci.cq_tryjob_verifier(
    builder="try/bringup-arm64-clang-qemu_kvm",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    location_regexp_exclude=[
        ".+/[+]/.*\.md",
        ".+/[+]/garnet/.+",
        ".+/[+]/peridot/.+",
        ".+/[+].*/docs/.+"
    ])
luci.cq_tryjob_verifier(
    builder="try/bringup-arm64-gcc-qemu_kvm",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    location_regexp_exclude=[
        ".+/[+]/.*\.md",
        ".+/[+]/garnet/.+",
        ".+/[+]/peridot/.+",
        ".+/[+].*/docs/.+"
    ])
luci.cq_tryjob_verifier(
    builder="try/bringup-x64-asan-qemu_kvm",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    location_regexp_exclude=[
        ".+/[+]/.*\.md",
        ".+/[+]/garnet/.+",
        ".+/[+]/peridot/.+",
        ".+/[+].*/docs/.+"
    ])
luci.cq_tryjob_verifier(
    builder="try/bringup-x64-clang-qemu_kvm",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    location_regexp_exclude=[
        ".+/[+]/.*\.md",
        ".+/[+]/garnet/.+",
        ".+/[+]/peridot/.+",
        ".+/[+].*/docs/.+"
    ])
luci.cq_tryjob_verifier(
    builder="try/bringup-x64-gcc-qemu_kvm",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    location_regexp_exclude=[
        ".+/[+]/.*\.md",
        ".+/[+]/garnet/.+",
        ".+/[+]/peridot/.+",
        ".+/[+].*/docs/.+"
    ])
luci.cq_tryjob_verifier(
    builder="try/doc-checker",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    experiment_percentage=100)
luci.cq_tryjob_verifier(
    builder="try/fuchsia-arm64-debug",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    location_regexp_exclude=[".+/[+]/.*\.md",
                             ".+/[+].*/docs/.+"])
luci.cq_tryjob_verifier(
    builder="try/fuchsia-arm64-debug-build_default",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    location_regexp_exclude=[".+/[+]/.*\.md",
                             ".+/[+].*/docs/.+"])
luci.cq_tryjob_verifier(
    builder="try/fuchsia-arm64-release",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    location_regexp_exclude=[".+/[+]/.*\.md",
                             ".+/[+].*/docs/.+"])
luci.cq_tryjob_verifier(
    builder="try/fuchsia-host-mac",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    location_regexp_exclude=[".+/[+]/.*\.md",
                             ".+/[+].*/docs/.+"])
luci.cq_tryjob_verifier(
    builder="try/fuchsia-x64-debug",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    location_regexp_exclude=[".+/[+]/.*\.md",
                             ".+/[+].*/docs/.+"])
luci.cq_tryjob_verifier(
    builder="try/fuchsia-x64-debug-build_default",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    location_regexp_exclude=[".+/[+]/.*\.md",
                             ".+/[+].*/docs/.+"])
luci.cq_tryjob_verifier(
    builder="try/fuchsia-x64-release",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    location_regexp_exclude=[".+/[+]/.*\.md",
                             ".+/[+].*/docs/.+"])
luci.cq_tryjob_verifier(
    builder="try/peridot-x64-perf-dawson_canyon",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    location_regexp_exclude=[".+/[+]/.*\.md",
                             ".+/[+].*/docs/.+"])
luci.cq_tryjob_verifier(
    builder="try/sdk-core-linux",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    location_regexp_exclude=[".+/[+]/.*\.md",
                             ".+/[+]/docs/.+"])
luci.cq_tryjob_verifier(
    builder="try/terminal-x64-release",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    location_regexp_exclude=[".+/[+]/.*\.md",
                             ".+/[+].*/docs/.+"])
luci.cq_tryjob_verifier(
    builder="try/zircon-arm64-asan-qemu_kvm",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    location_regexp_exclude=[
        ".+/[+]/.*\.md",
        ".+/[+]/garnet/.+",
        ".+/[+]/peridot/.+",
        ".+/[+].*/docs/.+"
    ])
luci.cq_tryjob_verifier(
    builder="try/zircon-arm64-clang-qemu_kvm",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    location_regexp_exclude=[
        ".+/[+]/.*\.md",
        ".+/[+]/garnet/.+",
        ".+/[+]/peridot/.+",
        ".+/[+].*/docs/.+"
    ])
luci.cq_tryjob_verifier(
    builder="try/zircon-arm64-clang-qemu",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    location_regexp_exclude=[
        ".+/[+]/.*\.md",
        ".+/[+]/garnet/.+",
        ".+/[+]/peridot/.+",
        ".+/[+].*/docs/.+"
    ])
luci.cq_tryjob_verifier(
    builder="try/zircon-arm64-clang-no_opt-build_only",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    location_regexp_exclude=[
        ".+/[+]/.*\.md",
        ".+/[+]/garnet/.+",
        ".+/[+]/peridot/.+",
        ".+/[+].*/docs/.+"
    ])
luci.cq_tryjob_verifier(
    builder="try/zircon-arm64-clang-no_user_linker_gc-build_only",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    location_regexp_exclude=[
        ".+/[+]/.*\.md",
        ".+/[+]/garnet/.+",
        ".+/[+]/peridot/.+",
        ".+/[+].*/docs/.+"
    ])
luci.cq_tryjob_verifier(
    builder="try/zircon-arm64-clang-release-build_only",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    location_regexp_exclude=[
        ".+/[+]/.*\.md",
        ".+/[+]/garnet/.+",
        ".+/[+]/peridot/.+",
        ".+/[+].*/docs/.+"
    ])
luci.cq_tryjob_verifier(
    builder="try/zircon-arm64-gcc-qemu_kvm",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    location_regexp_exclude=[
        ".+/[+]/.*\.md",
        ".+/[+]/garnet/.+",
        ".+/[+]/peridot/.+",
        ".+/[+].*/docs/.+"
    ])
luci.cq_tryjob_verifier(
    builder="try/zircon-arm64-gcc-qemu",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    location_regexp_exclude=[
        ".+/[+]/.*\.md",
        ".+/[+]/garnet/.+",
        ".+/[+]/peridot/.+",
        ".+/[+].*/docs/.+"
    ])
luci.cq_tryjob_verifier(
    builder="try/zircon-arm64-gcc-no_opt-build_only",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    location_regexp_exclude=[
        ".+/[+]/.*\.md",
        ".+/[+]/garnet/.+",
        ".+/[+]/peridot/.+",
        ".+/[+].*/docs/.+"
    ])
luci.cq_tryjob_verifier(
    builder="try/zircon-arm64-gcc-no_user_linker_gc-build_only",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    location_regexp_exclude=[
        ".+/[+]/.*\.md",
        ".+/[+]/garnet/.+",
        ".+/[+]/peridot/.+",
        ".+/[+].*/docs/.+"
    ])
luci.cq_tryjob_verifier(
    builder="try/zircon-arm64-gcc-release-build_only",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    location_regexp_exclude=[
        ".+/[+]/.*\.md",
        ".+/[+]/garnet/.+",
        ".+/[+]/peridot/.+",
        ".+/[+].*/docs/.+"
    ])
luci.cq_tryjob_verifier(
    builder="try/zircon-host-linux",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    location_regexp_exclude=[
        ".+/[+]/.*\.md",
        ".+/[+]/garnet/.+",
        ".+/[+]/peridot/.+",
        ".+/[+].*/docs/.+"
    ])
luci.cq_tryjob_verifier(
    builder="try/zircon-host-mac",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    location_regexp_exclude=[
        ".+/[+]/.*\.md",
        ".+/[+]/garnet/.+",
        ".+/[+]/peridot/.+",
        ".+/[+].*/docs/.+"
    ])
luci.cq_tryjob_verifier(
    builder="try/zircon-x64-clang-dawson_canyon",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    location_regexp_exclude=[
        ".+/[+]/.*\.md",
        ".+/[+]/garnet/.+",
        ".+/[+]/peridot/.+",
        ".+/[+].*/docs/.+"
    ])
luci.cq_tryjob_verifier(
    builder="try/zircon-x64-clang-qemu_kvm",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    location_regexp_exclude=[
        ".+/[+]/.*\.md",
        ".+/[+]/garnet/.+",
        ".+/[+]/peridot/.+",
        ".+/[+].*/docs/.+"
    ])
luci.cq_tryjob_verifier(
    builder="try/zircon-x64-clang-no_opt-build_only",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    location_regexp_exclude=[
        ".+/[+]/.*\.md",
        ".+/[+]/garnet/.+",
        ".+/[+]/peridot/.+",
        ".+/[+].*/docs/.+"
    ])
luci.cq_tryjob_verifier(
    builder="try/zircon-x64-clang-no_user_linker_gc-build_only",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    location_regexp_exclude=[
        ".+/[+]/.*\.md",
        ".+/[+]/garnet/.+",
        ".+/[+]/peridot/.+",
        ".+/[+].*/docs/.+"
    ])
luci.cq_tryjob_verifier(
    builder="try/zircon-x64-clang-release-build_only",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    location_regexp_exclude=[
        ".+/[+]/.*\.md",
        ".+/[+]/garnet/.+",
        ".+/[+]/peridot/.+",
        ".+/[+].*/docs/.+"
    ])
luci.cq_tryjob_verifier(
    builder="try/zircon-x64-gcc-qemu_kvm",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    location_regexp_exclude=[
        ".+/[+]/.*\.md",
        ".+/[+]/garnet/.+",
        ".+/[+]/peridot/.+",
        ".+/[+].*/docs/.+"
    ])
luci.cq_tryjob_verifier(
    builder="try/zircon-x64-gcc-no_opt-build_only",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    location_regexp_exclude=[
        ".+/[+]/.*\.md",
        ".+/[+]/garnet/.+",
        ".+/[+]/peridot/.+",
        ".+/[+].*/docs/.+"
    ])
luci.cq_tryjob_verifier(
    builder="try/zircon-x64-gcc-no_user_linker_gc-build_only",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    location_regexp_exclude=[
        ".+/[+]/.*\.md",
        ".+/[+]/garnet/.+",
        ".+/[+]/peridot/.+",
        ".+/[+].*/docs/.+"
    ])
luci.cq_tryjob_verifier(
    builder="try/zircon-x64-gcc-release-build_only",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    location_regexp_exclude=[
        ".+/[+]/.*\.md",
        ".+/[+]/garnet/.+",
        ".+/[+]/peridot/.+",
        ".+/[+].*/docs/.+"
    ])
luci.cq_tryjob_verifier(
    builder="try/zircon-x64-asan-qemu_kvm",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/fuchsia"),
    location_regexp_exclude=[
        ".+/[+]/.*\.md",
        ".+/[+]/garnet/.+",
        ".+/[+]/peridot/.+",
        ".+/[+].*/docs/.+"
    ])
cq_group(repos=[
    "https://fuchsia.googlesource.com/experiences",
    "https://fuchsia.googlesource.com/third_party/leveldb",
    "https://fuchsia.googlesource.com/third_party/libc-tests",
    "https://fuchsia.googlesource.com/third_party/netstack",
    "https://fuchsia.googlesource.com/third_party/openssh-portable",
    "https://fuchsia.googlesource.com/third_party/vim"
],
         tree_status_host="fuchsia-stem-status.appspot.com")
luci.cq_tryjob_verifier(
    builder="try/fuchsia-arm64-debug",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/experiences"),
    location_regexp_exclude=[".+/[+]/.*\.md",
                             ".+/[+].*/docs/.+"])
luci.cq_tryjob_verifier(
    builder="try/fuchsia-arm64-debug-build_default",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/experiences"),
    location_regexp_exclude=[".+/[+]/.*\.md",
                             ".+/[+].*/docs/.+"])
luci.cq_tryjob_verifier(
    builder="try/fuchsia-arm64-release",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/experiences"),
    location_regexp_exclude=[".+/[+]/.*\.md",
                             ".+/[+].*/docs/.+"])
luci.cq_tryjob_verifier(
    builder="try/fuchsia-host-mac",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/experiences"),
    location_regexp_exclude=[".+/[+]/.*\.md",
                             ".+/[+].*/docs/.+"])
luci.cq_tryjob_verifier(
    builder="try/fuchsia-x64-debug",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/experiences"),
    location_regexp_exclude=[".+/[+]/.*\.md",
                             ".+/[+].*/docs/.+"])
luci.cq_tryjob_verifier(
    builder="try/fuchsia-x64-debug-build_default",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/experiences"),
    location_regexp_exclude=[".+/[+]/.*\.md",
                             ".+/[+].*/docs/.+"])
luci.cq_tryjob_verifier(
    builder="try/fuchsia-x64-release",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/experiences"),
    location_regexp_exclude=[".+/[+]/.*\.md",
                             ".+/[+].*/docs/.+"])
cq_group(repos=["https://fuchsia.googlesource.com/tools"])
luci.cq_tryjob_verifier(
    builder="try/tools",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/tools"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
cq_group(repos=["https://fuchsia.googlesource.com/jiri"])
luci.cq_tryjob_verifier(
    builder="try/jiri",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/jiri"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
cq_group(repos=["https://fuchsia.googlesource.com/infra/infra"])
luci.cq_tryjob_verifier(
    builder="try/infra",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/infra/infra"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
cq_group(repos=["https://fuchsia.googlesource.com/third_party/dart-pkg"])
luci.cq_tryjob_verifier(
    builder="try/topaz-arm64-debug",
    cq_group=cq_group_name(
        "https://fuchsia.googlesource.com/third_party/dart-pkg"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
luci.cq_tryjob_verifier(
    builder="try/topaz-arm64-debug-build_default",
    cq_group=cq_group_name(
        "https://fuchsia.googlesource.com/third_party/dart-pkg"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
luci.cq_tryjob_verifier(
    builder="try/topaz-arm64-release",
    cq_group=cq_group_name(
        "https://fuchsia.googlesource.com/third_party/dart-pkg"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
luci.cq_tryjob_verifier(
    builder="try/topaz-x64-debug",
    cq_group=cq_group_name(
        "https://fuchsia.googlesource.com/third_party/dart-pkg"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
luci.cq_tryjob_verifier(
    builder="try/topaz-x64-debug-build_default",
    cq_group=cq_group_name(
        "https://fuchsia.googlesource.com/third_party/dart-pkg"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
luci.cq_tryjob_verifier(
    builder="try/topaz-x64-release",
    cq_group=cq_group_name(
        "https://fuchsia.googlesource.com/third_party/dart-pkg"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
cq_group(repos=["https://fuchsia.googlesource.com/third_party/boringssl"])
luci.cq_tryjob_verifier(
    builder="try/fuchsia-arm64-debug",
    cq_group=cq_group_name(
        "https://fuchsia.googlesource.com/third_party/boringssl"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
luci.cq_tryjob_verifier(
    builder="try/fuchsia-arm64-debug-build_default",
    cq_group=cq_group_name(
        "https://fuchsia.googlesource.com/third_party/boringssl"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
luci.cq_tryjob_verifier(
    builder="try/fuchsia-arm64-release",
    cq_group=cq_group_name(
        "https://fuchsia.googlesource.com/third_party/boringssl"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
luci.cq_tryjob_verifier(
    builder="try/fuchsia-host-mac",
    cq_group=cq_group_name(
        "https://fuchsia.googlesource.com/third_party/boringssl"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
luci.cq_tryjob_verifier(
    builder="try/fuchsia-x64-debug",
    cq_group=cq_group_name(
        "https://fuchsia.googlesource.com/third_party/boringssl"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
luci.cq_tryjob_verifier(
    builder="try/fuchsia-x64-debug-build_default",
    cq_group=cq_group_name(
        "https://fuchsia.googlesource.com/third_party/boringssl"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
luci.cq_tryjob_verifier(
    builder="try/fuchsia-x64-release",
    cq_group=cq_group_name(
        "https://fuchsia.googlesource.com/third_party/boringssl"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
luci.cq_tryjob_verifier(
    builder="try/sdk-core-linux",
    cq_group=cq_group_name(
        "https://fuchsia.googlesource.com/third_party/boringssl"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
luci.cq_tryjob_verifier(
    builder="try/sdk-core-mac",
    cq_group=cq_group_name(
        "https://fuchsia.googlesource.com/third_party/boringssl"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
luci.cq_tryjob_verifier(
    builder="try/topaz-arm64-debug",
    cq_group=cq_group_name(
        "https://fuchsia.googlesource.com/third_party/boringssl"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
luci.cq_tryjob_verifier(
    builder="try/topaz-arm64-debug-build_default",
    cq_group=cq_group_name(
        "https://fuchsia.googlesource.com/third_party/boringssl"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
luci.cq_tryjob_verifier(
    builder="try/topaz-arm64-release",
    cq_group=cq_group_name(
        "https://fuchsia.googlesource.com/third_party/boringssl"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
luci.cq_tryjob_verifier(
    builder="try/topaz-host-mac",
    cq_group=cq_group_name(
        "https://fuchsia.googlesource.com/third_party/boringssl"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
luci.cq_tryjob_verifier(
    builder="try/topaz-licenses",
    cq_group=cq_group_name(
        "https://fuchsia.googlesource.com/third_party/boringssl"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
luci.cq_tryjob_verifier(
    builder="try/topaz-x64-debug",
    cq_group=cq_group_name(
        "https://fuchsia.googlesource.com/third_party/boringssl"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
luci.cq_tryjob_verifier(
    builder="try/topaz-x64-debug-build_default",
    cq_group=cq_group_name(
        "https://fuchsia.googlesource.com/third_party/boringssl"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
luci.cq_tryjob_verifier(
    builder="try/topaz-x64-release",
    cq_group=cq_group_name(
        "https://fuchsia.googlesource.com/third_party/boringssl"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
cq_group(repos=["https://fuchsia.googlesource.com/third_party/go"])
luci.cq_tryjob_verifier(
    builder="try/fuchsia-arm64-debug",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/third_party/go"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
luci.cq_tryjob_verifier(
    builder="try/fuchsia-arm64-debug-build_default",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/third_party/go"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
luci.cq_tryjob_verifier(
    builder="try/fuchsia-arm64-release",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/third_party/go"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
luci.cq_tryjob_verifier(
    builder="try/fuchsia-host-mac",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/third_party/go"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
luci.cq_tryjob_verifier(
    builder="try/fuchsia-x64-debug",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/third_party/go"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
luci.cq_tryjob_verifier(
    builder="try/fuchsia-x64-debug-build_default",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/third_party/go"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
luci.cq_tryjob_verifier(
    builder="try/fuchsia-x64-release",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/third_party/go"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
luci.cq_tryjob_verifier(
    builder="try/go-arm64-linux",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/third_party/go"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
luci.cq_tryjob_verifier(
    builder="try/go-x64-linux",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/third_party/go"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
luci.cq_tryjob_verifier(
    builder="try/go-x64-mac",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/third_party/go"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
cq_group(repos=["https://fuchsia.googlesource.com/cobalt"])
luci.cq_tryjob_verifier(
    builder="try/cobalt-x64-linux",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/cobalt"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
luci.cq_tryjob_verifier(
    builder="try/cobalt-x64-rel-build-only",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/cobalt"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
cq_group(repos=["https://fuchsia.googlesource.com/topaz"])
luci.cq_tryjob_verifier(
    builder="try/doc-checker",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/topaz"),
    experiment_percentage=100)
luci.cq_tryjob_verifier(
    builder="try/sdk-core-linux",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/topaz"),
    location_regexp_exclude=[".+/[+]/.*\.md",
                             ".+/[+]/docs/.+"])
luci.cq_tryjob_verifier(
    builder="try/topaz-arm64-debug",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/topaz"),
    location_regexp_exclude=[".+/[+]/.*\.md",
                             ".+/[+]/docs/.+"])
luci.cq_tryjob_verifier(
    builder="try/topaz-arm64-debug-build_default",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/topaz"),
    location_regexp_exclude=[".+/[+]/.*\.md",
                             ".+/[+]/docs/.+"])
luci.cq_tryjob_verifier(
    builder="try/topaz-arm64-release",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/topaz"),
    location_regexp_exclude=[".+/[+]/.*\.md",
                             ".+/[+]/docs/.+"])
luci.cq_tryjob_verifier(
    builder="try/topaz-host-mac",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/topaz"),
    location_regexp_exclude=[".+/[+]/.*\.md",
                             ".+/[+]/docs/.+"])
luci.cq_tryjob_verifier(
    builder="try/topaz-licenses",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/topaz"),
    location_regexp_exclude=[".+/[+]/.*\.md"])
luci.cq_tryjob_verifier(
    builder="try/topaz-x64-debug",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/topaz"),
    location_regexp_exclude=[".+/[+]/.*\.md",
                             ".+/[+]/docs/.+"])
luci.cq_tryjob_verifier(
    builder="try/topaz-x64-debug-build_default",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/topaz"),
    location_regexp_exclude=[".+/[+]/.*\.md",
                             ".+/[+]/docs/.+"])
luci.cq_tryjob_verifier(
    builder="try/topaz-x64-release",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/topaz"),
    location_regexp_exclude=[".+/[+]/.*\.md",
                             ".+/[+]/docs/.+"])
luci.cq_tryjob_verifier(
    builder="try/topaz-x64-perf-dawson_canyon",
    cq_group=cq_group_name("https://fuchsia.googlesource.com/topaz"),
    location_regexp_exclude=[".+/[+]/.*\.md",
                             ".+/[+]/docs/.+"])

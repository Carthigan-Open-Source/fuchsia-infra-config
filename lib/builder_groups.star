# Copyright 2019 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

# Settings for groups of related builders.

load("//lib/accounts.star", "accounts")
load("//lib/repos.star", "repos")


def _group(account,
           bucket,
           pool,
           view,
           triggering_refs=None,
           triggering_repo=None,
           priority=None):
    return struct(
        account=account,
        bucket=bucket,
        pool=pool,
        priority=priority,
        triggering_refs=triggering_refs,
        triggering_repo=triggering_repo,
        view=view,
    )

builder_groups = struct(
    fuchsia_ci=_group(
        account=accounts.FUCHSIA_CI,
        bucket="ci",
        pool="luci.fuchsia.ci",
        triggering_refs=["refs/heads/master"],
        triggering_repo=repos.FUCHSIA,
        view="fuchsia",
    ),
    fuchsia_ci_fyi=_group(
        account=accounts.FUCHSIA_CI,
        bucket="ci",
        pool="luci.fuchsia.ci",
        triggering_refs=["refs/heads/master"],
        triggering_repo=repos.FUCHSIA,
        view="fuchsia.fyi",
    ),
    fuchsia_try=_group(
        account=accounts.FUCHSIA_TRY,
        bucket="try",
        pool="luci.fuchsia.try",
        view="fuchsia.try",
        triggering_repo=repos.FUCHSIA,
    ),
    fuchsia_try_no_trigger=_group(
        account=accounts.FUCHSIA_TRY,
        bucket="try",
        pool="luci.fuchsia.try",
        view="fuchsia.try",
    ),
)

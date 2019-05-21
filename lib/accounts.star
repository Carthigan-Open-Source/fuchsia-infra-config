# Copyright 2019 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.


# Service accounts
def fuchsia_infra_account(user):
    return user + "@fuchsia-infra.iam.gserviceaccount.com"


accounts = struct(
    FUCHSIA_CI=fuchsia_infra_account("fuchsia-ci-builder"),
    FUCHSIA_PROD=fuchsia_infra_account("fuchsia-prod-builder"),
    FUCHSIA_TRY=fuchsia_infra_account("fuchsia-try-builder"),
    INFRA_CI=fuchsia_infra_account("infra-ci-builder"),
    INFRA_TRY=fuchsia_infra_account("infra-try-builder"),
    LUCI_SCHEDULER="luci-scheduler@appspot.gserviceaccount.com",
    THIRD_PARTY_ROLLER=fuchsia_infra_account("third-party-roller"),
    TOOLS_CI=fuchsia_infra_account("tools-ci-builder"))

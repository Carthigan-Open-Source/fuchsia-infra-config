#!/bin/bash
set -o errexit
set -o pipefail

cd "$(cd -P -- "$(dirname -- "$0")" && pwd -P)"  # cd to this script's dir.


JSONTOPROTO="/tmp/jsontoproto"
cd jsontoproto
go build -o "${JSONTOPROTO}"
cd ..
jsonnet cr-buildbucket.jsonnet | "${JSONTOPROTO}" -config_type=buildbucket > /tmp/cr-buildbucket.textpb

CHROME_INFRA="/usr/local/google/home/garymm/useful-gits/chrome_infra"
# This is only in dbort's personal branch.
CANON="${CHROME_INFRA}/infra/appengine/cr-buildbucket/canon.py"

export PATH="${PATH}:${CHROME_INFRA}/depot_tools"

vpython "${CANON}" ../cr-buildbucket.cfg > /tmp/cfg.canon.textpb
vpython "${CANON}" /tmp/cr-buildbucket.textpb > /tmp/jsonnet.canon.textpb
icdiff /tmp/cfg.canon.textpb /tmp/jsonnet.canon.textpb | less

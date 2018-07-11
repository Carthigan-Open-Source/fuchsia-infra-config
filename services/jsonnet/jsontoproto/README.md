# Jsonnet LUCI configs

Usage:

1. build jsonnet from source as described here:
https://jsonnet.org/learning/getting_started.html
1. build jsontoproto: `cd jsontoproto; go build; cd ..`.
   If this fails you may need to run `go get` to get missing libraries.
1. jsonnet ./cr-buildbucket.jsonnet | jsontoproto/jsontoproto

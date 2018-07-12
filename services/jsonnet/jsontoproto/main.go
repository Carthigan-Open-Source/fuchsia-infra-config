// Takes in a JSON-encoded BuildbucketCfg proto on stdin.
// Writes a proto text format of the same proto to stdout.
package main

import (
  "encoding/json"
  "fmt"
  "go/scanner"
  "os"

  "github.com/golang/protobuf/proto"
  configPB "go.chromium.org/luci/buildbucket/proto/config"
)

func main() {
  var bcfg configPB.BuildbucketCfg
  decoder := json.NewDecoder(os.Stdin)
  decoder.DisallowUnknownFields()
  if err := decoder.Decode(&bcfg); err != nil {
    scanner.PrintError(os.Stderr, err)
    os.Exit(2)
  }
  fmt.Println(proto.MarshalTextString(&bcfg))
}

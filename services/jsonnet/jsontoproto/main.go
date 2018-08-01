// Takes in a JSON-encoded BuildbucketCfg proto on stdin.
// Writes a proto text format of the same proto to stdout.
package main

import (
	"flag"
	"fmt"
	"go/scanner"
	"os"

	"github.com/golang/protobuf/jsonpb"
	"github.com/golang/protobuf/proto"
	buildbucket "go.chromium.org/luci/buildbucket/proto/config"
	scheduler "go.chromium.org/luci/scheduler/appengine/messages"
)

func main() {
	configTypePtr := flag.String(
		"config_type", "", "What type of config to convert")
	flag.Parse()
	var msgPtr proto.Message
	if *configTypePtr == "buildbucket" {
		var msg buildbucket.BuildbucketCfg
		msgPtr = &msg
	} else if *configTypePtr == "scheduler" {
		var msg scheduler.ProjectConfig
		msgPtr = &msg
	} else {
		fmt.Fprintln(
			os.Stderr, "Unexpected value for -config_type: %s", *configTypePtr)
		os.Exit(2)
	}

	if err := jsonpb.Unmarshal(os.Stdin, msgPtr); err != nil {
		scanner.PrintError(os.Stderr, err)
		os.Exit(2)
	}
	fmt.Println(proto.MarshalTextString(msgPtr))
}

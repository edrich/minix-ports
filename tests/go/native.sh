#!/bin/sh
# Guest side of test-go.sh: the native toolchain (GOROOT /mnt/go, found
# from the go binary's path) builds and tests tests/go/hello.
set -e
mkdir -p /mnt/tmp
export PATH=/mnt/go/bin:$PATH HOME=/mnt TMPDIR=/mnt/tmp GOCACHE=/mnt/gocache \
	GOPATH=/mnt/gopath GOTOOLCHAIN=local GOPROXY=off GOTELEMETRY=off
go version
echo "GOROOT=$(go env GOROOT) GOOS=$(go env GOOS) GOARCH=$(go env GOARCH)"
cd /mnt/hello
t0=$(date +%s)
go build -o hello-native .
echo "native build: $(( $(date +%s) - t0 )) s"
./hello-native | grep GO-HELLO-OK
gofmt -l . | (! grep .)
go vet .
go test -count=1 .
echo GO-NATIVE-OK

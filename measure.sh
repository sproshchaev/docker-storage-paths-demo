#!/bin/sh
# Executed inside a fresh lab container for each layout.
set -eu
layout=$1
case "$layout" in
    split) runtime_disk=system ;;
    together) runtime_disk=data ;;
    *) exit 2 ;;
esac
runtime_root=/lab/$runtime_disk/$layout/containerd
docker_root=/lab/data/$layout/docker
socket=/run/containerd/containerd.sock
export DOCKER_HOST=unix:///var/run/docker.sock
if [ "$2" = "$3" ] || [ "$(stat -c %d /lab/system)" != "$2" ] || [ "$(stat -c %d /lab/data)" != "$3" ]; then
    echo "The measured paths must match both ext4 mounts on the host." >&2
    exit 1
fi
mkdir -p "$runtime_root" "$docker_root" /run/containerd
containerd --root "$runtime_root" --state /run/containerd --address "$socket" \
    > /tmp/containerd.log 2>&1 &
dockerd --host "$DOCKER_HOST" --containerd "$socket" --data-root "$docker_root" \
    --bridge=none --iptables=false --ip6tables=false --ip-forward=false \
    > /tmp/dockerd.log 2>&1 &
daemon_pid=$!
for _ in $(seq 1 45); do
    if docker info >/dev/null 2>&1; then break; fi
    if ! kill -0 "$daemon_pid" 2>/dev/null; then break; fi
    sleep 1
done
if ! docker info --format 'Driver={{.Driver}} DriverStatus={{json .DriverStatus}}' | grep -F 'io.containerd.snapshotter.v1'; then
    cat /tmp/containerd.log /tmp/dockerd.log >&2
    exit 1
fi
test "$(docker info --format '{{.DockerRootDir}}')" = "$docker_root"
docker version --format 'Engine {{.Server.Version}} {{.Server.Os}}/{{.Server.Arch}}'
containerd --version
printf 'layout=%s docker=%s containerd=%s\n' "$layout" "$docker_root" "$runtime_root"

used_kib() { df -Pk "$1" | awk 'END {print $3}'; }
sample() {
    sync
    printf 'SAMPLE,%s,%s,%s,%s\n' "$layout" "$1" \
        "$(used_kib /lab/system)" "$(used_kib /lab/data)"
}
sample baseline
image=alpine:3.22.2@sha256:4b7ce07002c69e8f3d704a9c5d6fd3053be500b7f1c69fc0d80990c2ad8dd412
docker pull --platform linux/amd64 "$image"
docker image inspect --format '{{index .RepoDigests 0}}' "$image"
sample pull
docker volume create --driver local payload
docker run --rm --pull=never --platform linux/amd64 --network none --log-driver none \
    --mount type=volume,src=payload,dst=/payload "$image" \
    sh -ec 'dd if=/dev/zero of=/payload/sample bs=1048576 count=64; sync'
volume_path=$(docker volume inspect --format '{{.Mountpoint}}' payload)
docker volume inspect --format 'Driver={{.Driver}} Options={{json .Options}} Mountpoint={{.Mountpoint}}' payload
test "$volume_path" = "$docker_root/volumes/payload/_data"
test "$(stat -c %s "$volume_path/sample")" = 67108864
test "$(stat -c %d "$volume_path/sample")" = "$(stat -c %d /lab/data)"
stat -c 'file=%n device=%d bytes=%s' "$volume_path/sample"
sample volume

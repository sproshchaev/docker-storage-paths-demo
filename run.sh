#!/usr/bin/env bash
# Run on a disposable Linux VM with a local Docker Engine.
set -euo pipefail
cd "$(dirname "$0")"
if [[ "$(uname -s)" != Linux || $EUID != 0 ]]; then
    echo "Run sudo ./run.sh on a disposable Linux VM." >&2
    exit 1
fi

# Bind mounts must refer to paths on this machine.
unset DOCKER_CONTEXT DOCKER_TLS_VERIFY DOCKER_CERT_PATH
export DOCKER_HOST=unix:///var/run/docker.sock
work=$(mktemp -d /tmp/docker-storage-paths.XXXXXX)
remove_container() {
    if [[ -s "$work/container.id" ]]; then
        docker rm --force --volumes "$(cat "$work/container.id")" || return 1
        rm -- "$work/container.id"
    fi
}
cleanup() {
    if ! remove_container; then
        echo "Container cleanup failed. Retained lab files at $work" >&2
        return 1
    fi
    for disk in data system; do
        if mountpoint -q "$work/$disk"; then
            if ! umount "$work/$disk"; then
                echo "Mount is busy. Retained lab files at $work" >&2
                return 1
            fi
        fi
    done
    rm -r -- "$work"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
for disk in system data; do
    mkdir "$work/$disk"
    truncate -s 384M "$work/$disk.img"
    mkfs.ext4 -q -m 0 -E lazy_itable_init=0,lazy_journal_init=0 "$work/$disk.img"
    mount -o loop,noatime "$work/$disk.img" "$work/$disk"
    findmnt --target "$work/$disk" --output TARGET,SOURCE,MAJ:MIN,FSTYPE
done

image=docker:29.1.2-dind@sha256:40916fb078cdd27640d069bba401324a15a06d3ecbd8895048122c8d321f43f8
docker pull --platform linux/amd64 "$image"
docker image inspect --format '{{index .RepoDigests 0}}' "$image"
for layout in split together; do
    docker create --platform linux/amd64 --pull=never --cidfile "$work/container.id" --privileged -i \
        --mount "type=bind,src=$work/system,dst=/lab/system" \
        --mount "type=bind,src=$work/data,dst=/lab/data" \
        --cgroupns=private --entrypoint /usr/local/bin/dind "$image" \
        /bin/sh -s "$layout" "$(stat -c %d "$work/system")" "$(stat -c %d "$work/data")"
    cid=$(cat "$work/container.id")
    docker start --attach --interactive "$cid" < measure.sh |
        tee "$work/$layout.log"
    test "$(docker inspect --format '{{.State.Status}} {{.State.ExitCode}}' "$cid")" = 'exited 0'
    remove_container
done
python3 check.py "$work/split.log" "$work/together.log" > "$work/actual.txt"
diff -u expected.txt "$work/actual.txt"
cat "$work/actual.txt"
